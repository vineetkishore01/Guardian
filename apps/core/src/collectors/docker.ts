import http from 'node:http';
import fs from 'node:fs';
import os from 'node:os';
import { ContainerItem, ContainerPort, DockerSystemDf, HealthProbe, PowerAction } from '../types.js';
import { logger } from '../logger.js';

const DOCKER_SOCKET = process.env.DOCKER_SOCKET || '/var/run/docker.sock';

/*
 * DOCKER_HOST=tcp://host:port talks to the daemon over TCP instead of the
 * socket, e.g. through a read-only docker-socket-proxy for telemetry-only
 * installs (control actions then fail with the proxy's 403, by design).
 */
const DOCKER_TCP = (() => {
  const match = /^tcp:\/\/([^:/]+)(?::(\d+))?/.exec(process.env.DOCKER_HOST ?? '');
  return match ? { host: match[1], port: Number(match[2] ?? 2375) } : null;
})();

/** Connection options for http.request: the TCP endpoint or the Unix socket. */
function dockerTarget(): { socketPath: string } | { host: string; port: number } {
  return DOCKER_TCP ?? { socketPath: DOCKER_SOCKET };
}

function isDockerSocketAvailable(): boolean {
  if (DOCKER_TCP) return true;
  try {
    return fs.existsSync(DOCKER_SOCKET);
  } catch {
    return false;
  }
}

/**
 * Whether the numbers in this module came from a real daemon.
 *
 * When the socket is missing the collectors fall back to a sample container
 * list so the UI is developable off-host. That fallback is useful, but the
 * dashboard has to say so -- previously a demo machine rendered sixteen fake
 * containers indistinguishable from real ones.
 */
export function isDockerLive(): boolean {
  return isDockerSocketAvailable();
}

function dockerApiRequest<T>(
  path: string,
  method: string = 'GET',
  postData?: unknown,
  timeoutMs: number = 15000
): Promise<T> {
  return new Promise((resolve, reject) => {
    if (!isDockerSocketAvailable()) {
      return reject(new Error('Docker socket not available'));
    }

    let isSettled = false;
    const payload = postData ? JSON.stringify(postData) : null;
    const options: http.RequestOptions = {
      ...dockerTarget(),
      path,
      method,
      headers: {
        Host: 'docker',
        ...(payload
          ? {
              'Content-Type': 'application/json',
              'Content-Length': Buffer.byteLength(payload),
            }
          : {}),
      },
    };

    const req = http.request(options, (res) => {
      let data = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => {
        data += chunk;
      });
      res.on('end', () => {
        if (isSettled) return;
        isSettled = true;
        if (res.statusCode && res.statusCode >= 200 && res.statusCode < 300) {
          try {
            resolve(JSON.parse(data) as T);
          } catch {
            resolve(data as unknown as T);
          }
        } else {
          reject(new Error(`Docker API error (${res.statusCode}): ${data.slice(0, 100)}`));
        }
      });
    });

    req.on('error', (err) => {
      if (isSettled) return;
      isSettled = true;
      reject(err);
    });

    req.setTimeout(timeoutMs, () => {
      if (isSettled) return;
      isSettled = true;
      req.destroy();
      reject(new Error(`Docker API request timed out after ${timeoutMs / 1000}s`));
    });

    if (payload) {
      req.write(payload);
    }
    req.end();
  });
}

interface RawDockerContainer {
  Id: string;
  Names: string[];
  Image: string;
  State: string;
  Status: string;
  Created: number;
  Labels?: Record<string, string>;
  Ports?: Array<{
    PrivatePort: number;
    PublicPort?: number;
    Type: string;
    IP?: string;
  }>;
}

interface RawDockerStats {
  cpu_stats?: {
    cpu_usage?: {
      total_usage?: number;
      percpu_usage?: number[];
    };
    system_cpu_usage?: number;
    online_cpus?: number;
    throttling_data?: {
      periods?: number;
      throttled_periods?: number;
      throttled_time?: number;
    };
  };
  precpu_stats?: {
    cpu_usage?: {
      total_usage?: number;
    };
    system_cpu_usage?: number;
  };
  memory_stats?: {
    usage?: number;
    limit?: number;
    stats?: {
      cache?: number;
      inactive_file?: number;
    };
  };
  networks?: Record<string, { rx_bytes?: number; tx_bytes?: number }>;
  network?: { rx_bytes?: number; tx_bytes?: number };
  blkio_stats?: {
    io_service_bytes_recursive?: Array<{ op?: string; value?: number }> | null;
  };
}

interface RawDockerSystemDf {
  Images?: Array<{
    Id: string;
    Size: number;
    SharedSize: number;
    Containers: number;
    RepoTags?: string[];
  }>;
  Containers?: Array<{
    Id: string;
    SizeRw?: number;
    SizeRootFs?: number;
  }>;
  Volumes?: Array<{
    Name: string;
    UsageData?: {
      Size: number;
      RefCount: number;
    };
  }>;
}

interface CachedStat {
  cpuPercent: number;
  /** Monotonic since container start; only a delta proves throttling now. */
  throttledPeriods?: number;
  throttlingNow?: boolean;
  memoryBytes: number;
  memoryLimitBytes: number;
  networkRxBytesPerSec?: number;
  networkTxBytesPerSec?: number;
  rawRxBytes?: number;
  rawTxBytes?: number;
  blockReadBytesPerSec?: number;
  blockWriteBytesPerSec?: number;
  rawBlockRead?: number;
  rawBlockWrite?: number;
  timestamp: number;
}

