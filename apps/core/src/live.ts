import crypto from 'node:crypto';
import type { Response } from 'express';
import type {
  FullDashboardState,
  HealthCheckSummary,
  LiveContainers,
  LiveHost,
  LiveNetwork,
  LiveProblems,
  LiveRouters,
  LiveStorage,
  LiveSummary,
  LiveTopic,
  PublicContainerItem,
  PublicDashboardState,
} from './types.js';
import { redactState } from './redact.js';
import { activeProblems } from './derive/alerts.js';

/* ------------------------------------------------------------------ *
 * Topic-based live transport
 *
 * The old stream pushed the whole dashboard (~108 KB raw) every tick to every
 * client, including a phone that only shows the Glance screen. Clients now
 * subscribe to what they render:
 *
 *   GET /live?topics=summary,containers
 *
 * Each SSE event is named after its topic and carries `id: <seq>`.
 *   summary     every tick; verdict, top problems, KPIs (under 3 KB)
 *   problems    on connect, then when the full problem list changes
 *   containers  snapshot on connect, then diffs keyed by id (`baseSeq` chains them)
 *   host        every tick; host telemetry (with disk I/O rates) minus volumes and network
 *   storage     on connect, then on a meaningful change (a whole percent of a volume,
 *               SMART, trends, reclaim) or at most once a minute for byte-level drift
 *   network     every tick; interfaces, WAN, probes
 *   routers     on connect, then only when it changes
 *
 * A client that sees a containers diff whose `baseSeq` is not the last seq it
 * applied has missed one: it reconnects and gets a fresh snapshot.
 *
 * `history` is not pushed. Clients fetch `GET /history/recent` once and append
 * `summary.point` each tick.
 * ------------------------------------------------------------------ */

export const LIVE_TOPICS: readonly LiveTopic[] = ['summary', 'problems', 'containers', 'host', 'storage', 'network', 'routers'];
export const SUMMARY_MAX_PROBLEMS = 8;
/** Byte-level drift in volume usage is sent at most this often. */
const STORAGE_DRIFT_MS = 60_000;
const HEALTH_OUTPUT_MAX = 120;

/** `?topics=a,b`; unknown names are ignored. Empty means none (legacy full frames). */
export function parseTopics(raw: unknown): Set<LiveTopic> {
  const out = new Set<LiveTopic>();
  if (typeof raw !== 'string') return out;
  for (const t of raw.split(',')) {
    const name = t.trim() as LiveTopic;
    if (LIVE_TOPICS.includes(name)) out.add(name);
  }
  return out;
}

/* ------------------------------ trimming ------------------------------ */

export function lastHealthCheck(c: Pick<PublicContainerItem, 'healthLog'>): HealthCheckSummary | undefined {
  const last = c.healthLog?.[c.healthLog.length - 1];
  if (!last) return undefined;
  const output = last.output.replace(/\s+/g, ' ').trim();
  return {
    start: last.start,
    exitCode: last.exitCode,
    output: output.length > HEALTH_OUTPUT_MAX ? `${output.slice(0, HEALTH_OUTPUT_MAX - 1)}…` : output,
  };
}

/** A container as lists carry it: the healthcheck log becomes its newest entry, trimmed. */
export function trimContainer(c: PublicContainerItem): PublicContainerItem {
  if (!c.healthLog) return c;
  const { healthLog: _log, ...rest } = c;
  const last = lastHealthCheck(c);
  return last ? { ...rest, lastHealthCheck: last } : rest;
}

/** The public state as list payloads carry it (`/status`, legacy `/live`). */
export function trimState(state: PublicDashboardState): PublicDashboardState {
  return { ...state, containers: state.containers.map(trimContainer) };
}

/* ------------------------------ builders ------------------------------ */

export function buildSummary(state: FullDashboardState | PublicDashboardState, seq: number): LiveSummary {
  const { host } = state;
  const point = state.history[state.history.length - 1] ?? {
    timestamp: host.timestamp,
    cpu: host.cpu.usagePercent,
    ram: host.memory.usedPercent,
    netRx: 0,
    netTx: 0,
    temp: 0,
  };
  const problems = state.problems ?? [];
  // Unmuted first, so a phone that shows a handful leads with what can page.
  const ordered = [...activeProblems(problems), ...problems.filter((p) => p.muted)];
  const glance = state.glance;
  if (!glance) throw new Error('buildSummary needs a derived glance');

  return {
    seq,
    timestamp: host.timestamp,
    hostname: host.hostname,
    os: host.os,
    uptimeSeconds: host.uptimeSeconds,
    glance,
    problems: ordered.slice(0, SUMMARY_MAX_PROBLEMS),
    problemCount: problems.length,
    kpi: {
      cpuPercent: host.cpu.usagePercent,
      iowaitPercent: host.cpu.iowaitPercent,
      memoryPercent: host.memory.usedPercent,
      ...(host.memory.swapTotalBytes > 0 ? { swapPercent: host.memory.swapPercent } : {}),
      netRxBytesPerSec: point.netRx,
      netTxBytesPerSec: point.netTx,
      ...(glance.cpuTempC !== undefined ? { tempC: glance.cpuTempC } : {}),
    },
    point,
    sources: state.sources,
  };
}

