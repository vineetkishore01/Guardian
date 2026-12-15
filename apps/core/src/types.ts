export interface CpuInfo {
  usagePercent: number;
  cores: number[];
  model: string;
  loadAvg: [number, number, number]; // 1m, 5m, 15m
  /** Time blocked on disk. On an I/O-bound host this is the number that matters. */
  iowaitPercent: number;
  /** Time stolen by the hypervisor. Non-zero only on virtualised hosts. */
  stealPercent: number;
}

export interface MemoryInfo {
  totalBytes: number;
  usedBytes: number;
  freeBytes: number;
  availableBytes: number;
  buffersBytes: number;
  cachedBytes: number;
  usedPercent: number;
  swapTotalBytes: number;
  swapUsedBytes: number;
  swapPercent: number;
  /*
   * Swap *traffic*, from /proc/vmstat. Occupancy alone cannot distinguish a
   * host that paged something out hours ago and moved on from one that is
   * thrashing right now -- both sit at a constant percentage. Sustained
   * non-zero in both directions is the signature of thrashing.
   */
  swapInBytesPerSec?: number;
  swapOutBytesPerSec?: number;
  /*
   * Where the RAM actually went, from /proc/meminfo. "Used" alone cannot tell a
   * host full of reclaimable page cache from one full of application memory:
   * the first is healthy, the second is about to swap.
   */
  /** Active(anon): recently-touched anonymous (application) pages. */
  activeAnonBytes?: number;
  /** Inactive(anon): anonymous pages not touched recently; still application memory. */
  inactiveAnonBytes?: number;
  /** Cached + Buffers: reclaimable file cache the kernel gives back on demand. */
  pageCacheBytes?: number;
}

/**
 * Linux pressure-stall information, from /proc/pressure/{cpu,io,memory}.
 *
 * `some` is the share of time at least one task was stalled on the resource;
 * `full` is the share where every task was. On a small box `io.some` climbing
 * while CPU sits near zero is the clearest statement that the disks, not the
 * processor, are the constraint -- iowait says the same thing far less
 * legibly. Absent on kernels built without CONFIG_PSI.
 */
export interface PressureMetric {
  some10: number;
  some60: number;
  full10: number;
  full60: number;
}

export interface PressureInfo {
  cpu?: PressureMetric;
  io?: PressureMetric;
  memory?: PressureMetric;
}

export interface DiskMount {
  mountPoint: string;
  label: string;
  device: string;
  fsType: string;
  totalBytes: number;
  usedBytes: number;
  freeBytes: number;
  usedPercent: number;
  isCritical: boolean; // > 90%
  isWarning: boolean;  // > 80%
  tempC?: number;
}

/* ------------------------------------------------------------------ *
 * S.M.A.R.T. & Physical Disk Telemetry
 * ------------------------------------------------------------------ */

export type DiskHealthStatus = 'passed' | 'warning' | 'critical' | 'unknown';
export type DiskProtocol = 'nvme' | 'sata' | 'sas' | 'scsi' | 'usb' | 'virtual' | 'unknown';
export type DiskMediaType = 'hdd' | 'ssd' | 'nvme';

export interface SmartAttribute {
  id: number;
  name: string;
  value: number;
  worst: number;
  threshold: number;
  rawValue: number;
  rawFormatted: string;
  status: 'ok' | 'warn' | 'crit';
  description?: string;
}

export interface PhysicalDiskPartition {
  device: string;
  name: string;
  mountPoint?: string;
  label?: string;
  fsType?: string;
  sizeBytes?: number;
  usedBytes?: number;
  freeBytes?: number;
  usedPercent?: number;
}

export interface PhysicalDisk {
  device: string;
  name: string;
  model: string;
  vendor?: string;
  serial?: string;
  firmware?: string;
  protocol: DiskProtocol;
  mediaType: DiskMediaType;
  rotational: boolean;
  rotationRate?: number;
  sizeBytes: number;
  health: DiskHealthStatus;
  healthMessage?: string;
  failureReasons?: string[];
  tempC?: number;
  powerOnHours?: number;
  powerCycles?: number;
  wearoutPercent?: number;
  healthPercent?: number;
  tbw?: number;
  tbr?: number;
  reallocatedSectors?: number;
  pendingSectors?: number;
  uncorrectableSectors?: number;
  crcErrors?: number;
  mediaErrors?: number;
  criticalWarnings?: number;
  unsafeShutdowns?: number;
  partitions: PhysicalDiskPartition[];
  smartAttributes?: SmartAttribute[];
  smartEnabled?: boolean;
  isSynthetic?: boolean;
}

