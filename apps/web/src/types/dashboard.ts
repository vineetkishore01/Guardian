/**
 * Guardian's wire types, generated from @guardian/contract.
 *
 * Nothing here is written by hand: `npm run generate:api` regenerates
 * `src/api/schema.d.ts` from packages/contract/openapi.json, and this module
 * only gives the schemas their familiar names. Change a type in the contract,
 * never here.
 */
import type { components } from '../api/schema';

type S = components['schemas'];

export type CpuInfo = S['CpuInfo'];
export type MemoryInfo = S['MemoryInfo'];
export type PressureMetric = S['PressureMetric'];
export type PressureInfo = S['PressureInfo'];
export type DiskMount = S['DiskMount'];
export type DiskHealthStatus = S['DiskHealthStatus'];
export type DiskProtocol = S['DiskProtocol'];
export type DiskMediaType = S['DiskMediaType'];
export type SmartAttribute = S['SmartAttribute'];
export type PhysicalDiskPartition = S['PhysicalDiskPartition'];
export type PhysicalDisk = S['PhysicalDisk'];
export type UptimeInfo = S['UptimeInfo'];
export type DiskTrend = S['DiskTrend'];
export type ContainerLogSignal = S['ContainerLogSignal'];
export type ServiceHealthIssue = S['ServiceHealthIssue'];
export type ServiceHealthReport = S['ServiceHealthReport'];
export type ReclaimEntry = S['ReclaimEntry'];
export type ReclaimReport = S['ReclaimReport'];
export type Problem = S['Problem'];
export type ThermalSensor = S['ThermalSensor'];
export type FanSensor = S['FanSensor'];
export type GpuTelemetry = S['GpuTelemetry'];
export type WanTelemetry = S['WanTelemetry'];
export type SpeedtestResult = S['SpeedtestResult'];
export type SpeedtestProgress = S['SpeedtestProgress'];
export type AppWidgetType = S['AppWidgetType'];
export type AppWidgetData = S['AppWidgetData'];
export type NetworkInterface = S['NetworkInterface'];
export type CpuThrottle = S['CpuThrottle'];
export type BatteryTelemetry = S['BatteryTelemetry'];
export type DiskIo = S['DiskIo'];
export type HostTelemetry = S['HostTelemetry'];
export type ContainerPort = S['ContainerPort'];
export type HealthProbe = S['HealthProbe'];
export type ContainerItem = S['ContainerItem'];
export type CustomAppBookmark = S['CustomAppBookmark'];
export type DockerSystemDf = S['DockerSystemDf'];
export type ServiceProbeResult = S['ServiceProbeResult'];
export type HistoryPoint = S['HistoryPoint'];
export type DashboardSettings = S['DashboardSettings'];
export type RouterRole = S['RouterRole'];
export type RouterConfig = S['RouterConfig'];
export type UserConfigStore = S['UserConfigStore'];
export type DataSources = S['DataSources'];
export type RouterMemory = S['RouterMemory'];
export type RouterStorage = S['RouterStorage'];
export type RouterSystem = S['RouterSystem'];
export type RouterWanRole = S['RouterWanRole'];
export type RouterWanInterface = S['RouterWanInterface'];
export type RouterMultiWan = S['RouterMultiWan'];
export type RouterIspBandwidth = S['RouterIspBandwidth'];
export type RouterWifiRadio = S['RouterWifiRadio'];
export type RouterConnectedClient = S['RouterConnectedClient'];
export type RouterWifi = S['RouterWifi'];
export type RouterAdGuard = S['RouterAdGuard'];
export type RouterApInfo = S['RouterApInfo'];
export type RouterTelemetryPayload = S['RouterTelemetryPayload'];
export type RouterTelemetry = S['RouterTelemetry'];
export type RouterFleetSummary = S['RouterFleetSummary'];
export type RouterFleet = S['RouterFleet'];
export type FullDashboardState = S['FullDashboardState'];
export type MetricKey = S['MetricKey'];
export type HistoryRange = S['HistoryRange'];
export type HistoryPointValue = S['HistoryPointValue'];
export type HistorySeries = S['HistorySeries'];
export type LogLevel = S['LogLevel'];
export type LogEntry = S['LogEntry'];
export type PowerAction = S['PowerAction'];
export type PowerCapability = S['PowerCapability'];
export type ProcessItem = S['ProcessItem'];

/* Glance-tier types, derived in Core and served as data. */
export type Glance = S['Glance'];
export type Verdict = S['Verdict'];
export type PulseLevel = S['PulseLevel'];
export type FleetSummary = S['FleetSummary'];
export type StorageSummary = S['StorageSummary'];
export type MemoryBreakdown = S['MemoryBreakdown'];
export type ContainerIssue = S['ContainerIssue'];
export type ContainerAlertState = S['ContainerAlertState'];
export type Severity = S['Severity'];
export type ProblemSeverity = Severity;

/* Pairing and live topics. */
export type Meta = S['Meta'];
export type Session = S['Session'];
export type Device = S['Device'];
export type LiveSummary = S['LiveSummary'];
export type LiveProblems = S['LiveProblems'];
export type LiveContainersSnapshot = S['LiveContainersSnapshot'];
export type LiveContainersDiff = S['LiveContainersDiff'];
export type LiveHost = S['LiveHost'];
export type LiveStorage = S['LiveStorage'];
export type LiveNetwork = S['LiveNetwork'];
export type LiveRouters = S['LiveRouters'];

/* Request bodies. For secrets: absent or "" keeps the stored value, null clears it. */
export type SecretWrite = string | null;
export type SettingsPatch = S['SettingsUpdateRequest'];
export type IntegrationConfigInput = S['IntegrationConfigUpdate'];
export type ContainerOverridePatch = S['ContainerOverrideUpdate'];
export type CustomAppInput = S['CustomAppUpsertRequest'];

/** A multi-metric sample, assembled client-side for the comparison chart. */
export interface MetricSample {
  t: number;
  v: Partial<Record<MetricKey, number>>;
}