/** Turns one raw stats frame into the numbers the dashboard shows. */
function computeStat(raw: RawDockerStats, now: number, prev?: CachedStat): CachedStat {
  let cpuPercent = 0;
  if (raw.cpu_stats && raw.precpu_stats) {
    const cpuDelta =
      (raw.cpu_stats.cpu_usage?.total_usage || 0) -
      (raw.precpu_stats.cpu_usage?.total_usage || 0);
    const systemDelta =
      (raw.cpu_stats.system_cpu_usage || 0) - (raw.precpu_stats.system_cpu_usage || 0);
    const onlineCpus =
      raw.cpu_stats.online_cpus || raw.cpu_stats.cpu_usage?.percpu_usage?.length || 1;

    if (systemDelta > 0 && cpuDelta > 0) {
      cpuPercent = Math.round((cpuDelta / systemDelta) * onlineCpus * 1000) / 10;
    }
  }

  /*
   * cgroup throttling counters arrive in every stats frame and were previously
   * discarded. `throttled_periods` is monotonic, so only a rise between two
   * frames is evidence the container is being held back right now -- an
   * absolute count tells you it happened at some point since it started, which
   * is far less actionable.
   */
  const throttledPeriods = raw.cpu_stats?.throttling_data?.throttled_periods;
  const throttlingNow =
    throttledPeriods !== undefined &&
    prev?.throttledPeriods !== undefined &&
    throttledPeriods > prev.throttledPeriods;

  let memoryBytes = 0;
  let memoryLimitBytes = 0;
  if (raw.memory_stats) {
    const rawUsage = raw.memory_stats.usage || 0;
    // Page cache is charged to the container but is reclaimable; excluding it
    // matches what `docker stats` reports.
    const cache = raw.memory_stats.stats?.cache ?? raw.memory_stats.stats?.inactive_file ?? 0;
    memoryBytes = Math.max(0, rawUsage - cache);
    memoryLimitBytes = raw.memory_stats.limit || 0;
  }

  let rawRxBytes = 0;
  let rawTxBytes = 0;
  let hasNet = false;

  if (raw.networks) {
    for (const iface of Object.values(raw.networks)) {
      if (iface.rx_bytes !== undefined) {
        rawRxBytes += iface.rx_bytes;
        hasNet = true;
      }
      if (iface.tx_bytes !== undefined) {
        rawTxBytes += iface.tx_bytes;
        hasNet = true;
      }
    }
  } else if (raw.network) {
    if (raw.network.rx_bytes !== undefined) {
      rawRxBytes += raw.network.rx_bytes;
      hasNet = true;
    }
    if (raw.network.tx_bytes !== undefined) {
      rawTxBytes += raw.network.tx_bytes;
      hasNet = true;
    }
  }

  /*
   * Block I/O comes from the same stats frame the stream already delivers, so
   * this costs no extra Docker calls. Counters are cumulative for the life of
   * the container, hence the same delta treatment as the network figures.
   */
  let rawBlockRead = 0;
  let rawBlockWrite = 0;
  let hasBlk = false;
  for (const e of raw.blkio_stats?.io_service_bytes_recursive || []) {
    const op = (e.op || '').toLowerCase();
    if (e.value === undefined) continue;
    if (op === 'read') { rawBlockRead += e.value; hasBlk = true; }
    else if (op === 'write') { rawBlockWrite += e.value; hasBlk = true; }
  }

  let networkRxBytesPerSec = prev?.networkRxBytesPerSec;
  let networkTxBytesPerSec = prev?.networkTxBytesPerSec;
  let blockReadBytesPerSec = prev?.blockReadBytesPerSec;
  let blockWriteBytesPerSec = prev?.blockWriteBytesPerSec;

  if (hasBlk && prev && prev.rawBlockRead !== undefined && prev.rawBlockWrite !== undefined && now > prev.timestamp) {
    const deltaSec = (now - prev.timestamp) / 1000;
    if (deltaSec > 0) {
      blockReadBytesPerSec = Math.max(0, Math.round((rawBlockRead - prev.rawBlockRead) / deltaSec));
      blockWriteBytesPerSec = Math.max(0, Math.round((rawBlockWrite - prev.rawBlockWrite) / deltaSec));
    }
  }

  if (hasNet && prev && prev.rawRxBytes !== undefined && prev.rawTxBytes !== undefined && now > prev.timestamp) {
    const deltaSec = (now - prev.timestamp) / 1000;
    if (deltaSec > 0) {
      networkRxBytesPerSec = Math.max(0, Math.round((rawRxBytes - prev.rawRxBytes) / deltaSec));
      networkTxBytesPerSec = Math.max(0, Math.round((rawTxBytes - prev.rawTxBytes) / deltaSec));
    }
  }

  return {
    cpuPercent,
    throttledPeriods,
    throttlingNow,
    memoryBytes,
    memoryLimitBytes,
    networkRxBytesPerSec,
    networkTxBytesPerSec,
    rawRxBytes: hasNet ? rawRxBytes : undefined,
    rawTxBytes: hasNet ? rawTxBytes : undefined,
    blockReadBytesPerSec,
    blockWriteBytesPerSec,
    rawBlockRead: hasBlk ? rawBlockRead : undefined,
    rawBlockWrite: hasBlk ? rawBlockWrite : undefined,
    timestamp: now,
  };
}

/*
 * Streaming container stats.
 *
 * The previous approach issued one `stats?stream=false` request per container on
 * every poll. Docker holds each of those open for about a second while it
 * computes a CPU delta, so sixteen containers meant sixteen concurrent
 * connections and a second of latency every cycle -- and because the result was
 * then cached for 30s against a 15s sample interval, half the readings shown
 * were stale by construction.
 *
 * Instead we hold one long-lived streaming connection per running container and
 * keep the most recent frame. The daemon pushes roughly once a second, so the
 * dashboard always reads a fresh value, and the connection count is stable
 * rather than proportional to the poll rate.
 */
class ContainerStatsStreams {
  private streams = new Map<string, { req: http.ClientRequest; stopped: boolean }>();
  private latest = new Map<string, CachedStat>();
  private backoff = new Map<string, number>();

  /** Opens streams for newly-seen containers and closes those that vanished. */
  sync(runningIds: string[]): void {
    const wanted = new Set(runningIds);

    for (const id of this.streams.keys()) {
      if (!wanted.has(id)) this.stop(id);
    }
    for (const id of wanted) {
      if (!this.streams.has(id)) this.start(id);
    }
  }

  private start(id: string): void {
    if (!isDockerSocketAvailable()) return;

    const entry = { req: null as unknown as http.ClientRequest, stopped: false };

    const req = http.request(
      {
        ...dockerTarget(),
        path: `/containers/${id}/stats?stream=true`,
        method: 'GET',
        headers: { Host: 'docker' },
      },
      (res) => {
        res.setEncoding('utf8');
        let buffer = '';

        res.on('data', (chunk: string) => {
          buffer += chunk;
          // Frames are newline-delimited JSON objects.
          let idx: number;
          while ((idx = buffer.indexOf('\n')) !== -1) {
            const line = buffer.slice(0, idx).trim();
            buffer = buffer.slice(idx + 1);
            if (!line) continue;
            try {
              const prev = this.latest.get(id);
              this.latest.set(id, computeStat(JSON.parse(line) as RawDockerStats, Date.now(), prev));
              this.backoff.delete(id);
            } catch {
              // A partial or malformed frame: skip it, keep the stream.
            }
          }
          // Guard against a frame that never terminates.
          if (buffer.length > 1_000_000) buffer = '';
        });

        res.on('end', () => this.reconnect(id, entry));
        res.on('error', () => this.reconnect(id, entry));
      }
    );

    entry.req = req;
    req.on('error', () => this.reconnect(id, entry));
    req.end();

    this.streams.set(id, entry);
  }

  /** Reopens a dropped stream with escalating delay, unless it was stopped. */
  private reconnect(id: string, entry: { stopped: boolean }): void {
    if (entry.stopped || !this.streams.has(id)) return;
    this.streams.delete(id);

    const attempt = (this.backoff.get(id) ?? 0) + 1;
    this.backoff.set(id, attempt);
    const delay = Math.min(30_000, 1000 * 2 ** Math.min(attempt, 5));

    const timer = setTimeout(() => {
      // Only retry if the container is still expected to be running.
      if (!entry.stopped) this.start(id);
    }, delay);
    timer.unref?.();
  }