/* ------------------------------------------------------------------ *
 * Server Uptime & Availability
 * ------------------------------------------------------------------ */

export interface UptimeInfo {
  seconds: number;
  formatted: string;
  bootTime: number;
  bootFormatted: string;
  days: number;
  hours: number;
  minutes: number;
  lifetimeIdlePercent?: number;
  lifetimeActivePercent?: number;
  status: 'stable' | 'fresh_boot' | 'long_running';
}


/**
 * Projected fill trajectory for one filesystem.
 *
 * `direction` is deliberately coarse and `daysUntilFull` deliberately absent
 * unless the fit is worth trusting: a confident-looking projection built from
 * two noisy points is worse than none.
 */
export interface DiskTrend {
  mountPoint: string;
  /** Signed; negative means the volume is being reclaimed. */
  bytesPerDay: number;
  direction: 'filling' | 'draining' | 'stable';
  /** Only present when filling, and only when the answer is under a year. */
  daysUntilFull?: number;
  sampleCount: number;
  spanHours: number;
}

/** Log-derived error signal for one container. See collectors/logscan.ts. */
export interface ContainerLogSignal {
  name: string;
  containerName: string;
  /** Context only: many healthy programs log everything to stderr. */
  stderrPerMin: number;
  errorsPerMin: number;
  errorLines: number;
  windowSec: number;
  /** Consecutive scans with at least one error; the persistence signal. */
  consecutiveScans: number;
  /** First matching line in the window, for an actionable detail. */
  sample?: string;
  checkedAt: number;
}

/** One entry from an *arr application's own health endpoint. */
export interface ServiceHealthIssue {
  source: string;
  type: 'warning' | 'error';
  message: string;
}

/** Health and recent-failure state for one *arr service. */
export interface ServiceHealthReport {
  name: string;
  service: string;
  issues: ServiceHealthIssue[];
  /** Failed operations inside the window; undefined when history was unavailable. */
  recentFailures?: number;
  failureWindowHours: number;
  /** Set when the service could not be queried at all. */
  unreachable?: string;
  checkedAt: number;
}

/** One top-level folder in a download root. */
export interface ReclaimEntry {
  name: string;
  path: string;
  bytes: number;
  fileCount: number;
  /** The download client still has a torrent pointing at this path. */
  isActive: boolean;
  torrentState?: string;
  /** Download finished (seeding). Only these are fair evidence about linking. */
  isSeeding: boolean;
  /** Files with nlink > 1, i.e. already hard-linked into a library. */
  linkedFiles: number;
  linkedBytes: number;
  reclaimable: boolean;
}

/**
 * Cross-reference of what is on the download volume against what the download
 * client still knows about. Report-only; see collectors/reclaim.ts.
 */
export interface ReclaimReport {
  generatedAt: number;
  roots: string[];
  scannedRoots: number;
  totalBytes: number;
  entries: ReclaimEntry[];
  reclaimableBytes: number;
  reclaimableCount: number;
  totalFiles: number;
  /** How many files are shared with a library rather than duplicated. */
  linkedFiles: number;
  /* Restricted to finished downloads, which is the only fair denominator for
   * "are imports linking or copying?". */
  finishedFiles: number;
  finishedLinkedFiles: number;
  /** Bytes held by finished downloads that share nothing with a library. */
  finishedUnlinkedBytes: number;
  source: string;
}

export type Severity = 'ok' | 'warn' | 'crit';

/** A single thing currently wrong, from any source. See problems.ts. */
export interface Problem {
  /** Stable across samples and keyed on the subject, never the reading. */
  id: string;
  severity: Severity;
  scope: 'host' | 'disk' | 'container' | 'probe';
  label: string;
  detail: string;
  /** The container this problem is about, when it is about one. */
  container?: string;
  /**
   * Shown but never alerted, and left out of the verdict. Set when the
   * container's alerts are off, snoozed or it belongs to an ephemeral project.
   */
  muted?: boolean;
}

/** Why a container's alerts are silenced. See derive/alerts.ts. */
export interface ContainerAlertState {
  muted: boolean;
  /** `label`: `guardian.alerts=off`; `override`: turned off in Guardian;
   *  `snooze`: muted until `until`; `ephemeral`: matches an ephemeral project pattern. */
  reason?: 'label' | 'override' | 'snooze' | 'ephemeral';
  /** Epoch ms when a snooze ends. */
  until?: number;
}