function buildHost(state: PublicDashboardState, seq: number): LiveHost {
  const { disks: _d, physicalDisks: _p, wan: _w, network: _n, ...host } = state.host;
  return { seq, ...host };
}

function buildStorage(state: PublicDashboardState, seq: number): LiveStorage {
  return {
    seq,
    disks: state.host.disks,
    physicalDisks: state.host.physicalDisks ?? [],
    diskTrends: state.diskTrends ?? [],
    ...(state.reclaim ? { reclaim: state.reclaim } : {}),
    dockerDf: state.dockerDf,
  };
}

function buildNetwork(state: PublicDashboardState, seq: number): LiveNetwork {
  return {
    seq,
    interfaces: state.host.network,
    ...(state.host.wan ? { wan: state.host.wan } : {}),
    probes: state.probes,
  };
}

function buildRouters(state: PublicDashboardState, seq: number): LiveRouters {
  return {
    seq,
    ...(state.router ? { router: state.router } : {}),
    ...(state.routers ? { routers: state.routers } : {}),
  };
}

/** Fingerprint for change detection; `seq` is excluded by the callers. */
function fingerprint(value: unknown): string {
  return crypto.createHash('sha1').update(JSON.stringify(value)).digest('base64');
}

/* ------------------------------ the hub ------------------------------ */

interface ContainersBaseline {
  byId: Map<string, string>;
  customApps: string;
  serviceHealth: string;
  logSignals: string;
}

interface Tick {
  seq: number;
  state: PublicDashboardState;
  summary: LiveSummary;
  containersSnapshot: LiveContainers;
  containersDiff: LiveContainers | null;
  storage: LiveStorage;
  storageChanged: boolean;
  routers: LiveRouters;
  routersChanged: boolean;
  problems: LiveProblems;
  problemsChanged: boolean;
}

export function sseEvent(event: string | null, data: unknown, id?: number): string {
  return `${id !== undefined ? `id: ${id}\n` : ''}${event ? `event: ${event}\n` : ''}data: ${JSON.stringify(data)}\n\n`;
}

export class LiveHub {
  private seq = 0;
  private current: Tick | null = null;
  private baseline: ContainersBaseline | null = null;
  /** The raw state the current tick was built from; a new object means a new sample. */
  private source: FullDashboardState | null = null;
  private storagePrint = '';
  private storageCoarsePrint = '';
  private storageSentAt = 0;
  private routersPrint = '';
  private problemsPrint = '';
  /** Topic subscribers. Legacy (no topics) clients get full frames. */
  private readonly clients = new Map<Response, Set<LiveTopic>>();

  constructor(private readonly write: (res: Response, chunk: string) => void) {}

  get size(): number {
    return this.clients.size;
  }

  get lastSeq(): number {
    return this.seq;
  }

  /** The summary for `state`, for `GET /summary`. Advances (and fans out) if it is newer. */
  summaryFor(state: FullDashboardState): LiveSummary {
    return this.ensureCurrent(state).summary;
  }

  /** Computes this tick's payloads once and fans them out. */
  publish(state: FullDashboardState): void {
    if (state === this.source && this.current) return;
    const tick = this.advance(state);
    for (const [res, topics] of this.clients) {
      try {
        this.write(res, this.tickChunk(tick, topics));
      } catch {
        this.clients.delete(res);
      }
    }
  }

  /** Registers a client and sends it a full picture of every topic it asked for. */
  attach(res: Response, topics: Set<LiveTopic>, state: FullDashboardState): void {
    // A newer sample than the last tick must reach existing clients as a diff
    // before this one gets its snapshot, or the diff chain would fork.
    const tick = this.ensureCurrent(state);
    this.clients.set(res, topics);
    this.write(res, this.snapshotChunk(tick, topics));
  }

  detach(res: Response): void {
    this.clients.delete(res);
  }

  closeAll(): void {
    for (const res of this.clients.keys()) {
      try {
        res.end();
      } catch {
        // already gone
      }
    }
    this.clients.clear();
  }

