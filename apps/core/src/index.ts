import express, { Request, Response, NextFunction } from 'express';
import cors from 'cors';
import compression from 'compression';
import path from 'node:path';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

import { collectHostTelemetry, isHostDataLive } from './collectors/host.js';
import { collectDiskUsage } from './collectors/disk.js';
import { collectPhysicalDisks, refreshPhysicalDisks } from './collectors/smart.js';
import { collectGpuTelemetry } from './collectors/gpu.js';
import { collectWanTelemetry } from './collectors/wan.js';
import { runSpeedtest, getSpeedtestHistory, getCurrentSpeedtestProgress } from './speedtest.js';
import { getAppWidgetData } from './integrations/index.js';
import {
  fetchContainers,
  fetchDockerSystemDf,
  pruneDockerImages,
  fetchContainerLogs,
  restartContainer,
  stopContainer,
  startContainer,
  updateAndRecreateContainer,
  isDockerLive,
  stopContainerStatsStreams,
  containerStreamCount,
} from './collectors/docker.js';
import { collectTopProcesses } from './collectors/processes.js';
import { routerFleetManager } from './collectors/routerFleet.js';
import { getReclaimReport, startReclaimScanner, stopReclaimScanner } from './collectors/reclaim.js';
import {
  getServiceHealth,
  startServiceHealthScanner,
  stopServiceHealthScanner,
} from './collectors/servicehealth.js';
import { getLogSignals, startLogScanner, stopLogScanner } from './collectors/logscan.js';
import { telemetryHistory, METRIC_KEYS } from './history.js';
import { diskTrends } from './disktrend.js';
import { deriveProblems } from './problems.js';
import { annotateContainers, deriveGlance } from './derive/glance.js';
import { applyAlertMutes, containerAlertState } from './derive/alerts.js';
import { processProblems } from './alerts.js';
import { logger, installCrashHandlers } from './logger.js';
import { getPowerCapability, executePowerAction, PowerError } from './power.js';
import { runServiceProbes, buildProbeTargets } from './prober.js';
import {
  loadUserConfig,
  updateContainerConfig,
  addOrUpdateCustomApp,
  deleteCustomApp,
  updateSettings,
  getDefaultIconPreset,
  sanitizeContainerOverride,
  sanitizeCustomApp,
  sanitizeSettings,
  sanitizeRouterConfig,
} from './store.js';
import { globalHistory } from './ringbuffer.js';
import { redactState, redactConfig, redactRouterConfig } from './redact.js';
import { LiveHub, parseTopics, trimState } from './live.js';
import { corsOptionsDelegate, rejectForeignWrites } from './origin.js';
import { sendError, HttpError } from './http.js';
import { buildMeta } from './meta.js';
import {
  announcePairingCode,
  clearDeviceCookie,
  currentPairingCode,
  isControlAuthEnabled,
  pairDevice,
  publicDevice,
  requestNewCode,
  requireDevice,
  requireDeviceForWrites,
  revokeDevice,
  setDeviceCookie,
  deviceForRequest,
} from './auth.js';
import { listDevices } from './secrets.js';
import {
  FullDashboardState,
  ContainerItem,
  HostTelemetry,
  MetricKey,
  HistoryRange,
  LogLevel,
  PowerAction,
} from './types.js';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const app = express();
const PORT = parseInt(process.env.PORT || '3001', 10);
const HOST = process.env.BIND_HOST || '0.0.0.0';

const MIN_INTERVAL_MS = 2000;
const MAX_INTERVAL_MS = 300000;
const SSE_HEARTBEAT_MS = 20000;

// Same-origin plus GUARDIAN_ALLOWED_ORIGINS; see origin.ts.
app.use(cors(corsOptionsDelegate));
app.use(rejectForeignWrites);
// Gzip cuts a full state frame to a fraction of its size. SSE writes call
// res.flush() so each frame still leaves immediately.
app.use(compression());
app.use(express.json({ limit: '256kb' }));

/** Every API route, mounted at /api/v1 and (as an alias) /api. */
const api = express.Router();



/*
 * Telemetry sampling is owned exclusively by the loop below.
 *
 * The collectors for CPU and network are *stateful*: each reads a kernel
 * counter and diffs it against the previous read. Previously every
 * `/api/status` request, every SSE connection and the background timer all
 * called the collectors directly. Two calls close together meant the second saw
 * a near-zero delta, so a page load right after a tick reported ~0% CPU and 0
 * B/s of traffic. Worse, each of those calls also appended a history point, so
 * the sparklines were sampled at wildly uneven intervals.
 *
 * Now a single loop samples on a fixed cadence and publishes an immutable
 * snapshot; every reader serves that snapshot.
 */