/** One thing wrong with a container. See derive/containers.ts. */
export interface ContainerIssue {
  severity: Severity;
  /** Short label for the card. */
  label: string;
  /** Fuller explanation for a tooltip. */
  detail: string;
}

/* ------------------------------------------------------------------ *
 * Glance: derived judgement, computed once in Core (derive/glance.ts)
 * ------------------------------------------------------------------ */

export type PulseLevel = 'ok' | 'warn' | 'crit' | 'sample';

export interface Verdict {
  level: PulseLevel;
  /** Prefix such as "Attention required" / "All systems nominal", for emphasis. */
  lead: string;
  /** The rest of the sentence after the lead. */
  body: string;
  text: string;
}

export interface FleetSummary {
  total: number;
  running: number;
  /** Cleanly stopped: exited/created with nothing wrong. */
  stopped: number;
  unhealthy: number;
  restarting: number;
  /** Anything with a crit/warn issue, including the two above. */
  flagged: number;
}

export interface StorageSummary {
  usedPercent: number;
  usedBytes: number;
  totalBytes: number;
  freeBytes: number;
  /** Mount point of the fullest volume. */
  tightestMount: string;
  tightestPercent: number;
  volumeCount: number;
}

export interface MemoryBreakdown {
  /** Application (anonymous) memory. */
  appBytes: number;
  /** Reclaimable page cache + buffers. */
  cacheBytes: number;
  freeBytes: number;
  /** Slab, kernel stacks, page tables, shmem overlap etc. -- the unexplained rest. */
  otherBytes: number;
  totalBytes: number;
  /** False when the host did not report anon memory and the split is a guess. */
  detailed: boolean;
}

export interface Glance {
  verdict: Verdict;
  fleet: FleetSummary;
  storage: StorageSummary | null;
  memory: MemoryBreakdown;
  load: { load1: number; threads: number; perThread: number; severity: Severity };
  cpuTempC?: number;
  hottestDrive?: { name: string; model: string; tempC: number };
  pruneWorthwhile: boolean;
  rebootRequired: boolean;
}

export interface ThermalSensor {
  name: string;
  label: string;
  tempC: number;
  isCritical: boolean;
}

export interface FanSensor {
  name: string;
  label: string;
  rpm: number;
}

export interface GpuTelemetry {
  id: string;
  name: string;
  driver?: string;
  utilizationPercent: number;
  memoryUsedBytes: number;
  memoryTotalBytes: number;
  memoryPercent: number;
  temperatureC?: number;
  powerWatts?: number;
  fanSpeedPercent?: number;
  /** Current and maximum render-clock, where the driver exposes them. */
  clockMhz?: number;
  clockMaxMhz?: number;
  /** True when the GPU shares system RAM, so the memory fields carry no meaning. */
  sharedMemory?: boolean;
}

export interface WanTelemetry {
  publicIp?: string;
  isp?: string;
  city?: string;
  country?: string;
  countryCode?: string;
  pingMs?: number;
  lastChecked?: number;
}

export interface SpeedtestResult {
  id: string;
  timestamp: number;
  downloadMbps: number;
  uploadMbps: number;
  pingMs: number;
  jitterMs?: number;
  server?: string;
}

export interface SpeedtestProgress {
  phase: 'idle' | 'ping' | 'download' | 'upload' | 'complete' | 'error';
  currentMbps: number;
  progressPercent: number;
  downloadMbps?: number;
  uploadMbps?: number;
  pingMs?: number;
  error?: string;
}

export type AppWidgetType = 'media' | 'downloads' | 'dns' | 'arr' | 'custom';

export interface AppWidgetData {
  type: AppWidgetType;
  title?: string;
  subtitle?: string;
  statusText?: string;
  badge?: string;
  badgeColor?: 'ok' | 'warn' | 'crit' | 'brand' | 'muted';
  metrics?: Array<{ label: string; value: string | number }>;
  updatedAt: number;
}

export interface NetworkInterface {
  name: string;
  rxBytesPerSec: number;
  txBytesPerSec: number;
  rxTotalBytes: number;
  txTotalBytes: number;
}

/**
 * Intel thermal-throttle counters from
 * `/sys/devices/system/cpu/cpu*\/thermal_throttle`.
 *
 * Temperature alone does not tell you whether the CPU actually gave up clock
 * speed -- a box can sit at 95C and still run flat out, or throttle hard in
 * short bursts that a 15-second temperature sample never catches. These are
 * monotonic counters, so a rising `coreEvents` between samples is proof the
 * silicon stepped down.
 */