  private ensureCurrent(state: FullDashboardState): Tick {
    if (!this.current || state !== this.source) this.publish(state);
    return this.current as Tick;
  }

  private advance(raw: FullDashboardState): Tick {
    this.source = raw;
    this.seq += 1;
    const seq = this.seq;
    const state = trimState(redactState(raw));

    const containers = state.containers;
    const customApps = state.config.customApps;
    const serviceHealth = state.serviceHealth ?? [];
    const logSignals = state.logSignals ?? [];

    const next: ContainersBaseline = {
      byId: new Map(containers.map((c) => [c.id, JSON.stringify(c)])),
      customApps: JSON.stringify(customApps),
      serviceHealth: JSON.stringify(serviceHealth),
      logSignals: JSON.stringify(logSignals),
    };

    let containersDiff: LiveContainers | null = null;
    const prev = this.baseline;
    if (prev && this.current) {
      const upserts = containers.filter((c) => prev.byId.get(c.id) !== next.byId.get(c.id));
      const removed = [...prev.byId.keys()].filter((id) => !next.byId.has(id));
      containersDiff = {
        kind: 'diff',
        seq,
        baseSeq: this.current.seq,
        upserts,
        removed,
        ...(prev.customApps !== next.customApps ? { customApps } : {}),
        ...(prev.serviceHealth !== next.serviceHealth ? { serviceHealth } : {}),
        ...(prev.logSignals !== next.logSignals ? { logSignals } : {}),
      };
    }
    this.baseline = next;

    const storage = buildStorage(state, seq);
    const storagePrint = fingerprint({ ...storage, seq: 0 });
    // Used bytes move on every sample on a live host; whole percents do not.
    const storageCoarsePrint = fingerprint({
      ...storage,
      seq: 0,
      disks: storage.disks.map((d) => [d.mountPoint, d.totalBytes, Math.round(d.usedPercent)]),
      dockerDf: undefined,
    });
    const now = Date.now();
    const storageChanged =
      storageCoarsePrint !== this.storageCoarsePrint ||
      (storagePrint !== this.storagePrint && now - this.storageSentAt >= STORAGE_DRIFT_MS);
    if (storageChanged) {
      this.storagePrint = storagePrint;
      this.storageCoarsePrint = storageCoarsePrint;
      this.storageSentAt = now;
    }

    const routers = buildRouters(state, seq);
    const routersPrint = fingerprint({ ...routers, seq: 0 });
    const routersChanged = routersPrint !== this.routersPrint;
    this.routersPrint = routersPrint;

    const problems: LiveProblems = { seq, problems: state.problems ?? [] };
    const problemsPrint = fingerprint(problems.problems);
    const problemsChanged = problemsPrint !== this.problemsPrint;
    this.problemsPrint = problemsPrint;

    this.current = {
      seq,
      problems,
      problemsChanged,
      state,
      summary: buildSummary(state, seq),
      containersSnapshot: { kind: 'snapshot', seq, containers, customApps, serviceHealth, logSignals },
      containersDiff,
      storage,
      storageChanged,
      routers,
      routersChanged,
    };
    return this.current;
  }

  private snapshotChunk(tick: Tick, topics: Set<LiveTopic>): string {
    if (topics.size === 0) return sseEvent(null, tick.state);
    let out = '';
    for (const topic of LIVE_TOPICS) {
      if (!topics.has(topic)) continue;
      out += sseEvent(topic, this.payload(tick, topic, true), tick.seq);
    }
    return out;
  }

  private tickChunk(tick: Tick, topics: Set<LiveTopic>): string {
    if (topics.size === 0) return sseEvent(null, tick.state);
    let out = '';
    for (const topic of LIVE_TOPICS) {
      if (!topics.has(topic)) continue;
      if (topic === 'storage' && !tick.storageChanged) continue;
      if (topic === 'routers' && !tick.routersChanged) continue;
      if (topic === 'problems' && !tick.problemsChanged) continue;
      out += sseEvent(topic, this.payload(tick, topic, false), tick.seq);
    }
    return out;
  }

  private payload(tick: Tick, topic: LiveTopic, snapshot: boolean): unknown {
    switch (topic) {
      case 'summary':
        return tick.summary;
      case 'problems':
        return tick.problems;
      case 'containers':
        return snapshot || !tick.containersDiff ? tick.containersSnapshot : tick.containersDiff;
      case 'host':
        return buildHost(tick.state, tick.seq);
      case 'storage':
        return tick.storage;
      case 'network':
        return buildNetwork(tick.state, tick.seq);
      case 'routers':
        return tick.routers;
    }
  }
}