let latestState: FullDashboardState | null = null;
let sampling: Promise<FullDashboardState> | null = null;
let sampleTimer: NodeJS.Timeout | null = null;
let currentIntervalMs = 0;

async function sampleTelemetry(): Promise<FullDashboardState> {
  const hostBase = collectHostTelemetry();
  const disks = collectDiskUsage();

  const config = loadUserConfig();
  const [rawContainers, dockerDf, gpu, wan, physicalDisks] = await Promise.all([
    fetchContainers(),
    fetchDockerSystemDf(),
    collectGpuTelemetry().catch(() => []),
    collectWanTelemetry().catch(() => ({})),
    collectPhysicalDisks(disks).catch(() => []),
  ]);
  const routerFleet = routerFleetManager.getFleetTelemetry();
  const primaryRouter = routerFleetManager.getPrimaryRouterTelemetry();

  const host: HostTelemetry = {
    ...hostBase,
    disks,
    physicalDisks: physicalDisks && physicalDisks.length > 0 ? physicalDisks : undefined,
    gpu: gpu && gpu.length > 0 ? gpu : undefined,
    wan: wan && Object.keys(wan).length > 0 ? wan : undefined,
  };

  const containerPromises = rawContainers.map(async (c) => {
    const userMeta = config.containers[c.name] || {};
    const preset = getDefaultIconPreset(c.name);

    const baseContainer: ContainerItem = {
      ...c,
      displayName: userMeta.displayName || preset?.displayName || c.name,
      iconUrl: userMeta.iconUrl || preset?.icon || undefined,
      customUrl: userMeta.customUrl,
      category: userMeta.category || preset?.category || c.composeProject || 'General',
      hidden: userMeta.hidden ?? false,
      pinned: userMeta.pinned ?? false,
      order: userMeta.order,
      integration: userMeta.integration,
      integrationConfig: userMeta.integrationConfig,
      alerts: containerAlertState(c, userMeta, config.settings, Date.now()),
    };

    // Attach in-card widget if available
    const widget = await getAppWidgetData(baseContainer).catch(() => null);
    if (widget) {
      baseContainer.widget = widget;
    }
    return baseContainer;
  });

  const containers = await Promise.all(containerPromises);

  // Also enrich custom apps with widgets
  await Promise.all(
    config.customApps.map(async (app) => {
      const widget = await getAppWidgetData(app).catch(() => null);
      if (widget) {
        app.widget = widget;
      }
    })
  );

  // Probe targets are derived from the containers we just discovered, so a new
  // service is covered the moment it starts.
  const probes = await runServiceProbes(
    config.settings.lanIp,
    buildProbeTargets(containers, config.customApps)
  );

  const primaryThermal =
    host.thermals.find((t) => /pkg|package|cpu|tctl|core/i.test(t.label)) || host.thermals[0];
  const primaryNet =
    host.network.find((n) => !/^(docker|veth|br-|virbr|lo|tun|tap|wg|tailscale|zt|ham|nebula|cni|flannel|kube|dummy|ifb|sit|gre)/.test(n.name)) ||
    host.network[0];

  // Exactly one history point per sample, at a known cadence.
  globalHistory.push({
    timestamp: host.timestamp,
    cpu: host.cpu.usagePercent,
    ram: host.memory.usedPercent,
    netRx: primaryNet ? primaryNet.rxBytesPerSec : 0,
    netTx: primaryNet ? primaryNet.txBytesPerSec : 0,
    temp: primaryThermal ? primaryThermal.tempC : 0,
    battery: host.battery?.present ? host.battery.chargePercent : undefined,
  });

  // Long-term store: same observation, retained for 30 days at falling
  // resolution. Only record what was actually measured -- an absent thermal
  // sensor must leave a gap, not a run of zeroes.
  const fullestDisk = disks.reduce<number | undefined>(
    (worst, d) => (worst === undefined || d.usedPercent > worst ? d.usedPercent : worst),
    undefined
  );
  telemetryHistory.push(host.timestamp, {
    cpu: host.cpu.usagePercent,
    ram: host.memory.usedPercent,
    swap: host.memory.swapTotalBytes > 0 ? host.memory.swapPercent : undefined,
    temp: primaryThermal?.tempC,
    netRx: primaryNet?.rxBytesPerSec,
    netTx: primaryNet?.txBytesPerSec,
    disk: fullestDisk,
    battery: host.battery?.present ? host.battery.chargePercent : undefined,
  });

  // Fill trajectory per volume. Recorded every sample, but bucketed hourly
  // inside the store, so this is cheap regardless of the refresh interval.
  diskTrends.record(disks, host.timestamp);
  const trends = disks
    .map((d) => diskTrends.trendFor(d, host.timestamp))
    .filter((t): t is NonNullable<typeof t> => t !== undefined);

  const state: FullDashboardState = {
    host,
    containers,
    dockerDf,
    probes,
    problems: [],
    diskTrends: trends.length > 0 ? trends : undefined,
    // Produced by an independent slow timer; the loop only publishes whatever
    // the last scan left behind.
    reclaim: getReclaimReport() ?? undefined,
    serviceHealth: getServiceHealth().length > 0 ? getServiceHealth() : undefined,
    logSignals: getLogSignals().length > 0 ? getLogSignals() : undefined,
    router: primaryRouter,
    routers: routerFleet,
    config,
    history: globalHistory.getHistory(),
    sources: {
      host: isHostDataLive() ? 'live' : 'synthetic',
      docker: isDockerLive() ? 'live' : 'synthetic',
    },
  };

  /*
   * Derived last, because it reads the assembled snapshot. The same list drives
   * the on-screen "needs attention" strip and the outbound webhook, so the two
   * can never disagree about what counts as a problem.
   */
  state.problems = applyAlertMutes(deriveProblems(state), state.containers);

  // Core owns the judgement (per-container issues, verdict, summaries) and
  // ships it as data, so the web and native clients cannot disagree. The
  // verdict reads `problems`, so this must come after them.
  state.containers = annotateContainers(state.containers);
  state.glance = deriveGlance(state);

  // Fire-and-forget: alert delivery must never delay or fail a sample.
  void processProblems(state.problems, config.settings, host.hostname);

  latestState = state;
  return state;
}