export interface CpuThrottle {
  coreEvents: number;
  packageEvents: number;
  coreTotalTimeMs: number;
  packageTotalTimeMs: number;
  currentMhz?: number;
  maxMhz?: number;
  /** True when the counters moved since the previous sample. */
  throttlingNow: boolean;
}

/**
 * Battery and mains state, from `/sys/class/power_supply`.
 *
 * On a laptop pressed into service as a server this is effectively a built-in
 * UPS: `onMains: false` means the machine is running on battery and you have a
 * bounded amount of time to react. This kernel does not expose `energy_now` or
 * `power_now` on this hardware, so a runtime estimate is not always possible --
 * `minutesRemaining` is therefore optional rather than guessed at.
 */
export interface BatteryTelemetry {
  present: boolean;
  onMains: boolean;
  chargePercent?: number;
  status?: string;
  technology?: string;
  cycleCount?: number;
  minutesRemaining?: number;
  powerWatts?: number;
  voltageVolts?: number;
}

/**
 * Per-device block I/O, derived from `/proc/diskstats` deltas.
 *
 * I/O wait tells you the host is blocked on storage but not which device is
 * responsible. `utilPercent` comes from the kernel's io_ms counter -- the share
 * of wall-clock during which the queue was non-empty -- which is the same
 * number iostat calls %util.
 */
export interface DiskIo {
  device: string;
  readBytesPerSec: number;
  writeBytesPerSec: number;
  readIopsPerSec: number;
  writeIopsPerSec: number;
  utilPercent: number;
}

export interface HostTelemetry {
  hostname: string;
  os: string;
  kernel: string;
  uptimeSeconds: number;
  uptimeFormatted: string;
  uptimeInfo?: UptimeInfo;
  cpu: CpuInfo;
  packageTempC?: number;
  memory: MemoryInfo;
  disks: DiskMount[];
  physicalDisks?: PhysicalDisk[];
  thermals: ThermalSensor[];
  fans?: FanSensor[];
  throttle?: CpuThrottle;
  battery?: BatteryTelemetry;
  diskIo?: DiskIo[];
  gpu?: GpuTelemetry[];
  wan?: WanTelemetry;
  pressure?: PressureInfo;
  /**
   * True when the distro has flagged a pending reboot (kernel/libc update) via
   * `/var/run/reboot-required`. Only ever true on evidence: from inside a
   * container that cannot see the host's /var/run this stays false.
   */
  rebootRequired?: boolean;
  /** Packages that asked for the reboot, from `reboot-required.pkgs` when present. */
  rebootRequiredPackages?: string[];
  network: NetworkInterface[];
  timestamp: number;
}

export interface ContainerPort {
  privatePort: number;
  publicPort?: number;
  type: string;
  ip?: string;
}

export interface HealthProbe {
  start: number;
  exitCode: number;
  output: string;
}

export interface ContainerItem {
  id: string;
  name: string;
  image: string;
  state: 'running' | 'exited' | 'restarting' | 'paused' | 'dead' | 'created';
  status: string;
  health: 'healthy' | 'unhealthy' | 'starting' | 'none';
  created: number;
  composeProject?: string;
  ports: ContainerPort[];
  cpuPercent?: number;
  memoryBytes?: number;
  memoryLimitBytes?: number;
  /** True when the operator set an explicit `-m`; otherwise the limit is host RAM. */
  memoryLimitIsExplicit?: boolean;
  /** Cores this container may use, when capped. */
  cpuLimitCores?: number;
  /** Share of its own CPU allowance, not of the host. */
  cpuPercentOfLimit?: number;
  /** cgroup throttling counter rose since the previous sample. */
  cpuThrottlingNow?: boolean;
  networkRxBytesPerSec?: number;
  networkTxBytesPerSec?: number;
  blockReadBytesPerSec?: number;
  blockWriteBytesPerSec?: number;
  /** Age of the stats sample in ms; large values mean the stream is stalled. */
  statAgeMs?: number;