  private stop(id: string): void {
    const entry = this.streams.get(id);
    if (entry) {
      entry.stopped = true;
      try {
        entry.req.destroy();
      } catch {
        // Already closed.
      }
    }
    this.streams.delete(id);
    this.latest.delete(id);
    this.backoff.delete(id);
  }

  get(id: string): CachedStat | undefined {
    return this.latest.get(id);
  }

  stopAll(): void {
    for (const id of [...this.streams.keys()]) this.stop(id);
  }

  get openCount(): number {
    return this.streams.size;
  }
}

const statsStreams = new ContainerStatsStreams();

export function stopContainerStatsStreams(): void {
  statsStreams.stopAll();
}

export function containerStreamCount(): number {
  return statsStreams.openCount;
}

/* ------------------------------ inspect ------------------------------ */

interface RawInspect {
  Name?: string;
  RestartCount?: number;
  State?: {
    ExitCode?: number;
    Error?: string;
    OOMKilled?: boolean;
    StartedAt?: string;
    FinishedAt?: string;
    Health?: {
      Status?: string;
      Log?: Array<{ Start?: string; ExitCode?: number; Output?: string }>;
    };
  };
  HostConfig?: {
    NetworkMode?: string;
    /*
     * The container's own limits. Without these, a container's CPU number is
     * only meaningful against the whole host: qBittorrent capped at 0.75 CPU
     * and sitting at 57% of one core is actually at 77% of what it is allowed,
     * which is the number that predicts it being throttled.
     *
     * `Memory` also disambiguates the memory reading. For an unlimited
     * container the cgroup limit reported in the stats frame is total host RAM,
     * so "% of limit" silently became "% of host RAM" and warned about
     * containers that were doing nothing wrong.
     */
    NanoCpus?: number;
    CpuQuota?: number;
    CpuPeriod?: number;
    Memory?: number;
  };
  Config?: {
    ExposedPorts?: Record<string, unknown>;
    Labels?: Record<string, string>;
  };
}

/** Docker uses a zero-ish sentinel for "never". */
function parseDockerTime(value?: string): number | undefined {
  if (!value || value.startsWith('0001-01-01')) return undefined;
  const t = Date.parse(value);
  return Number.isFinite(t) ? t : undefined;
}

export interface ContainerDetail {
  restartCount?: number;
  exitCode?: number;
  stateError?: string;
  oomKilled?: boolean;
  startedAt?: number;
  finishedAt?: number;
  healthLog?: HealthProbe[];
  networkMode?: string;
  /** Cores the container is allowed, from NanoCpus or CpuQuota/CpuPeriod. */
  cpuLimitCores?: number;
  /** An explicit `-m` limit, as opposed to the cgroup default of all host RAM. */
  memoryLimitConfigured?: number;
  /** Ports exposed by the container's image or configuration. */
  exposedPorts?: ContainerPort[];
}

/**
 * How many cores the container is allowed.
 *
 * Compose's `cpus:` becomes NanoCpus; the older `--cpu-quota`/`--cpu-period`
 * pair expresses the same thing as a ratio. Either may be absent, and zero
 * means unlimited in both cases.
 */
function deriveCpuLimitCores(hostConfig?: RawInspect['HostConfig']): number | undefined {
  if (!hostConfig) return undefined;

  const nano = hostConfig.NanoCpus;
  if (nano && nano > 0) return nano / 1e9;

  const quota = hostConfig.CpuQuota;
  const period = hostConfig.CpuPeriod;
  if (quota && quota > 0 && period && period > 0) return quota / period;

  return undefined;
}

/**
 * The diagnostic half of a container's state.
 *
 * `/containers/json` reports a container as "running" even while it is
 * restart-looping, because between restarts it genuinely is. Restart count,
 * exit code, OOM flag and the healthcheck log all live here instead.
 */
async function fetchContainerDetail(id: string): Promise<ContainerDetail | null> {
  try {
    const raw = await dockerApiRequest<RawInspect>(`/containers/${id}/json`);
    const state = raw.State ?? {};

    const exposedPorts: ContainerPort[] = [];
    if (raw.Config?.ExposedPorts) {
      for (const key of Object.keys(raw.Config.ExposedPorts)) {
        const [portStr, type = 'tcp'] = key.split('/');
        const portNum = parseInt(portStr, 10);
        if (portNum > 0 && portNum <= 65535) {
          exposedPorts.push({ privatePort: portNum, type });
        }
      }
    }

    return {
      restartCount: raw.RestartCount,
      exitCode: state.ExitCode,
      stateError: state.Error ? state.Error.slice(0, 300) : undefined,
      oomKilled: state.OOMKilled,
      startedAt: parseDockerTime(state.StartedAt),
      finishedAt: parseDockerTime(state.FinishedAt),
      networkMode: raw.HostConfig?.NetworkMode,
      cpuLimitCores: deriveCpuLimitCores(raw.HostConfig),
      memoryLimitConfigured:
        raw.HostConfig?.Memory && raw.HostConfig.Memory > 0 ? raw.HostConfig.Memory : undefined,
      exposedPorts: exposedPorts.length > 0 ? exposedPorts : undefined,
      healthLog: state.Health?.Log?.slice(-5).map((entry) => ({
        start: parseDockerTime(entry.Start) ?? 0,
        exitCode: entry.ExitCode ?? 0,
        output: (entry.Output ?? '').trim().slice(0, 500),
      })),
    };
  } catch {
    return null;
  }
}