/** Serialises sampling so concurrent callers share one pass over the counters. */
function sampleOnce(): Promise<FullDashboardState> {
  if (!sampling) {
    sampling = sampleTelemetry().finally(() => {
      sampling = null;
    });
  }
  return sampling;
}

/** The published snapshot, sampling on demand only if none exists yet. */
async function getState(): Promise<FullDashboardState> {
  return latestState ?? sampleOnce();
}

/** Writes one SSE chunk and pushes it through the compression buffer. */
function sseWrite(res: Response, chunk: string): void {
  res.write(chunk);
  res.flush();
}

/** Live subscribers; computes each tick's topic payloads once. See live.ts. */
const liveHub = new LiveHub(sseWrite);

function broadcastSSE(state: FullDashboardState): void {
  liveHub.publish(state);
}

function resolveIntervalMs(): number {
  const configured = (loadUserConfig().settings.refreshIntervalSec || 5) * 1000;
  return Math.min(MAX_INTERVAL_MS, Math.max(MIN_INTERVAL_MS, configured));
}

/** (Re)arms the sampling loop, honouring the configured refresh interval.
 *  That setting existed in the UI but nothing ever read it. */
function scheduleSampling(): void {
  const intervalMs = resolveIntervalMs();
  if (sampleTimer && intervalMs === currentIntervalMs) return;

  if (sampleTimer) clearInterval(sampleTimer);
  currentIntervalMs = intervalMs;

  sampleTimer = setInterval(() => {
    sampleOnce()
      .then((state) => {
        if (liveHub.size > 0) broadcastSSE(state);
      })
      .catch((err) => logger.error('telemetry', 'Sampling failed', err));
  }, intervalMs);

  logger.info('telemetry', `Sampling every ${intervalMs / 1000}s`);
}

/* ----------------------------- API ----------------------------- */

// Reads are open; every write needs a paired device (see auth.ts).
api.use(requireDeviceForWrites);

api.get('/meta', (_req: Request, res: Response) => {
  res.json(buildMeta(latestState));
});

/* ------------------------------ Pairing ------------------------------ */

api.get('/session', (req: Request, res: Response) => {
  const device = isControlAuthEnabled() ? deviceForRequest(req) : undefined;
  res.json({
    controlAuth: isControlAuthEnabled(),
    paired: !isControlAuthEnabled() || device !== undefined,
    ...(device ? { device: publicDevice(device, device.id) } : {}),
  });
});

api.post('/pair', (req: Request, res: Response) => {
  if (!isControlAuthEnabled()) {
    return sendError(res, 409, 'Control auth is off on this server; no pairing is needed.', 'conflict');
  }
  const result = pairDevice(req.body?.code, req.body?.name, req.ip || 'unknown');
  if (!result.ok) return sendError(res, result.status, result.message);

  // Browsers get an httpOnly cookie and never see the token; native apps keep it in the Keychain.
  if (req.body?.client === 'web') {
    setDeviceCookie(res, result.token, req.secure);
    return res.json({ device: publicDevice(result.device, result.device.id) });
  }
  return res.json({ token: result.token, device: publicDevice(result.device, result.device.id) });
});