  /* From /containers/{id}/json — the diagnostic half of a container's state. */
  restartCount?: number;
  exitCode?: number;
  /** Last error string the daemon recorded for this container. */
  stateError?: string;
  oomKilled?: boolean;
  startedAt?: number;
  finishedAt?: number;
  /** Recent healthcheck probes, newest last. Only in `GET /containers/:id`; lists carry `lastHealthCheck`. */
  healthLog?: HealthProbe[];
  /** The newest healthcheck probe, trimmed. Carried by list payloads in place of `healthLog`. */
  lastHealthCheck?: HealthCheckSummary;
  /** e.g. "bridge", "host", or "container:gluetun" for a shared namespace. */
  networkMode?: string;
  /** Resolved when networkMode points at another container. */
  networkParent?: string;
  /** The container carries the `guardian.alerts=off` label. */
  alertsLabelOff?: boolean;
  /** Derived in Core: whether and why this container's alerts are silenced. */
  alerts?: ContainerAlertState;
  // Custom metadata from store
  displayName?: string;
  iconUrl?: string;
  customUrl?: string;
  category?: string;
  hidden?: boolean;
  pinned?: boolean;
  order?: number;
  integration?: string;
  integrationConfig?: Record<string, string>;
  widget?: AppWidgetData;
  /* Derived in Core (derive/containers.ts) so every client agrees. */
  /** Everything wrong with this container; empty array when nothing is. */
  issues?: ContainerIssue[];
  /** Worst of `issues`, `ok` when there are none. */
  severity?: Severity;
  /** Stopped cleanly with nothing wrong. See isQuietlyStopped(). */
  quietlyStopped?: boolean;
}

export interface CustomAppBookmark {
  id: string;
  name: string;
  url: string;
  iconUrl?: string;
  category?: string;
  description?: string;
  pinned?: boolean;
  order?: number;
  integration?: string;
  integrationConfig?: Record<string, string>;
  widget?: AppWidgetData;
}

export interface DockerSystemDf {
  imagesTotal: number;
  imagesActive: number;
  imagesSize: number;
  imagesReclaimable: number;
  containersTotal: number;
  containersActive: number;
  containersSize: number;
  volumesTotal: number;
  volumesSize: number;
  volumesReclaimable: number;
  reclaimableTotalBytes: number;
  reclaimableFormatted: string;

  /*
   * Reclaimable space, split by what it actually takes to reclaim it.
   *
   * The prune button removes dangling images only, so reporting one combined
   * figure meant the banner promised space the button could never free — and
   * then kept asking after the user had already pruned everything it could.
   */
  /** Untagged layers. Safe to remove; this is what "Prune" frees. */
  danglingBytes: number;
  danglingCount: number;
  /** Tagged images no container uses. Removing them means re-pulling. */
  unusedTaggedBytes: number;
  unusedTaggedCount: number;
}

export interface ServiceProbeResult {
  name: string;
  url: string;
  port: number;
  statusCode: number | null;
  status: 'up' | 'down' | 'unauthorized' | 'redirect';
  latencyMs: number;
  lastChecked: number;
  notes?: string;
}

export interface HistoryPoint {
  timestamp: number;
  cpu: number;
  ram: number;
  netRx: number;
  netTx: number;
  temp: number;
  battery?: number;
}

export interface DashboardSettings {
  defaultHostMode: 'auto' | 'lan' | 'tailscale' | 'custom';
  lanIp: string;
  tailscaleIp: string;
  customHostUrl?: string;
  refreshIntervalSec: number;
  title: string;
  /** Only notify at or above this severity. Defaults to warn. */
  alertMinSeverity?: 'warn' | 'crit';
  /** How long before an unresolved problem is mentioned again. */
  alertCooldownMinutes?: number;
  /*
   * Alert channels. Each needs both of its fields before it is attempted; half
   * a credential pair cannot address anyone and firing anyway only produces log
   * noise that looks like a real outage.
   */
  alertTelegramBotToken?: string;
  alertTelegramChatId?: string;
  /** WhatsApp via CallMeBot. Number includes the country code. */
  alertWhatsappPhone?: string;
  alertWhatsappApiKey?: string;
  /**
   * Compose project globs (`*` wildcard, case-insensitive), e.g. `cms-pr*`.
   * Matching containers are shown but never alert: short-lived preview
   * environments would otherwise page on every teardown.
   */
  ephemeralProjectPatterns?: string[];
}

export type RouterRole = 'gateway' | 'ap';

export interface RouterConfig {
  id: string;
  label: string;
  host: string;
  port?: number;
  ssl?: boolean;
  username: string;
  hasPassword?: boolean;
  role: RouterRole;
  enabled: boolean;
}

export interface UserConfigStore {
  settings: DashboardSettings;
  containers: Record<string, {
    displayName?: string;
    iconUrl?: string;
    customUrl?: string;
    category?: string;
    hidden?: boolean;
    pinned?: boolean;
    order?: number;
    integration?: string;
    integrationConfig?: Record<string, string>;
    /** Never alert on this container. */
    alertsOff?: boolean;
    /** Epoch ms; alerts are snoozed until then. */
    mutedUntil?: number;
  }>;
  customApps: CustomAppBookmark[];
  routers?: RouterConfig[];
}