export async function fetchContainers(): Promise<ContainerItem[]> {
  try {
    if (!isDockerSocketAvailable()) {
      return getMockHostContainers();
    }

    const raw = await dockerApiRequest<RawDockerContainer[]>('/containers/json?all=1');
    const runningContainers = raw.filter((c) => (c.State || '').toLowerCase() === 'running');

    // Keep one live stats stream per running container; reads are then free.
    statsStreams.sync(runningContainers.map((c) => c.Id));

    // Inspect every container each cycle. Unlike stats, inspect returns
    // immediately, so this stays cheap even for a few dozen containers -- and
    // a restart loop has to be caught promptly to be worth catching at all.
    const detailEntries = await Promise.allSettled(
      raw.map((c) => fetchContainerDetail(c.Id).then((d) => [c.Id, d] as const))
    );
    const detailMap = new Map<string, ContainerDetail>();
    for (const res of detailEntries) {
      if (res.status === 'fulfilled' && res.value[1]) {
        detailMap.set(res.value[0], res.value[1]);
      }
    }

    // Resolve `container:<id>` network modes to a readable container name, so a
    // service sharing a VPN gateway's namespace can say whose it is.
    const nameById = new Map<string, string>();
    for (const c of raw) {
      const n = c.Names?.[0]?.replace(/^\//, '');
      if (n) {
        nameById.set(c.Id, n);
        nameById.set(c.Id.slice(0, 12), n);
      }
    }

    return raw.map((c) => {
      const rawName = c.Names && c.Names[0] ? c.Names[0].replace(/^\//, '') : c.Id.slice(0, 12);
      const shortId = c.Id.slice(0, 12);
      const detail = detailMap.get(c.Id);
      const liveStat = statsStreams.get(c.Id);
      const state = (c.State || 'running').toLowerCase() as ContainerItem['state'];

      let health: 'healthy' | 'unhealthy' | 'starting' | 'none' = 'none';
      const statusLower = (c.Status || '').toLowerCase();
      if (statusLower.includes('(healthy)')) {
        health = 'healthy';
      } else if (statusLower.includes('(unhealthy)')) {
        health = 'unhealthy';
      } else if (statusLower.includes('(health: starting)')) {
        health = 'starting';
      }

      // "container:abc123" — surface which container's network is shared.
      let networkParent: string | undefined;
      const nm = detail?.networkMode;
      if (nm?.startsWith('container:')) {
        const ref = nm.slice('container:'.length);
        networkParent = nameById.get(ref) ?? nameById.get(ref.slice(0, 12)) ?? ref.slice(0, 12);
      }

      let ports = (c.Ports || []).map((p) => ({
        privatePort: p.PrivatePort,
        publicPort: p.PublicPort,
        type: p.Type,
        ip: p.IP,
      }));

      // Host network mode: container shares the host network directly.
      // Docker's /containers/json does not report NAT port mappings in c.Ports,
      // but the container's exposed ports are directly listening on the host.
      const isHostNet = detail?.networkMode === 'host';
      if (ports.length === 0 && isHostNet && detail?.exposedPorts && detail.exposedPorts.length > 0) {
        ports = detail.exposedPorts.map((p) => ({
          ...p,
          publicPort: p.privatePort,
          ip: '0.0.0.0',
        }));
      }

      // Namespace guests (e.g. network_mode: container:gluetun):
      // Match the guest's exposed ports against the parent's published ports.
      if (ports.length === 0 && networkParent && detail?.exposedPorts && detail.exposedPorts.length > 0) {
        const parentRaw = raw.find((r) => {
          const rName = r.Names?.[0]?.replace(/^\//, '');
          return rName === networkParent || r.Id === networkParent || r.Id.startsWith(networkParent);
        });
        if (parentRaw) {
          const guestPortNums = new Set(detail.exposedPorts.map((p) => p.privatePort));
          const matchedPorts = (parentRaw.Ports || [])
            .filter((p) => guestPortNums.has(p.PrivatePort) && p.PublicPort)
            .map((p) => ({
              privatePort: p.PrivatePort,
              publicPort: p.PublicPort,
              type: p.Type,
              ip: p.IP,
            }));
          if (matchedPorts.length > 0) {
            ports = matchedPorts;
          }
        }
      }

      return {
        id: shortId,
        name: rawName,
        image: c.Image,
        state: ['running', 'exited', 'restarting', 'paused', 'dead', 'created'].includes(state)
          ? state
          : 'running',
        status: c.Status || 'Up',
        health,
        created: c.Created,
        composeProject: c.Labels?.['com.docker.compose.project'],
        alertsLabelOff: /^(off|false|0|no)$/i.test(c.Labels?.['guardian.alerts'] ?? '') || undefined,
        ports,
        cpuPercent: liveStat?.cpuPercent,
        cpuLimitCores: detail?.cpuLimitCores,
        /*
         * Docker's CPU% is per-core (100% = one full core), so the share of the
         * container's own allowance is that figure divided by the cores it may
         * use. This is what turns "57%" into "77% of cap".
         */
        cpuPercentOfLimit:
          liveStat?.cpuPercent !== undefined && detail?.cpuLimitCores
            ? Math.round((liveStat.cpuPercent / (detail.cpuLimitCores * 100)) * 1000) / 10
            : undefined,
        cpuThrottlingNow: liveStat?.throttlingNow,
        memoryBytes: liveStat?.memoryBytes,
        memoryLimitBytes: liveStat?.memoryLimitBytes,
        memoryLimitIsExplicit: detail?.memoryLimitConfigured !== undefined,
        blockReadBytesPerSec: liveStat?.blockReadBytesPerSec,
        blockWriteBytesPerSec: liveStat?.blockWriteBytesPerSec,
        networkRxBytesPerSec: liveStat?.networkRxBytesPerSec,
        networkTxBytesPerSec: liveStat?.networkTxBytesPerSec,
        statAgeMs: liveStat ? Date.now() - liveStat.timestamp : undefined,
        restartCount: detail?.restartCount,
        exitCode: detail?.exitCode,
        stateError: detail?.stateError,
        oomKilled: detail?.oomKilled,
        startedAt: detail?.startedAt,
        finishedAt: detail?.finishedAt,
        healthLog: detail?.healthLog,
        networkMode: detail?.networkMode,
        networkParent,
      };
    });
  } catch (err) {
    logger.warn('docker', 'Docker unreachable, using sample container list', err);
    return getMockHostContainers();
  }
}

export async function fetchDockerSystemDf(): Promise<DockerSystemDf | null> {
  try {
    if (!isDockerSocketAvailable()) {
      return getMockDockerDf();
    }

    const df = await dockerApiRequest<RawDockerSystemDf>('/system/df');
    let imagesTotal = 0;
    let imagesActive = 0;
    let imagesSize = 0;
    let imagesReclaimable = 0;
    let danglingBytes = 0;
    let danglingCount = 0;
    let unusedTaggedBytes = 0;
    let unusedTaggedCount = 0;

    if (df.Images) {
      imagesTotal = df.Images.length;
      for (const img of df.Images) {
        imagesSize += img.Size || 0;
        if (img.Containers > 0) {
          imagesActive += 1;
          continue;
        }

        // Only the layers unique to this image are actually freed; the rest is
        // shared with images that are still in use. Reporting raw Size
        // overstates what a prune returns, sometimes by a lot.
        const unique = Math.max(0, (img.Size || 0) - (img.SharedSize || 0));
        imagesReclaimable += unique;

        // No usable tag means dangling: an untagged layer left behind by a
        // rebuild, and the only thing `prune` (dangling filter) removes.
        const tags = (img.RepoTags || []).filter((t) => t && t !== '<none>:<none>');
        if (tags.length === 0) {
          danglingBytes += unique;
          danglingCount += 1;
        } else {
          unusedTaggedBytes += unique;
          unusedTaggedCount += 1;
        }
      }
    }

    let containersTotal = 0;
    let containersActive = 0;
    let containersSize = 0;
    if (df.Containers) {
      containersTotal = df.Containers.length;
      containersActive = df.Containers.length;
      for (const c of df.Containers) {
        containersSize += c.SizeRw || 0;
      }
    }

    let volumesTotal = 0;
    let volumesSize = 0;
    let volumesReclaimable = 0;
    if (df.Volumes) {
      volumesTotal = df.Volumes.length;
      for (const v of df.Volumes) {
        const sz = v.UsageData?.Size || 0;
        volumesSize += sz;
        if (v.UsageData?.RefCount === 0) {
          volumesReclaimable += sz;
        }
      }
    }

    const reclaimableTotalBytes = imagesReclaimable + volumesReclaimable;
    const gb = (reclaimableTotalBytes / (1024 * 1024 * 1024)).toFixed(1);

    return {
      imagesTotal,
      imagesActive,
      imagesSize,
      imagesReclaimable,
      containersTotal,
      containersActive,
      containersSize,
      volumesTotal,
      volumesSize,
      volumesReclaimable,
      reclaimableTotalBytes,
      reclaimableFormatted: `${gb} GB`,
      danglingBytes,
      danglingCount,
      unusedTaggedBytes,
      unusedTaggedCount,
    };
  } catch {
    return getMockDockerDf();
  }
}

/** Raw (possibly multiplexed) request, used for the log stream. */
function dockerRawRequest(path: string): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    if (!isDockerSocketAvailable()) {
      return reject(new Error('Docker socket not available'));
    }

    let settled = false;
    const req = http.request(
      { ...dockerTarget(), path, method: 'GET', headers: { Host: 'docker' } },
      (res) => {
        const chunks: Buffer[] = [];
        let size = 0;
        res.on('data', (chunk: Buffer) => {
          chunks.push(chunk);
          size += chunk.length;
          // Hard ceiling so a chatty container cannot exhaust memory.
          if (size > 4 * 1024 * 1024) {
            res.destroy();
          }
        });
        res.on('end', () => {
          if (settled) return;
          settled = true;
          const body = Buffer.concat(chunks);
          if (res.statusCode && res.statusCode >= 200 && res.statusCode < 300) {
            resolve(body);
          } else {
            reject(new Error(`Docker API error (${res.statusCode}): ${body.toString('utf8', 0, 200)}`));
          }
        });
        res.on('close', () => {
          if (settled) return;
          settled = true;
          resolve(Buffer.concat(chunks));
        });
      }
    );

    req.on('error', (err) => {
      if (settled) return;
      settled = true;
      reject(err);
    });
    req.setTimeout(8000, () => {
      if (settled) return;
      settled = true;
      req.destroy();
      reject(new Error('Docker log request timed out'));
    });
    req.end();
  });
}

