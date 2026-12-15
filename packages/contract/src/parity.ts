/**
 * Compile-time parity between the contract and the server's hand-written
 * types. Each pair must be assignable in both directions; `tsc --noEmit` on
 * this package fails if a field is added, dropped, retyped or changes
 * optionality on one side only. Types only: nothing here runs.
 *
 * Fields the contract adds ahead of the server (glance, issues,
 * integrationSecretsSet, the *Configured flags) are optional, so they do not
 * break the check. The public DashboardSettings deliberately omits the alert
 * credentials, which are optional server-side; that also passes.
 *
 * Delete once Core imports its types from this package (Phase 4).
 */
import type { z } from 'zod';
import type * as S from '../../../apps/core/src/types.js';
import type * as C from './index.js';

type Assignable<From, To> = [From] extends [To] ? true : false;
/** `true` only when the inferred schema type and the server type are mutually assignable. */
type Mutual<Schema extends z.ZodType, Server> =
  Assignable<z.infer<Schema>, Server> extends true
    ? Assignable<Server, z.infer<Schema>> extends true
      ? true
      : 'server type is not assignable to the contract'
    : 'contract type is not assignable to the server type';
type Parity<T extends true> = T;

export type ContractParity = [
  Parity<Mutual<typeof C.FullDashboardState, S.FullDashboardState>>,
  Parity<Mutual<typeof C.HostTelemetry, S.HostTelemetry>>,
  Parity<Mutual<typeof C.CpuInfo, S.CpuInfo>>,
  Parity<Mutual<typeof C.MemoryInfo, S.MemoryInfo>>,
  Parity<Mutual<typeof C.PressureInfo, S.PressureInfo>>,
  Parity<Mutual<typeof C.UptimeInfo, S.UptimeInfo>>,
  Parity<Mutual<typeof C.DiskMount, S.DiskMount>>,
  Parity<Mutual<typeof C.PhysicalDisk, S.PhysicalDisk>>,
  Parity<Mutual<typeof C.SmartAttribute, S.SmartAttribute>>,
  Parity<Mutual<typeof C.DiskIo, S.DiskIo>>,
  Parity<Mutual<typeof C.DiskTrend, S.DiskTrend>>,
  Parity<Mutual<typeof C.ReclaimReport, S.ReclaimReport>>,
  Parity<Mutual<typeof C.GpuTelemetry, S.GpuTelemetry>>,
  Parity<Mutual<typeof C.BatteryTelemetry, S.BatteryTelemetry>>,
  Parity<Mutual<typeof C.CpuThrottle, S.CpuThrottle>>,
  Parity<Mutual<typeof C.WanTelemetry, S.WanTelemetry>>,
  Parity<Mutual<typeof C.NetworkInterface, S.NetworkInterface>>,
  Parity<Mutual<typeof C.ContainerItem, S.ContainerItem>>,
  Parity<Mutual<typeof C.CustomAppBookmark, S.CustomAppBookmark>>,
  Parity<Mutual<typeof C.AppWidgetData, S.AppWidgetData>>,
  Parity<Mutual<typeof C.DockerSystemDf, S.DockerSystemDf>>,
  Parity<Mutual<typeof C.ContainerLogSignal, S.ContainerLogSignal>>,
  Parity<Mutual<typeof C.ServiceHealthReport, S.ServiceHealthReport>>,
  Parity<Mutual<typeof C.ServiceProbeResult, S.ServiceProbeResult>>,
  Parity<Mutual<typeof C.Problem, S.Problem>>,
  Parity<Mutual<typeof C.Severity, S.Severity>>,
  Parity<Mutual<typeof C.DashboardSettings, S.DashboardSettings>>,
  Parity<Mutual<typeof C.UserConfigStore, S.UserConfigStore>>,
  Parity<Mutual<typeof C.DataSources, S.DataSources>>,
  Parity<Mutual<typeof C.HistoryPoint, S.HistoryPoint>>,
  Parity<Mutual<typeof C.HistorySeries, S.HistorySeries>>,
  Parity<Mutual<typeof C.MetricKey, S.MetricKey>>,
  Parity<Mutual<typeof C.HistoryRange, S.HistoryRange>>,
  Parity<Mutual<typeof C.LogEntry, S.LogEntry>>,
  Parity<Mutual<typeof C.LogLevel, S.LogLevel>>,
  Parity<Mutual<typeof C.PowerCapability, S.PowerCapability>>,
  Parity<Mutual<typeof C.PowerAction, S.PowerAction>>,
  Parity<Mutual<typeof C.ProcessItem, S.ProcessItem>>,
  Parity<Mutual<typeof C.SpeedtestResult, S.SpeedtestResult>>,
  Parity<Mutual<typeof C.SpeedtestProgress, S.SpeedtestProgress>>,
  Parity<Mutual<typeof C.RouterConfig, S.RouterConfig>>,
  Parity<Mutual<typeof C.RouterTelemetry, S.RouterTelemetry>>,
  Parity<Mutual<typeof C.RouterTelemetryPayload, S.RouterTelemetryPayload>>,
  Parity<Mutual<typeof C.RouterFleet, S.RouterFleet>>,
  Parity<Mutual<typeof C.RouterSystem, S.RouterSystem>>,
  Parity<Mutual<typeof C.RouterWifi, S.RouterWifi>>,
  Parity<Mutual<typeof C.HealthCheckSummary, S.HealthCheckSummary>>,
  Parity<Mutual<typeof C.LiveTopic, S.LiveTopic>>,
  Parity<Mutual<typeof C.SummaryKpi, S.SummaryKpi>>,
  Parity<Mutual<typeof C.LiveSummary, S.LiveSummary>>,
  Parity<Mutual<typeof C.LiveContainers, S.LiveContainers>>,
  Parity<Mutual<typeof C.LiveHost, S.LiveHost>>,
  Parity<Mutual<typeof C.LiveStorage, S.LiveStorage>>,
  Parity<Mutual<typeof C.LiveNetwork, S.LiveNetwork>>,
  Parity<Mutual<typeof C.LiveRouters, S.LiveRouters>>,
  Parity<Mutual<typeof C.LiveProblems, S.LiveProblems>>,
];
