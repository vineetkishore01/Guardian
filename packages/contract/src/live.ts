import { z } from './zod.js';
import { HostTelemetry } from './host.js';
import { ContainerItem, CustomAppBookmark, ServiceHealthReport, ContainerLogSignal, DockerSystemDf } from './containers.js';
import { DiskMount, PhysicalDisk, DiskTrend, ReclaimReport } from './storage.js';
import { NetworkInterface, WanTelemetry, ServiceProbeResult } from './network.js';
import { RouterTelemetry, RouterFleet } from './routers.js';
import { Glance } from './glance.js';
import { Problem } from './problems.js';
import { HistoryPoint } from './history.js';
import { DataSources } from './meta.js';

/*
 * Topic payloads for `GET /live?topics=…`. Each SSE event is named after its
 * topic and carries `id: <seq>`. See apps/core/src/live.ts for the delivery rules.
 */

export const LiveTopic = z
  .enum(['summary', 'problems', 'containers', 'host', 'storage', 'network', 'routers'])
  .openapi('LiveTopic');
export type LiveTopic = z.infer<typeof LiveTopic>;

export const SummaryKpi = z
  .object({
    cpuPercent: z.number(),
    iowaitPercent: z.number(),
    memoryPercent: z.number(),
    /** Absent when the host has no swap. */
    swapPercent: z.number().optional(),
    netRxBytesPerSec: z.number(),
    netTxBytesPerSec: z.number(),
    tempC: z.number().optional(),
  })
  .openapi('SummaryKpi');

/** `summary`: every tick, and `GET /summary`. Under 3 KB. */
export const LiveSummary = z
  .object({
    seq: z.number().int(),
    timestamp: z.number(),
    hostname: z.string(),
    os: z.string(),
    uptimeSeconds: z.number(),
    glance: Glance,
    /** Unmuted first, then worst first; at most 8. `problemCount` is the full count. */
    problems: z.array(Problem),
    problemCount: z.number().int(),
    kpi: SummaryKpi,
    /** This tick's sample; append it to the series from `GET /history/recent`. */
    point: HistoryPoint,
    sources: DataSources,
  })
  .openapi('LiveSummary');
export type LiveSummary = z.infer<typeof LiveSummary>;

export const LiveContainersSnapshot = z
  .object({
    kind: z.literal('snapshot'),
    seq: z.number().int(),
    containers: z.array(ContainerItem),
    customApps: z.array(CustomAppBookmark),
    serviceHealth: z.array(ServiceHealthReport),
    logSignals: z.array(ContainerLogSignal),
  })
  .openapi('LiveContainersSnapshot');

export const LiveContainersDiff = z
  .object({
    kind: z.literal('diff'),
    seq: z.number().int(),
    /** The seq this diff applies to. A client holding anything else reconnects for a snapshot. */
    baseSeq: z.number().int(),
    /** Added or changed containers, whole. */
    upserts: z.array(ContainerItem),
    /** Ids of containers that are gone. */
    removed: z.array(z.string()),
    /** Present only when changed. */
    customApps: z.array(CustomAppBookmark).optional(),
    serviceHealth: z.array(ServiceHealthReport).optional(),
    logSignals: z.array(ContainerLogSignal).optional(),
  })
  .openapi('LiveContainersDiff');

/** `containers`: a snapshot on connect, then diffs keyed by id. */
export const LiveContainers = z
  .discriminatedUnion('kind', [LiveContainersSnapshot, LiveContainersDiff])
  .openapi('LiveContainers');
export type LiveContainers = z.infer<typeof LiveContainers>;

/** `host`: host telemetry (with disk I/O rates) minus volumes, WAN and interfaces. */
export const LiveHost = HostTelemetry.omit({ disks: true, physicalDisks: true, wan: true, network: true })
  .extend({ seq: z.number().int() })
  .openapi('LiveHost');
export type LiveHost = z.infer<typeof LiveHost>;

/** `storage`: on connect, then on a meaningful change or once a minute for drift. */
export const LiveStorage = z
  .object({
    seq: z.number().int(),
    disks: z.array(DiskMount),
    physicalDisks: z.array(PhysicalDisk),
    diskTrends: z.array(DiskTrend),
    reclaim: ReclaimReport.optional(),
    dockerDf: DockerSystemDf.nullable(),
  })
  .openapi('LiveStorage');
export type LiveStorage = z.infer<typeof LiveStorage>;

/** `network`: every tick. */
export const LiveNetwork = z
  .object({
    seq: z.number().int(),
    interfaces: z.array(NetworkInterface),
    wan: WanTelemetry.optional(),
    probes: z.array(ServiceProbeResult),
  })
  .openapi('LiveNetwork');
export type LiveNetwork = z.infer<typeof LiveNetwork>;

/** `problems`: the full list (summary carries at most 8). On connect, then when it changes. */
export const LiveProblems = z
  .object({ seq: z.number().int(), problems: z.array(Problem) })
  .openapi('LiveProblems');
export type LiveProblems = z.infer<typeof LiveProblems>;

/** `routers`: on connect, then when it changes. */
export const LiveRouters = z
  .object({
    seq: z.number().int(),
    router: RouterTelemetry.optional(),
    routers: RouterFleet.optional(),
  })
  .openapi('LiveRouters');
export type LiveRouters = z.infer<typeof LiveRouters>;

/** `GET /history/recent`: the short-term ring buffer behind the sparklines. */
export const RecentHistoryResponse = z
  .object({ points: z.array(HistoryPoint) })
  .openapi('RecentHistoryResponse');