export interface ContainerLogLine {
  stream: 'stdout' | 'stderr';
  timestamp: string | null;
  message: string;
}

/**
 * Splits Docker's multiplexed log stream.
 *
 * When a container has no TTY, the daemon frames each chunk with an 8-byte
 * header: byte 0 is the stream (1=stdout, 2=stderr), bytes 4–7 are the payload
 * length, big-endian. With a TTY the output is raw. Reading the frames is what
 * lets stderr be distinguished from stdout, which is the whole point of a log
 * viewer for debugging.
 */
function demuxDockerLogs(buffer: Buffer): ContainerLogLine[] {
  const lines: ContainerLogLine[] = [];

  const pushRaw = (stream: 'stdout' | 'stderr', text: string) => {
    for (const raw of text.split('\n')) {
      if (!raw.trim()) continue;
      // `timestamps=1` prefixes an RFC3339 stamp; split it off for display.
      const match = raw.match(/^(\d{4}-\d{2}-\d{2}T[\d:.]+Z?)\s?([\s\S]*)$/);
      lines.push({
        stream,
        timestamp: match ? match[1] : null,
        message: (match ? match[2] : raw).replace(/\r$/, ''),
      });
    }
  };

  let offset = 0;
  let framed = false;

  while (offset + 8 <= buffer.length) {
    const streamByte = buffer[offset];
    // A valid header has a known stream byte and three zero padding bytes.
    if (
      (streamByte === 1 || streamByte === 2) &&
      buffer[offset + 1] === 0 &&
      buffer[offset + 2] === 0 &&
      buffer[offset + 3] === 0
    ) {
      const length = buffer.readUInt32BE(offset + 4);
      if (offset + 8 + length > buffer.length) break;
      framed = true;
      pushRaw(
        streamByte === 2 ? 'stderr' : 'stdout',
        buffer.toString('utf8', offset + 8, offset + 8 + length)
      );
      offset += 8 + length;
    } else {
      break;
    }
  }

  // TTY containers emit an unframed stream; treat the whole body as stdout.
  if (!framed) {
    pushRaw('stdout', buffer.toString('utf8'));
  }

  return lines;
}

export interface ContainerMount {
  /** Path on the host. */
  source: string;
  /** Path as the container sees it. */
  destination: string;
}

/**
 * A container's bind mounts, for translating its paths into host paths.
 *
 * A download client reports paths in its own namespace -- `/downloads/Foo` --
 * which means nothing to a process outside it. The daemon knows the mapping, so
 * asking it is more reliable than making the operator restate the layout in
 * configuration and keep the two in sync.
 *
 * Fetched on demand rather than folded into the container list: this is only
 * needed by the slow reclaim scan, and adding it to every snapshot would put a
 * mount table for every container into each SSE frame.
 */
export async function fetchContainerMounts(id: string): Promise<ContainerMount[]> {
  try {
    const raw = await dockerApiRequest<{
      Mounts?: Array<{ Source?: string; Destination?: string }>;
    }>(`/containers/${id}/json`);

    return (raw.Mounts ?? [])
      .filter((m): m is { Source: string; Destination: string } =>
        Boolean(m.Source && m.Destination)
      )
      .map((m) => ({ source: m.Source, destination: m.Destination }))
      // Longest destination first, so `/downloads/complete` wins over
      // `/downloads` when both could match a path.
      .sort((a, b) => b.destination.length - a.destination.length);
  } catch {
    return [];
  }
}

export async function fetchContainerLogs(
  idOrName: string,
  tail: number = 200,
  sinceEpochSec?: number
): Promise<ContainerLogLine[]> {
  const safeTail = Math.min(Math.max(Math.round(tail) || 200, 1), 2000);
  /*
   * `since` bounds the read to what has appeared recently, which is what makes
   * repeated sampling affordable: without it every pass re-reads the same tail
   * and there is no way to tell an old error from a new one.
   */
  const sinceParam =
    sinceEpochSec && Number.isFinite(sinceEpochSec)
      ? `&since=${Math.floor(sinceEpochSec)}`
      : '';
  const buffer = await dockerRawRequest(
    `/containers/${encodeURIComponent(idOrName)}/logs?stdout=1&stderr=1&timestamps=1&tail=${safeTail}${sinceParam}`
  );
  return demuxDockerLogs(buffer);
}

/**
 * Removes unused images.
 *
 * `dangling` (the default) deletes only untagged leftovers and is always safe.
 * `all` also deletes tagged images that no container currently uses — which
 * frees considerably more, at the cost of re-pulling them on next start. The
 * caller has to ask for that explicitly.
 */