api.post('/pair/new-code', (req: Request, res: Response) => {
  if (!requestNewCode(req.ip || 'unknown')) {
    return sendError(res, 429, 'Too many attempts. Wait a minute and try again.');
  }
  return res.json({ ok: true });
});

/** A paired device mints a code for another one (the web UI renders it as a QR code). */
api.post('/pairing-code', (_req: Request, res: Response) => {
  if (!isControlAuthEnabled()) {
    return sendError(res, 409, 'Control auth is off on this server; no pairing is needed.', 'conflict');
  }
  const { code, expiresAt } = currentPairingCode();
  return res.json({ code, expiresAt });
});

api.get('/devices', requireDevice, (req: Request, res: Response) => {
  res.json({ devices: listDevices().map((d) => publicDevice(d, req.device?.id)) });
});

api.delete('/devices/:id', (req: Request, res: Response) => {
  const raw = String(req.params.id);
  const id = raw === 'current' ? req.device?.id : raw;
  if (!id || !revokeDevice(id)) return sendError(res, 404, 'No such device');
  if (id === req.device?.id) clearDeviceCookie(res);
  return res.json({ ok: true });
});

api.get('/health', (_req: Request, res: Response) => {
  res.json({
    ok: true,
    uptimeSeconds: Math.round(process.uptime()),
    sseClients: liveHub.size,
    containerStatStreams: containerStreamCount(),
    lastSampleAt: latestState?.host.timestamp ?? null,
  });
});

function isPrivateIp(ip: string): boolean {
  const parts = ip.split('.').map(Number);
  if (parts.length !== 4 || parts.some((p) => isNaN(p) || p < 0 || p > 255)) {
    return false;
  }
  if (parts[0] === 10) return true;
  if (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) return true;
  if (parts[0] === 192 && parts[1] === 168) return true;
  if (parts[0] === 127 && parts[1] === 0 && parts[2] === 0 && parts[3] === 1) return true;
  return false;
}

api.get('/router', (_req: Request, res: Response) => {
  const primary = routerFleetManager.getPrimaryRouterTelemetry();
  res.json(primary || { status: 'offline', endpoint: '', fetchedAt: null, data: null });
});

api.get('/routers', (_req: Request, res: Response) => {
  res.json({
    fleet: routerFleetManager.getFleetTelemetry(),
    configs: routerFleetManager.getRouterConfigs().map(redactRouterConfig),
  });
});

api.post('/routers/probe', async (req: Request, res: Response) => {
  try {
    const { host, port, ssl, username, password, role } = req.body || {};
    if (!host || typeof host !== 'string') {
      sendError(res, 400, 'Host IP is required');
      return;
    }
    const cleanHost = host.trim();
    if (!isPrivateIp(cleanHost)) {
      sendError(res, 400, 'Only local LAN IPv4 addresses are permitted for router probes');
      return;
    }
    const probeResult = await routerFleetManager.testConnection({
      host: cleanHost,
      port: Number(port) || 80,
      ssl: Boolean(ssl),
      username: username ? String(username).trim() : 'root',
      password: password ? String(password) : undefined,
      role: role === 'ap' ? 'ap' : 'gateway',
    });
    res.json(probeResult);
  } catch (err) {
    sendError(res, 500, (err as Error).message);
  }
});

api.post('/routers', (req: Request, res: Response) => {
  try {
    const sanitized = sanitizeRouterConfig(req.body);
    if (!sanitized) {
      sendError(res, 400, 'Invalid router configuration payload');
      return;
    }
    if (!isPrivateIp(sanitized.host)) {
      sendError(res, 400, 'Only local LAN IPv4 addresses are permitted');
      return;
    }
    // Same write semantics as every other secret: absent or "" keeps, null clears.
    const password =
      req.body.password === null
        ? null
        : typeof req.body.password === 'string' && req.body.password ? req.body.password : undefined;
    routerFleetManager.addOrUpdateRouter(sanitized, password);
    res.json({
      fleet: routerFleetManager.getFleetTelemetry(),
      configs: routerFleetManager.getRouterConfigs().map(redactRouterConfig),
    });
  } catch (err) {
    sendError(res, 500, (err as Error).message);
  }
});

api.delete('/routers/:id', (req: Request, res: Response) => {
  try {
    const rawId = req.params.id;
    const id = Array.isArray(rawId) ? rawId[0] : rawId;
    if (!id || typeof id !== 'string') {
      sendError(res, 400, 'Router ID is required');
      return;
    }
    routerFleetManager.deleteRouter(id);
    res.json({
      fleet: routerFleetManager.getFleetTelemetry(),
      configs: routerFleetManager.getRouterConfigs().map(redactRouterConfig),
    });
  } catch (err) {
    sendError(res, 500, (err as Error).message);
  }
});

