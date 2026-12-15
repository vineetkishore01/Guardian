import { z } from './zod.js';
import { HostTelemetry } from './host.js';
import {
  ContainerItem,
  DockerSystemDf,
  ContainerLogSignal,
  ServiceHealthReport,
} from './containers.js';
import { ServiceProbeResult } from './network.js';
import { Problem } from './problems.js';
import { ReclaimReport, DiskTrend } from './storage.js';
import { UserConfigStore } from './settings.js';
import { HistoryPoint } from './history.js';
import { DataSources } from './meta.js';
import { RouterTelemetry, RouterFleet } from './routers.js';
import { Glance } from './glance.js';

/** The full snapshot served by `GET /status` and pushed by `GET /live`. */
export const FullDashboardState = z
  .object({
    host: HostTelemetry,
    containers: z.array(ContainerItem),
    dockerDf: DockerSystemDf.nullable(),
    probes: z.array(ServiceProbeResult),
    /** Everything currently wrong, worst first. */
    problems: z.array(Problem).optional(),
    /** Absent until the first slow scan. */
    reclaim: ReclaimReport.optional(),
    serviceHealth: z.array(ServiceHealthReport).optional(),
    logSignals: z.array(ContainerLogSignal).optional(),
    diskTrends: z.array(DiskTrend).optional(),
    /** The gateway router. Absent when the daemon has never answered. */
    router: RouterTelemetry.optional(),
    /** All configured routers. Absent when none are configured or reachable. */
    routers: RouterFleet.optional(),
    /** Derived summary; every client renders this rather than recomputing it. */
    glance: Glance.optional(),
    config: UserConfigStore,
    history: z.array(HistoryPoint),
    sources: DataSources,
  })
  .openapi('FullDashboardState');
export type FullDashboardState = z.infer<typeof FullDashboardState>;