export async function pruneDockerImages(
  scope: 'dangling' | 'all' = 'dangling'
): Promise<{ spaceReclaimedBytes: number; scope: string }> {
  try {
    if (!isDockerSocketAvailable()) {
      return { spaceReclaimedBytes: 0, scope };
    }

    const filters =
      scope === 'all'
        ? encodeURIComponent(JSON.stringify({ dangling: ['false'] }))
        : encodeURIComponent(JSON.stringify({ dangling: ['true'] }));

    const res = await dockerApiRequest<{ SpaceReclaimed?: number }>(
      `/images/prune?filters=${filters}`,
      'POST'
    );
    return { spaceReclaimedBytes: res.SpaceReclaimed || 0, scope };
  } catch (err) {
    throw new Error(`Failed to prune Docker images: ${(err as Error).message}`);
  }
}

/**
 * Restarts a container by ID or name using Docker API.
 */
export async function restartContainer(idOrName: string, timeoutSec: number = 10): Promise<void> {
  if (!isDockerSocketAvailable()) {
    throw new Error('Docker daemon socket is unavailable');
  }
  const timeoutMs = (timeoutSec + 5) * 1000;
  await dockerApiRequest(`/containers/${encodeURIComponent(idOrName)}/restart?t=${timeoutSec}`, 'POST', undefined, timeoutMs);
}

/**
 * Stops a container by ID or name.
 */
export async function stopContainer(idOrName: string, timeoutSec: number = 10): Promise<void> {
  if (!isDockerSocketAvailable()) {
    throw new Error('Docker daemon socket is unavailable');
  }
  const timeoutMs = (timeoutSec + 5) * 1000;
  await dockerApiRequest(`/containers/${encodeURIComponent(idOrName)}/stop?t=${timeoutSec}`, 'POST', undefined, timeoutMs);
}

/**
 * Starts a container by ID or name.
 */
export async function startContainer(idOrName: string): Promise<void> {
  if (!isDockerSocketAvailable()) {
    throw new Error('Docker daemon socket is unavailable');
  }
  await dockerApiRequest(`/containers/${encodeURIComponent(idOrName)}/start`, 'POST', undefined, 30000);
}

/**
 * Pulls the latest version of a Docker image from registry.
 */
export function pullDockerImage(imageName: string): Promise<string> {
  return new Promise((resolve, reject) => {
    if (!isDockerSocketAvailable()) {
      return reject(new Error('Docker daemon socket is unavailable'));
    }

    let fromImage = imageName;
    let tag = '';
    const lastSlash = imageName.lastIndexOf('/');
    const lastColon = imageName.lastIndexOf(':');
    if (lastColon > lastSlash) {
      fromImage = imageName.slice(0, lastColon);
      tag = imageName.slice(lastColon + 1);
    }

    const pullPath = tag
      ? `/images/create?fromImage=${encodeURIComponent(fromImage)}&tag=${encodeURIComponent(tag)}`
      : `/images/create?fromImage=${encodeURIComponent(fromImage)}`;

    let isSettled = false;
    const req = http.request(
      {
        ...dockerTarget(),
        path: pullPath,
        method: 'POST',
        headers: { Host: 'docker' },
      },
      (res) => {
        let data = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => {
          data += chunk;
        });
        res.on('end', () => {
          if (isSettled) return;
          isSettled = true;
          if (res.statusCode && res.statusCode >= 200 && res.statusCode < 300) {
            // Verify if any line in the JSON stream reported a pull failure
            const lines = data.trim().split('\n');
            for (const line of lines) {
              try {
                const parsed = JSON.parse(line.trim());
                if (parsed.error || parsed.errorDetail) {
                  return reject(
                    new Error(
                      parsed.error || parsed.errorDetail?.message || `Failed to pull image ${imageName}`
                    )
                  );
                }
              } catch {
                // Ignore unparseable chunk fragments
              }
            }
            resolve(data);
          } else {
            reject(new Error(`Failed to pull image ${imageName} (${res.statusCode}): ${data.slice(0, 120)}`));
          }
        });
      }
    );

    req.on('error', (err) => {
      if (isSettled) return;
      isSettled = true;
      reject(err);
    });

    // Timeout after 10 minutes for slow connections or huge images
    req.setTimeout(600_000, () => {
      if (isSettled) return;
      isSettled = true;
      req.destroy();
      reject(new Error(`Pulling image ${imageName} timed out after 10 minutes`));
    });

    req.end();
  });
}

interface InspectContainerResult {
  Id: string;
  Name: string;
  Config?: Record<string, unknown> & { Image: string };
  HostConfig?: Record<string, unknown>;
  NetworkSettings?: {
    Networks?: Record<string, unknown>;
  };
}

/**
 * Pulls the latest image and recreates/restarts the container with the same configuration.
 */