api.get('/status', async (_req: Request, res: Response, next: NextFunction) => {
  try {
    res.json(trimState(redactState(await getState())));
  } catch (err) {
    next(err);
  }
});

api.get('/live', async (req: Request, res: Response) => {
  const topics = parseTopics(req.query.topics);

  res.setHeader('Content-Type', 'text/event-stream');
  // No `no-transform`: the compression middleware honours it and would leave
  // the stream uncompressed.
  res.setHeader('Cache-Control', 'no-cache');
  res.setHeader('Connection', 'keep-alive');
  // Stops nginx from buffering the stream into oblivion behind a reverse proxy.
  res.setHeader('X-Accel-Buffering', 'no');
  res.flushHeaders?.();

  // Tell EventSource how long to wait before reconnecting.
  sseWrite(res, 'retry: 3000\n\n');

  try {
    // Every connect gets a full snapshot of each topic, so a reconnect after a
    // missed containers diff (Last-Event-ID or not) always resynchronises.
    liveHub.attach(res, topics, await getState());
  } catch {
    // Client vanished before the first frame; cleanup below handles it.
  }

  // Comment frames keep idle proxies and load balancers from dropping the
  // connection between samples.
  const heartbeat = setInterval(() => {
    try {
      sseWrite(res, ': ping\n\n');
    } catch {
      clearInterval(heartbeat);
      liveHub.detach(res);
    }
  }, SSE_HEARTBEAT_MS);

  const cleanup = () => {
    clearInterval(heartbeat);
    liveHub.detach(res);
  };
  req.on('close', cleanup);
  res.on('error', cleanup);
});

/** The `summary` topic as a plain GET, for widgets and Shortcuts. Honours If-None-Match. */
api.get('/summary', async (req: Request, res: Response, next: NextFunction) => {
  try {
    const summary = liveHub.summaryFor(await getState());
    // seq is per-process, so the ETag hashes the content instead.
    const { seq: _seq, ...content } = summary;
    const etag = `"${crypto.createHash('sha1').update(JSON.stringify(content)).digest('base64url')}"`;
    res.setHeader('ETag', etag);
    res.setHeader('Cache-Control', 'no-cache');
    if (req.headers['if-none-match'] === etag) {
      res.status(304).end();
      return;
    }
    res.json(summary);
  } catch (err) {
    next(err);
  }
});

/** The short-term ring buffer behind the sparklines; clients append `summary.point` after this. */
api.get('/history/recent', async (_req: Request, res: Response) => {
  res.json({ points: globalHistory.getHistory() });
});

/** One container with its full healthcheck log, which list payloads trim. */
api.get('/containers/:id', async (req: Request, res: Response, next: NextFunction) => {
  try {
    const id = String(req.params.id);
    const state = await getState();
    const container = state.containers.find((c) => c.id === id || c.name === id);
    if (!container) return sendError(res, 404, `No container ${id}`);
    return res.json(redactState({ ...state, containers: [container] }).containers[0]);
  } catch (err) {
    return next(err);
  }
});

api.get('/config', (_req: Request, res: Response) => {
  res.json(redactConfig(loadUserConfig()));
});

api.post('/config/settings', (req: Request, res: Response) => {
  const patch = sanitizeSettings(req.body);
  if (!patch) return sendError(res, 400, 'Invalid settings payload');

  const updated = updateSettings(patch);
  // A changed interval must take effect without a restart.
  scheduleSampling();
  return res.json(redactConfig(updated));
});

api.post('/containers/:name/custom', (req: Request, res: Response) => {
  const name = String(req.params.name);
  const patch = sanitizeContainerOverride(req.body);
  if (!patch) return sendError(res, 400, 'Invalid container override payload');

  return res.json(redactConfig(updateContainerConfig(name, patch)));
});

api.post('/custom-apps', (req: Request, res: Response) => {
  const bookmark = sanitizeCustomApp(req.body);
  if (!bookmark) {
    return sendError(res, 400, 'A bookmark requires a name and a url');
  }
  return res.json(redactConfig(addOrUpdateCustomApp(bookmark)));
});

api.delete('/custom-apps/:id', (req: Request, res: Response) => {
  return res.json(redactConfig(deleteCustomApp(String(req.params.id))));
});