/* ------------------------------------------------------------------ *
 * Public (redacted) API shape
 *
 * Internal state keeps every credential, because the prober, the service
 * health scanner, the widget integrations and alert delivery all need them.
 * Nothing that leaves the process may carry one: `redact.ts` maps the internal
 * types below onto these public ones at the serialisation boundary.
 * ------------------------------------------------------------------ */

/**
 * A key inside `integrationConfig` whose value is a credential. Matching keys
 * are removed from public output and listed by name in `integrationSecretsSet`.
 */
export const SECRET_KEY_PATTERN = /(api[-_]?key|token|password|secret)/i;

/**
 * Alert settings that are write-only. The bot token and API key are
 * credentials; the chat id and phone number are personal data.
 */
export const WRITE_ONLY_SETTINGS_KEYS = [
  'alertTelegramBotToken',
  'alertTelegramChatId',
  'alertWhatsappPhone',
  'alertWhatsappApiKey',
] as const;

export type WriteOnlySettingsKey = (typeof WRITE_ONLY_SETTINGS_KEYS)[number];

/** Present on public containers/bookmarks/overrides that had an integrationConfig. */
export interface IntegrationSecretsFlag {
  /** Names of secret keys (see SECRET_KEY_PATTERN) that hold a non-empty value. */
  integrationSecretsSet?: string[];
}

export type ContainerOverride = UserConfigStore['containers'][string];

export type PublicContainerItem = ContainerItem & IntegrationSecretsFlag;
export type PublicCustomAppBookmark = CustomAppBookmark & IntegrationSecretsFlag;
export type PublicContainerOverride = ContainerOverride & IntegrationSecretsFlag;

export type PublicDashboardSettings = Omit<DashboardSettings, WriteOnlySettingsKey> & {
  /** Bot token and chat id are both stored. */
  alertTelegramConfigured?: boolean;
  /** Phone number and API key are both stored. */
  alertWhatsappConfigured?: boolean;
};

export interface PublicUserConfigStore {
  settings: PublicDashboardSettings;
  containers: Record<string, PublicContainerOverride>;
  customApps: PublicCustomAppBookmark[];
}

/** Written so fields added to FullDashboardState flow through unchanged. */
export type PublicDashboardState = Omit<FullDashboardState, 'containers' | 'config'> & {
  containers: PublicContainerItem[];
  config: PublicUserConfigStore;
};

/*
 * Write semantics for secrets. On every endpoint that accepts them, a secret
 * that is absent or `""` keeps the stored value and `null` clears it, so a
 * client re-saving a form it received redacted can never wipe a credential.
 */
export type IntegrationConfigInput = Record<string, string | null>;

export type ContainerOverridePatch = Omit<Partial<ContainerOverride>, 'integrationConfig'> & {
  integrationConfig?: IntegrationConfigInput;
};

export type CustomAppInput = Omit<CustomAppBookmark, 'integrationConfig'> & {
  integrationConfig?: IntegrationConfigInput;
};

export type SettingsPatch = Partial<Omit<DashboardSettings, WriteOnlySettingsKey>> & {
  [K in WriteOnlySettingsKey]?: string | null;
};

/**
 * Where each slice of the payload actually came from. `synthetic` means the
 * collector could not reach the real source and returned sample data, which the
 * UI must label rather than present as a measurement.
 */
export interface DataSources {
  host: 'live' | 'synthetic';
  docker: 'live' | 'synthetic';
}

export interface FullDashboardState {
  host: HostTelemetry;
  containers: ContainerItem[];
  dockerDf: DockerSystemDf | null;
  probes: ServiceProbeResult[];
  /** Everything currently wrong, worst first. */
  problems?: Problem[];
  /** Download-volume cross-reference. Absent until the first slow scan. */
  reclaim?: ReclaimReport;
  /** Per-service health from the *arr APIs. Populated by a slow timer. */
  serviceHealth?: ServiceHealthReport[];
  /** Containers whose logs show errors. Populated by a slow timer. */
  logSignals?: ContainerLogSignal[];
  /** Fill projections, keyed by mount point. Absent until enough history exists. */
  diskTrends?: DiskTrend[];
  /** OpenWrt router telemetry. Absent when the daemon has never answered. */
  router?: RouterTelemetry;
  /** Fleet of OpenWrt routers. Absent when no routers are configured or reachable. */
  routers?: RouterFleet;
  config: UserConfigStore;
  history: HistoryPoint[];
  sources: DataSources;
  /** Verdict and summaries derived in Core. See derive/glance.ts. */
  glance?: Glance;
}