export async function updateAndRecreateContainer(
  idOrName: string
): Promise<{ newId: string; image: string }> {
  if (!isDockerSocketAvailable()) {
    throw new Error('Docker daemon socket is unavailable');
  }

  // 1. Inspect existing container to get its exact configuration
  const inspectData = await dockerApiRequest<InspectContainerResult>(
    `/containers/${encodeURIComponent(idOrName)}/json`,
    'GET',
    undefined,
    15000
  );
  if (!inspectData || !inspectData.Config) {
    throw new Error(`Could not inspect container ${idOrName}`);
  }

  const rawName = (inspectData.Name || idOrName).replace(/^\//, '');
  let imageToPull = inspectData.Config.Image;
  const labels = inspectData.Config.Labels as Record<string, string> | undefined;
  const composeImage = labels?.['com.docker.compose.image'];
  if (imageToPull.startsWith('sha256:') && composeImage && !composeImage.startsWith('sha256:')) {
    imageToPull = composeImage;
  }

  const config = inspectData.Config;
  const hostConfig = inspectData.HostConfig;
  const networkSettings = inspectData.NetworkSettings;
  const endpointsConfig = networkSettings?.Networks;

  const sanitizedEndpointsConfig: Record<string, unknown> = {};
  if (endpointsConfig && typeof endpointsConfig === 'object') {
    for (const [netName, netSettings] of Object.entries(endpointsConfig)) {
      const ns = netSettings as Record<string, unknown>;
      sanitizedEndpointsConfig[netName] = {
        IPAMConfig: ns.IPAMConfig,
        Links: ns.Links,
        Aliases: ns.Aliases,
      };
    }
  }
  const networkingConfig = Object.keys(sanitizedEndpointsConfig).length > 0
    ? { EndpointsConfig: sanitizedEndpointsConfig }
    : undefined;

  logger.info('docker', `Pulling updated image for ${rawName}: ${imageToPull}`);

  // 2. Pull the latest image
  await pullDockerImage(imageToPull);

  // Self-update handling: If Guardian is updating itself, spawn a detached helper runner
  const myHostname = os.hostname();
  const isSelf =
    inspectData.Id.startsWith(myHostname) ||
    myHostname.startsWith(inspectData.Id.slice(0, 12)) ||
    rawName.toLowerCase() === 'guardian';

  if (isSelf) {
    logger.info('docker', `Self-update detected for ${rawName}. Spawning detached update runner...`);
    const createBody = {
      ...config,
      Image: imageToPull,
      HostConfig: hostConfig,
      NetworkingConfig: networkingConfig,
    };

    const runnerScript = `
const http = require('http');
function req(p, m, b) {
  return new Promise((resolve, reject) => {
    const r = http.request({ socketPath: '/var/run/docker.sock', path: p, method: m, headers: { Host: 'docker', 'Content-Type': 'application/json' } }, res => {
      let d = ''; res.on('data', c => d += c); res.on('end', () => resolve(d));
    });
    r.on('error', reject);
    if (b) r.write(JSON.stringify(b));
    r.end();
  });
}
async function run() {
  await new Promise(r => setTimeout(r, 1200));
  console.log('Stopping old container...');
  await req('/containers/${encodeURIComponent(inspectData.Id)}/stop?t=15', 'POST').catch(() => {});
  console.log('Deleting old container...');
  await req('/containers/${encodeURIComponent(inspectData.Id)}?v=false&force=true', 'DELETE').catch(() => {});
  console.log('Creating updated container...');
  const createRes = JSON.parse(await req('/containers/create?name=${encodeURIComponent(rawName)}', 'POST', ${JSON.stringify(createBody)}));
  console.log('Starting updated container...', createRes);
  await req('/containers/' + createRes.Id + '/start', 'POST');
  console.log('Self-update succeeded!');
}
run().catch(e => console.error('Self-update runner error', e));
`.trim();

    const helper = await dockerApiRequest<{ Id: string }>('/containers/create', 'POST', {
      Image: imageToPull,
      Cmd: ['node', '-e', runnerScript],
      HostConfig: {
        AutoRemove: true,
        Binds: ['/var/run/docker.sock:/var/run/docker.sock'],
      },
    }, 30000);

    if (helper?.Id) {
      await dockerApiRequest(`/containers/${helper.Id}/start`, 'POST', undefined, 30000);
    }

    return { newId: 'self-updating', image: imageToPull };
  }

  logger.info('docker', `Stopping old container ${rawName}...`);
  // 3. Stop the container
  try {
    await stopContainer(idOrName, 15);
  } catch {
    // Might already be stopped
  }

  // 4. Rename old container temporarily to avoid name conflicts
  const tempName = `${rawName}_old_${Date.now()}`;
  try {
    await dockerApiRequest(
      `/containers/${encodeURIComponent(idOrName)}/rename?name=${encodeURIComponent(tempName)}`,
      'POST',
      undefined,
      30000
    );
  } catch (err) {
    logger.warn('docker', `Failed to rename container before recreate, removing directly`, err);
    await dockerApiRequest(`/containers/${encodeURIComponent(idOrName)}?v=false&force=true`, 'DELETE', undefined, 30000);
  }

  // Disconnect temp container from networks so the replacement container can bind the same IPs/aliases
  if (endpointsConfig && typeof endpointsConfig === 'object') {
    for (const netName of Object.keys(endpointsConfig)) {
      try {
        await dockerApiRequest(`/networks/${encodeURIComponent(netName)}/disconnect`, 'POST', {
          Container: tempName,
          Force: true,
        }, 15000);
      } catch {
        // Network might already be detached or host network
      }
    }
  }

  // 5. Create the replacement container with the same configuration and updated image
  let newContainerId: string;
  try {
    const createBody = {
      ...config,
      Image: imageToPull,
      HostConfig: hostConfig,
      NetworkingConfig: networkingConfig,
    };

    const created = await dockerApiRequest<{ Id: string }>(
      `/containers/create?name=${encodeURIComponent(rawName)}`,
      'POST',
      createBody,
      30000
    );
    newContainerId = created.Id;
  } catch (createErr) {
    // Attempt rollback if recreation failed
    logger.error('docker', `Failed to create new container for ${rawName}, attempting rollback`, createErr);
    try {
      if (endpointsConfig && typeof endpointsConfig === 'object') {
        for (const [netName, netSettings] of Object.entries(endpointsConfig)) {
          try {
            await dockerApiRequest(`/networks/${encodeURIComponent(netName)}/connect`, 'POST', {
              Container: tempName,
              EndpointConfig: netSettings,
            }, 15000);
          } catch {}
        }
      }
      await dockerApiRequest(
        `/containers/${encodeURIComponent(tempName)}/rename?name=${encodeURIComponent(rawName)}`,
        'POST',
        undefined,
        30000
      );
      await startContainer(rawName);
    } catch {}
    throw new Error(`Failed to recreate container ${rawName}: ${(createErr as Error).message}`);
  }

  // 6. Start the new container
  try {
    await startContainer(newContainerId);
  } catch (startErr) {
    logger.error('docker', `Failed to start new container ${rawName}, rolling back`, startErr);
    try {
      await dockerApiRequest(`/containers/${encodeURIComponent(newContainerId)}?v=false&force=true`, 'DELETE', undefined, 30000);
      if (endpointsConfig && typeof endpointsConfig === 'object') {
        for (const [netName, netSettings] of Object.entries(endpointsConfig)) {
          try {
            await dockerApiRequest(`/networks/${encodeURIComponent(netName)}/connect`, 'POST', {
              Container: tempName,
              EndpointConfig: netSettings,
            }, 15000);
          } catch {}
        }
      }
      await dockerApiRequest(
        `/containers/${encodeURIComponent(tempName)}/rename?name=${encodeURIComponent(rawName)}`,
        'POST',
        undefined,
        30000
      );
      await startContainer(rawName);
      logger.info('docker', `Rolled ${rawName} back to the previous container`);
    } catch (rollbackErr) {
      logger.error('docker', `Rollback failed for ${rawName}; ${tempName} may still exist`, rollbackErr);
    }
    throw new Error(`New container failed to start, rolled back: ${(startErr as Error).message}`);
  }

  // 7. Clean up the old container
  try {
    await dockerApiRequest(`/containers/${encodeURIComponent(tempName)}?v=false&force=true`, 'DELETE', undefined, 30000);
  } catch {
    // Ignore cleanup error
  }

  logger.info('docker', `Successfully updated and started container ${rawName} (${newContainerId.slice(0, 12)})`);
  return { newId: newContainerId, image: imageToPull };
}

/**
 * Executes a host power action (reboot or shutdown) via Docker Engine socket.
 * Spawns a privileged runner connected to host PID/IPC namespace to trigger the host kernel/systemd.
 */
export async function executeHostPowerViaDocker(action: PowerAction): Promise<void> {
  if (!isDockerSocketAvailable()) {
    throw new Error('Docker socket unavailable for power action');
  }

  // Find an existing image on the host so we don't trigger a network pull
  let image = 'alpine:latest';
  try {
    const images = await dockerApiRequest<Array<{ RepoTags?: string[] }>>('/images/json');
    if (images && images.length > 0) {
      const valid = images.find((img) => img.RepoTags && img.RepoTags.length > 0 && !img.RepoTags[0].includes('<none>'));
      if (valid?.RepoTags?.[0]) {
        image = valid.RepoTags[0];
      }
    }
  } catch {
    // Keep fallback image
  }

  const sysrqChar = action === 'reboot' ? 'b' : 'o';
  const sysCmd = action === 'reboot' ? 'reboot' : 'poweroff';

  // Shell script: try systemctl via nsenter first, fallback to sysrq-trigger or direct power command
  const script = `
    if command -v nsenter >/dev/null 2>&1; then
      nsenter -t 1 -m -u -i -n -p -- systemctl ${sysCmd} 2>/dev/null || nsenter -t 1 -m -u -i -n -p -- shutdown -h now 2>/dev/null
    fi
    echo 1 > /proc/sys/kernel/sysrq 2>/dev/null
    echo s > /proc/sysrq-trigger 2>/dev/null
    echo u > /proc/sysrq-trigger 2>/dev/null
    echo ${sysrqChar} > /proc/sysrq-trigger 2>/dev/null
    ${sysCmd} -f 2>/dev/null || true
  `.trim();

  const createRes = await dockerApiRequest<{ Id: string }>('/containers/create', 'POST', {
    Image: image,
    Cmd: ['sh', '-c', script],
    HostConfig: {
      AutoRemove: true,
      Privileged: true,
      PidMode: 'host',
      IpcMode: 'host',
      Binds: ['/proc:/proc:rw', '/sys:/sys:rw'],
    },
  });

  if (createRes?.Id) {
    await dockerApiRequest(`/containers/${createRes.Id}/start`, 'POST');
  }
}

function getMockHostContainers(): ContainerItem[] {
  return [
    {
      id: 'c10101010101',
      name: 'jellyfin',
      image: 'jellyfin/jellyfin:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8096, publicPort: 8096, type: 'tcp' }],
      cpuPercent: 1.2,
      memoryBytes: 180 * 1024 * 1024,
    },
    {
      id: 'c20202020202',
      name: 'seerr',
      image: 'fallenbagel/jellyseerr:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 5055, publicPort: 5055, type: 'tcp' }],
      cpuPercent: 0.4,
      memoryBytes: 95 * 1024 * 1024,
    },
    {
      id: 'c30303030303',
      name: 'radarr',
      image: 'lscr.io/linuxserver/radarr:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 7878, publicPort: 7878, type: 'tcp' }],
      cpuPercent: 0.3,
      memoryBytes: 110 * 1024 * 1024,
    },
    {
      id: 'c40404040404',
      name: 'sonarr',
      image: 'lscr.io/linuxserver/sonarr:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8989, publicPort: 8989, type: 'tcp' }],
      cpuPercent: 0.3,
      memoryBytes: 115 * 1024 * 1024,
    },
    {
      id: 'c50505050505',
      name: 'prowlarr',
      image: 'lscr.io/linuxserver/prowlarr:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 9696, publicPort: 9696, type: 'tcp' }],
      cpuPercent: 0.2,
      memoryBytes: 75 * 1024 * 1024,
    },
    {
      id: 'c60606060606',
      name: 'bazarr',
      image: 'lscr.io/linuxserver/bazarr:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 6767, publicPort: 6767, type: 'tcp' }],
      cpuPercent: 0.2,
      memoryBytes: 68 * 1024 * 1024,
    },
    {
      id: 'c70707070707',
      name: 'qbittorrent',
      image: 'lscr.io/linuxserver/qbittorrent:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8081, publicPort: 8081, type: 'tcp' }],
      cpuPercent: 0.8,
      memoryBytes: 140 * 1024 * 1024,
    },
    {
      id: 'c80808080808',
      name: 'homeassistant',
      image: 'ghcr.io/home-assistant/home-assistant:stable',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8123, publicPort: 8123, type: 'tcp' }],
      cpuPercent: 0.5,
      memoryBytes: 160 * 1024 * 1024,
    },
    {
      id: 'c90909090909',
      name: 'zennotes',
      image: 'zennotes:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8001, publicPort: 8001, type: 'tcp' }],
      cpuPercent: 0.1,
      memoryBytes: 42 * 1024 * 1024,
    },
    {
      id: 'ca0a0a0a0a0a',
      name: 'pelagica',
      image: 'pelagica:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8002, publicPort: 8002, type: 'tcp' }],
      cpuPercent: 0.1,
      memoryBytes: 38 * 1024 * 1024,
    },
    {
      id: 'cb0b0b0b0b0b',
      name: 'cleanuparr',
      image: 'cleanuparr:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 11011, publicPort: 11011, type: 'tcp' }],
      cpuPercent: 0.1,
      memoryBytes: 30 * 1024 * 1024,
    },
    {
      id: 'cc0c0c0c0c0c',
      name: 'trawl',
      image: 'trawl:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8191, publicPort: 8191, type: 'tcp' }],
      cpuPercent: 0.1,
      memoryBytes: 55 * 1024 * 1024,
    },
    {
      id: 'cd0d0d0d0d0d',
      name: 'llm-wiki-web',
      image: 'llm-wiki-web:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'llm-wiki',
      ports: [{ privatePort: 8080, publicPort: 8080, type: 'tcp' }],
      cpuPercent: 0.3,
      memoryBytes: 90 * 1024 * 1024,
    },
    {
      id: 'ce0e0e0e0e0e',
      name: 'code-server',
      image: 'lscr.io/linuxserver/code-server:latest',
      state: 'running',
      status: 'Up 2 days',
      health: 'none',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [{ privatePort: 8443, publicPort: 8443, type: 'tcp' }],
      cpuPercent: 0.2,
      memoryBytes: 120 * 1024 * 1024,
    },
    {
      id: 'cf0f0f0f0f0f',
      name: 'gluetun',
      image: 'qmcgaw/gluetun:latest',
      state: 'running',
      status: 'Up 2 days (healthy)',
      health: 'healthy',
      created: 1723500000,
      composeProject: 'media_stack',
      ports: [],
      cpuPercent: 0.1,
      memoryBytes: 25 * 1024 * 1024,
    },
  ];
}

function getMockDockerDf(): DockerSystemDf {
  return {
    imagesTotal: 47,
    imagesActive: 16,
    imagesSize: 28.99 * 1024 * 1024 * 1024,
    imagesReclaimable: 16.4 * 1024 * 1024 * 1024,
    containersTotal: 16,
    containersActive: 16,
    containersSize: 1.2 * 1024 * 1024 * 1024,
    volumesTotal: 12,
    volumesSize: 5.4 * 1024 * 1024 * 1024,
    volumesReclaimable: 0,
    reclaimableTotalBytes: 16.4 * 1024 * 1024 * 1024,
    reclaimableFormatted: '16.4 GB',
    danglingBytes: 4.2 * 1024 * 1024 * 1024,
    danglingCount: 9,
    unusedTaggedBytes: 12.2 * 1024 * 1024 * 1024,
    unusedTaggedCount: 22,
  };
}