api.post('/docker/prune', async (req: Request, res: Response, next: NextFunction) => {
  // `all` also removes tagged images no container uses; the client must ask.
  const scope = req.body?.scope === 'all' ? 'all' : 'dangling';
  try {
    const result = await pruneDockerImages(scope);
    logger.info('docker', `Pruned images (${scope})`, {
      reclaimedBytes: result.spaceReclaimedBytes,
    });
    // Reclaimed space changes the disk picture; refresh the snapshot.
    await sampleOnce();
    res.json({ success: true, ...result });
  } catch (err) {
    next(err);
  }
});

api.post('/probes/refresh', async (_req: Request, res: Response, next: NextFunction) => {
  try {
    const config = loadUserConfig();
    const probes = await runServiceProbes(
      config.settings.lanIp,
      buildProbeTargets(latestState?.containers ?? [], config.customApps),
      true
    );
    if (latestState) latestState = { ...latestState, probes };
    res.json(probes);
  } catch (err) {
    next(err);
  }
});

/* --------------------------- Metric history --------------------------- */

const VALID_RANGES: HistoryRange[] = ['1h', '6h', '24h', '7d', '30d'];

api.get('/history/:metric', (req: Request, res: Response) => {
  const metric = String(req.params.metric) as MetricKey;
  if (!METRIC_KEYS.includes(metric)) {
    return sendError(res, 400, `Unknown metric. Expected one of: ${METRIC_KEYS.join(', ')}`);
  }

  const requested = String(req.query.range || '24h') as HistoryRange;
  const range = VALID_RANGES.includes(requested) ? requested : '24h';

  return res.json({
    ...telemetryHistory.getSeries(metric, range),
    coverage: telemetryHistory.getCoverage(),
  });
});

/** Several metrics in one round trip, for a comparison view. */
api.get('/history', (req: Request, res: Response) => {
  const requestedRange = String(req.query.range || '24h') as HistoryRange;
  const range = VALID_RANGES.includes(requestedRange) ? requestedRange : '24h';

  const requestedMetrics = String(req.query.metrics || '')
    .split(',')
    .map((m) => m.trim())
    .filter((m): m is MetricKey => METRIC_KEYS.includes(m as MetricKey));

  const metrics = requestedMetrics.length > 0 ? requestedMetrics : METRIC_KEYS;

  res.json({
    range,
    coverage: telemetryHistory.getCoverage(),
    series: metrics.map((m) => telemetryHistory.getSeries(m, range)),
  });
});

/* ------------------------------ App logs ------------------------------ */

const VALID_LEVELS: LogLevel[] = ['debug', 'info', 'warn', 'error'];

api.get('/logs', (req: Request, res: Response) => {
  const level = VALID_LEVELS.includes(String(req.query.level) as LogLevel)
    ? (String(req.query.level) as LogLevel)
    : undefined;

  const limit = Number(req.query.limit);

  res.json({
    ...logger.query({
      level,
      scope: req.query.scope ? String(req.query.scope) : undefined,
      limit: Number.isFinite(limit) ? limit : undefined,
      since: Number(req.query.since) || undefined,
    }),
    scopes: logger.scopes(),
  });
});

api.delete('/logs', (_req: Request, res: Response) => {
  logger.clear();
  res.json({ ok: true });
});

/* --------------------------- Container logs --------------------------- */

api.get('/containers/:id/logs', async (req: Request, res: Response, next: NextFunction) => {
  try {
    const tail = Number(req.query.tail);
    const lines = await fetchContainerLogs(
      String(req.params.id),
      Number.isFinite(tail) ? tail : 200
    );
    res.json({ lines, tail: lines.length });
  } catch (err) {
    logger.warn('docker', 'Container log fetch failed', {
      container: String(req.params.id),
      message: (err as Error).message,
    });
    next(err);
  }
});

/* --------------------------- Container control ------------------------- */