/* ------------------------------------------------------------------ *
 * Metric history
 * ------------------------------------------------------------------ */

export type MetricKey = 'cpu' | 'ram' | 'swap' | 'temp' | 'netRx' | 'netTx' | 'disk' | 'battery';

export type HistoryRange = '1h' | '6h' | '24h' | '7d' | '30d';

export interface MetricSample {
  t: number;
  v: Partial<Record<MetricKey, number>>;
}

export interface HistoryPointValue {
  t: number;
  v: number;
}

export interface HistorySeries {
  metric: MetricKey;
  range: HistoryRange;
  resolution: 'fine' | 'medium' | 'coarse';
  bucketMs: number;
  points: HistoryPointValue[];
  stats: {
    min: number;
    max: number;
    avg: number;
    latest: number;
    count: number;
  } | null;
}

/* ------------------------------------------------------------------ *
 * Application logs
 * ------------------------------------------------------------------ */

export type LogLevel = 'debug' | 'info' | 'warn' | 'error';

export interface LogEntry {
  id: number;
  t: number;
  level: LogLevel;
  scope: string;
  message: string;
  detail?: unknown;
}

/* ------------------------------------------------------------------ *
 * Power control
 * ------------------------------------------------------------------ */

export type PowerAction = 'shutdown' | 'reboot';

export interface PowerCapability {
  enabled: boolean;
  mechanism: string | null;
  description: string | null;
  inContainer: boolean;
  /** The exact string a caller must echo back to confirm. */
  confirmationPhrase: string;
  reason?: string;
}

/* ------------------------------------------------------------------ *
 * Process telemetry
 * ------------------------------------------------------------------ */

export interface ProcessItem {
  pid: number;
  ppid?: number;
  user: string;
  name: string;
  cmd: string;
  cpuPercent: number;
  memPercent: number;
  memBytes: number;
  netRxBytesPerSec?: number;
  netTxBytesPerSec?: number;
}

/* ------------------------------------------------------------------ *
 * Router telemetry (router-telemetry daemon on OpenWrt)
 * ------------------------------------------------------------------ */

export interface RouterMemory {
  total_bytes: number;
  available_bytes: number;
  used_bytes: number;
  used_percent: number;
  swap_total_bytes: number;
  swap_free_bytes: number;
  swap_used_percent: number;
}

export interface RouterStorage {
  mount: string;
  total_bytes: number;
  free_bytes: number;
  used_bytes: number;
  used_percent: number;
}

export interface RouterSystem {
  hostname: string;
  model: string;
  kernel: string;
  uptime_secs: number;
  load_average: [number, number, number];
  cpu_count: number;
  cpu_usage_percent: number;
  memory: RouterMemory;
  usb_storage: RouterStorage | null;
}

export type RouterWanRole = 'primary' | 'backup';

export interface RouterWanInterface {
  name: string;
  device: string;
  label: string;
  role: RouterWanRole;
  status: string;
  online: boolean;
  latency_ms: number | null;
  uptime: string | null;
  rx_rate_mbps?: number;
  tx_rate_mbps?: number;
}

export interface RouterMultiWan {
  source: 'mwan3' | 'sysfs';
  interfaces: RouterWanInterface[];
  active: string | null;
  failover: boolean;
}

export interface RouterIspBandwidth {
  interface: string;
  label: string;
  role: RouterWanRole;
  today_rx_bytes: number;
  today_tx_bytes: number;
  month_rx_bytes: number;
  month_tx_bytes: number;
}

export interface RouterWifiRadio {
  device: string;
  ssid: string;
  mode: string;
  channel: number | null;
  frequency_ghz: number | null;
  clients: number;
}

export interface RouterConnectedClient {
  hostname: string;
  ip: string;
  mac: string;
  connection_type: string;
  signal_dbm: number | null;
  tx_rate_mbps: number | null;
}

export interface RouterWifi {
  total_clients: number;
  radios: RouterWifiRadio[];
  clients?: RouterConnectedClient[];
}

export interface RouterAdGuard {
  port53_tcp: boolean;
  port53_udp: boolean;
  dns_responding: boolean;
}

export interface RouterApInfo {
  upstream_ip: string;
  upstream_reachable: boolean;
  upstream_latency_ms: number | null;
  bridge_dev: string;
}