api.post('/containers/:id/restart', async (req: Request, res: Response) => {
  const id = String(req.params.id);
  try {
    await restartContainer(id);
    logger.info('docker', `Restarted container ${id}`, { requestedBy: req.ip });
    // Trigger immediate resample so status updates across SSE stream
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({ ok: true, message: `Container ${id} restarted successfully` });
  } catch (err) {
    logger.error('docker', `Failed to restart container ${id}`, { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

api.post('/containers/:id/stop', async (req: Request, res: Response) => {
  const id = String(req.params.id);
  try {
    await stopContainer(id);
    logger.info('docker', `Stopped container ${id}`, { requestedBy: req.ip });
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({ ok: true, message: `Container ${id} stopped` });
  } catch (err) {
    logger.error('docker', `Failed to stop container ${id}`, { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

api.post('/containers/:id/start', async (req: Request, res: Response) => {
  const id = String(req.params.id);
  try {
    await startContainer(id);
    logger.info('docker', `Started container ${id}`, { requestedBy: req.ip });
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({ ok: true, message: `Container ${id} started` });
  } catch (err) {
    logger.error('docker', `Failed to start container ${id}`, { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

api.post('/containers/:id/update', async (req: Request, res: Response) => {
  const id = String(req.params.id);
  try {
    logger.info('docker', `Pulling image and updating container ${id}`, { requestedBy: req.ip });
    const result = await updateAndRecreateContainer(id);
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({
      ok: true,
      message: `Container ${id} updated to latest ${result.image} and restarted`,
      newId: result.newId,
    });
  } catch (err) {
    logger.error('docker', `Failed to update container ${id}`, { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

/* --------------------------- Process telemetry ------------------------- */

api.get('/processes', async (req: Request, res: Response) => {
  const sortBy = req.query.sort === 'mem' ? 'mem' : req.query.sort === 'net' ? 'net' : 'cpu';
  const limit = Math.min(100, Math.max(1, Number(req.query.limit) || 30));
  const search = req.query.search ? String(req.query.search) : undefined;

  try {
    const processes = await collectTopProcesses(sortBy, limit, search);
    res.json({ processes, count: processes.length, sortBy });
  } catch (err) {
    logger.error('telemetry', 'Failed to collect processes', { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

/* --------------------------- S.M.A.R.T. & Physical Disks ------------------------- */

api.get('/disks/smart', async (_req: Request, res: Response) => {
  try {
    const disks = collectDiskUsage();
    const physicalDisks = await collectPhysicalDisks(disks);
    res.json({ physicalDisks, count: physicalDisks.length });
  } catch (err) {
    logger.error('telemetry', 'Failed to read SMART disk telemetry', { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

api.post('/disks/smart/refresh', async (_req: Request, res: Response) => {
  try {
    const disks = collectDiskUsage();
    const physicalDisks = await refreshPhysicalDisks(disks);
    res.json({ success: true, count: physicalDisks.length, physicalDisks });
  } catch (err) {
    logger.error('telemetry', 'Failed to force-refresh SMART disk telemetry', { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

/* --------------------------- Speedtest & Network ------------------------- */

api.post('/speedtest/run', async (_req: Request, res: Response) => {
  try {
    const result = await runSpeedtest();
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({ ok: true, result });
  } catch (err) {
    logger.error('speedtest', 'Failed to run speedtest', { message: (err as Error).message });
    sendError(res, 500, (err as Error).message);
  }
});

api.get('/speedtest/history', (_req: Request, res: Response) => {
  res.json({
    history: getSpeedtestHistory(),
    progress: getCurrentSpeedtestProgress(),
  });
});

/*
 * Live progress of a running test.
 *
 * The speedtest already tracked real per-phase progress -- measured Mbps from
 * actual bytes and elapsed time -- and stored it, but nothing ever served it.
 * The bar consequently sat frozen at a hardcoded 10% for the entire test and
 * then vanished, which read as a hang rather than a measurement.
 *
 * Deliberately its own route rather than reusing /history: this is polled every
 * few hundred milliseconds while a test runs, and the history payload grows
 * with every result recorded. Returns null when nothing is running.
 */
api.get('/speedtest/progress', (_req: Request, res: Response) => {
  res.json({ progress: getCurrentSpeedtestProgress() });
});

api.post('/network/wan/refresh', async (_req: Request, res: Response) => {
  try {
    const wan = await collectWanTelemetry(true);
    sampleOnce().then(broadcastSSE).catch(() => {});
    res.json({ ok: true, wan });
  } catch (err) {
    sendError(res, 500, (err as Error).message);
  }
});

/* ---------------------------- Power control ---------------------------- */

api.get('/power', (_req: Request, res: Response) => {
  res.json(getPowerCapability());
});

api.post('/power/:action', async (req: Request, res: Response, next: NextFunction) => {
  const action = String(req.params.action) as PowerAction;
  if (action !== 'shutdown' && action !== 'reboot') {
    return sendError(res, 400, 'Action must be "shutdown" or "reboot"');
  }

  try {
    const result = await executePowerAction(
      action,
      String(req.body?.confirmation ?? ''),
      req.ip || 'unknown'
    );
    return res.json({ ok: true, action, ...result });
  } catch (err) {
    if (err instanceof PowerError) {
      return sendError(res, err.status, err.message);
    }
    return next(err);
  }
});

/*
 * Unknown /api routes must terminate here. The catch-all below used to check
 * `startsWith('/api')` and then simply not respond, leaving the request hanging
 * until the client timed out.
 */
api.use((_req: Request, res: Response) => {
  sendError(res, 404, 'Not found');
});

// v1 is canonical; the unversioned prefix stays as an alias for one minor version.
app.use('/api/v1', api);
app.use('/api', api);

/* --------------------------- Static site --------------------------- */

/*
 * The web UI is bundled by default. GUARDIAN_WEB=false gives a headless Core
 * that serves only the API (for native clients, widgets and scripts).
 */
const webEnabled = !/^(false|off|0|no)$/i.test(process.env.GUARDIAN_WEB ?? '');
const clientDistPath = path.resolve(__dirname, '../../web/dist');
if (!webEnabled) {
  logger.info('server', 'GUARDIAN_WEB=false: serving the API only.');
} else if (fs.existsSync(clientDistPath)) {
  // Hashed asset filenames are safe to cache hard and forever.
  app.use(
    express.static(clientDistPath, {
      index: false,
      setHeaders: (res, filePath) => {
        // Vite emits `name-HASH.ext`; other bundlers use `name.HASH.ext`.
        if (/[.-][0-9a-zA-Z_-]{8,}\.(js|css|woff2?|png|svg|jpe?g)$/.test(filePath)) {
          res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
        } else {
          res.setHeader('Cache-Control', 'no-cache');
        }
      },
    })
  );

  // index.html must never be cached: it is what points at the hashed bundles,
  // so a stale copy pins the browser to a previous release even after an
  // upgrade. This bit us during development -- the page kept rendering an old
  // build after a rebuild.
  app.get('*', (_req: Request, res: Response) => {
    res.setHeader('Cache-Control', 'no-store, must-revalidate');
    res.sendFile(path.join(clientDistPath, 'index.html'));
  });
} else {
  logger.warn('server', `No client build at ${clientDistPath}; serving API only.`);
}

app.use((err: Error, req: Request, res: Response, _next: NextFunction) => {
  if (err instanceof HttpError) {
    sendError(res, err.status, err.message, err.code, err.detail);
    return;
  }
  // express.json() reports a malformed body as a 400 with `type`.
  const status = (err as { status?: number }).status;
  if (status && status >= 400 && status < 500) {
    sendError(res, status, err.message);
    return;
  }
  logger.error('http', `${req.method} ${req.path} failed`, err);
  sendError(res, 500, err.message);
});

/* ----------------------------- Boot ----------------------------- */

// Persist logs alongside the rest of the runtime state.
const runtimeDir = fs.existsSync(process.env.DATA_DIR || '/data')
  ? process.env.DATA_DIR || '/data'
  : path.join(process.cwd(), 'data');
logger.attachFile(path.join(runtimeDir, 'logs.json'));
installCrashHandlers();

const server = app.listen(PORT, HOST, () => {
  logger.info('server', `Listening on http://${HOST}:${PORT}`);

  const power = getPowerCapability();
  logger.info(
    'power',
    power.enabled
      ? `Power controls enabled via ${power.mechanism}`
      : 'Power controls disabled',
    power.reason ? { reason: power.reason } : undefined
  );

  const coverage = telemetryHistory.getCoverage();
  logger.info('history', 'History store ready', {
    points: coverage.totalPoints,
    oldest: coverage.oldest ? new Date(coverage.oldest).toISOString() : null,
  });

  scheduleSampling();
  sampleOnce().catch((err) => logger.error('telemetry', 'Initial sample failed', err));

  if (isControlAuthEnabled()) {
    announcePairingCode(listDevices().length === 0 ? 'no devices paired yet' : 'server started');
  } else {
    logger.warn('auth', 'GUARDIAN_CONTROL_AUTH=off: controls are unprotected');
  }

  // Slow collectors get their own timers so a directory walk or a stalled
  // service can never delay the telemetry snapshot.
  startReclaimScanner(() => latestState?.containers ?? []);
  startServiceHealthScanner(() => latestState?.containers ?? []);
  startLogScanner(() => latestState?.containers ?? []);
  routerFleetManager.start();
});

let shuttingDown = false;

function shutdown(signal: string) {
  if (shuttingDown) return;
  shuttingDown = true;

  logger.info('server', `${signal} received, shutting down`);
  if (sampleTimer) clearInterval(sampleTimer);

  // Close open history buckets and flush both stores before exiting, so a
  // restart does not lose the current interval.
  telemetryHistory.flushAndSave();
  diskTrends.flushAndSave();
  stopContainerStatsStreams();
  stopReclaimScanner();
  stopServiceHealthScanner();
  stopLogScanner();
  routerFleetManager.stop();
  logger.save();

  liveHub.closeAll();
  server.close(() => process.exit(0));
  // Do not hang forever on a stuck connection.
  setTimeout(() => process.exit(0), 5000).unref();
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