/** Payload served by the router daemon or normalized from ubus RPC. */
export interface RouterTelemetryPayload {
  timestamp: number;
  version: string;
  role?: RouterRole;
  system: RouterSystem;
  multi_wan?: RouterMultiWan;
  isp_bandwidth?: RouterIspBandwidth[];
  wifi?: RouterWifi;
  adguard?: RouterAdGuard;
  ap?: RouterApInfo;
}

/**
 * What Guardian publishes. `status` says how fresh `data` is: `live` from this
 * sample, `stale` from the last good fetch, `offline` when nothing is known.
 */
export interface RouterTelemetry {
  id?: string;
  label?: string;
  role?: RouterRole;
  status: 'live' | 'stale' | 'offline';
  endpoint: string;
  fetchedAt: number | null;
  error?: string;
  data: RouterTelemetryPayload | null;
}

export interface RouterFleetSummary {
  total: number;
  live: number;
  stale: number;
  offline: number;
  totalClients: number;
}

export interface RouterFleet {
  nodes: RouterTelemetry[];
  summary: RouterFleetSummary;
}

/* ------------------------------------------------------------------ *
 * Live topics (GET /live?topics=…). See live.ts.
 * ------------------------------------------------------------------ */

export type LiveTopic = 'summary' | 'problems' | 'containers' | 'host' | 'storage' | 'network' | 'routers';

/** The few numbers every client shows on its first screen. */
export interface SummaryKpi {
  cpuPercent: number;
  iowaitPercent: number;
  memoryPercent: number;
  /** Absent when the host has no swap. */
  swapPercent?: number;
  netRxBytesPerSec: number;
  netTxBytesPerSec: number;
  tempC?: number;
}

/** `summary`: sent every tick, and by `GET /summary`. Small by design (under 3 KB). */
export interface LiveSummary {
  seq: number;
  timestamp: number;
  hostname: string;
  os: string;
  uptimeSeconds: number;
  glance: Glance;
  /** Worst first, at most SUMMARY_MAX_PROBLEMS; `problemCount` is the full count. */
  problems: Problem[];
  problemCount: number;
  kpi: SummaryKpi;
  /** This tick's sample; append it to the series from `GET /history/recent`. */
  point: HistoryPoint;
  sources: DataSources;
}

/** The last healthcheck probe, trimmed. Lists carry this instead of `healthLog`. */
export interface HealthCheckSummary {
  start: number;
  exitCode: number;
  /** At most 120 characters. */
  output: string;
}

/** `containers`: a full snapshot on connect, then diffs keyed by container id. */
export interface LiveContainersSnapshot {
  kind: 'snapshot';
  seq: number;
  containers: PublicContainerItem[];
  customApps: PublicCustomAppBookmark[];
  serviceHealth: ServiceHealthReport[];
  logSignals: ContainerLogSignal[];
}

export interface LiveContainersDiff {
  kind: 'diff';
  seq: number;
  /** The `seq` this diff applies to. A client holding anything else must reconnect for a snapshot. */
  baseSeq: number;
  /** Added or changed containers, whole. */
  upserts: PublicContainerItem[];
  /** Ids of containers that are gone. */
  removed: string[];
  /** Present only when they changed. */
  customApps?: PublicCustomAppBookmark[];
  serviceHealth?: ServiceHealthReport[];
  logSignals?: ContainerLogSignal[];
}

export type LiveContainers = LiveContainersSnapshot | LiveContainersDiff;

/** `host`: live host telemetry (including disk I/O rates), without volumes, WAN and interfaces. */
export type LiveHost = { seq: number } & Omit<HostTelemetry, 'disks' | 'physicalDisks' | 'wan' | 'network'>;

/** `storage`: sent on connect and only when something in it changes. */
export interface LiveStorage {
  seq: number;
  disks: DiskMount[];
  physicalDisks: PhysicalDisk[];
  diskTrends: DiskTrend[];
  reclaim?: ReclaimReport;
  dockerDf: DockerSystemDf | null;
}

/** `network`: interfaces, WAN and service probes. */
export interface LiveNetwork {
  seq: number;
  interfaces: NetworkInterface[];
  wan?: WanTelemetry;
  probes: ServiceProbeResult[];
}

/** `problems`: the full list (summary carries at most 8). Sent on connect and when it changes. */
export interface LiveProblems {
  seq: number;
  problems: Problem[];
}

/** `routers`: the gateway and the fleet. Sent on connect and when it changes. */
export interface LiveRouters {
  seq: number;
  router?: RouterTelemetry;
  routers?: RouterFleet;
}
