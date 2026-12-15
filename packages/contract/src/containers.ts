import { z } from './zod.js';
import { Severity } from './problems.js';

/**
 * Keys inside an `integrationConfig` that hold credentials. Their values are
 * write-only: Core stores them in `secrets.json` and never sends them back; a
 * response lists which ones are set in `integrationSecretsSet` instead.
 */
export const SECRET_KEY_PATTERN = /(api[-_]?key|token|password|secret)/i;

/** Integration settings as served: never contains a key matching `SECRET_KEY_PATTERN`. */
export const IntegrationConfig = z
  .record(z.string(), z.string())
  .refine((cfg) => Object.keys(cfg).every((k) => !SECRET_KEY_PATTERN.test(k)), {
    message: 'integrationConfig in a response must not carry secret keys',
  })
  .openapi('IntegrationConfig', {
    description:
      'Non-secret integration settings (e.g. `url`). Keys matching /(api[-_]?key|token|password|secret)/i are never present; see `integrationSecretsSet`.',
  });

/**
 * Integration settings as written. A secret key that is absent or `""` keeps
 * the stored value; `null` clears it.
 */
export const IntegrationConfigUpdate = z
  .record(z.string(), z.string().nullable())
  .openapi('IntegrationConfigUpdate', {
    description:
      'Integration settings to store. For secret keys: absent or "" keeps the stored value, null clears it.',
  });

/** Names of the secret `integrationConfig` keys that have a stored value. */
const integrationSecretsSet = z
  .array(z.string())
  .optional()
  .openapi({ description: 'Secret integrationConfig keys that currently have a stored value.' });

export const AppWidgetType = z.enum(['media', 'downloads', 'dns', 'arr', 'custom']).openapi('AppWidgetType');

export const AppWidgetData = z
  .object({
    type: AppWidgetType,
    title: z.string().optional(),
    subtitle: z.string().optional(),
    statusText: z.string().optional(),
    badge: z.string().optional(),
    badgeColor: z.enum(['ok', 'warn', 'crit', 'brand', 'muted']).optional(),
    metrics: z
      .array(z.object({ label: z.string(), value: z.union([z.string(), z.number()]) }).openapi('AppWidgetMetric'))
      .optional(),
    updatedAt: z.number(),
  })
  .openapi('AppWidgetData');

export const ContainerPort = z
  .object({
    privatePort: z.number(),
    publicPort: z.number().optional(),
    type: z.string(),
    ip: z.string().optional(),
  })
  .openapi('ContainerPort');

export const HealthProbe = z
  .object({ start: z.number(), exitCode: z.number(), output: z.string() })
  .openapi('HealthProbe');

/** The newest healthcheck probe, trimmed to 120 characters. Lists carry this instead of `healthLog`. */
export const HealthCheckSummary = z
  .object({ start: z.number(), exitCode: z.number(), output: z.string() })
  .openapi('HealthCheckSummary');

/** One derived reason a container needs attention. Computed in Core. */
export const ContainerIssue = z
  .object({ severity: Severity, label: z.string(), detail: z.string() })
  .openapi('ContainerIssue');
export type ContainerIssue = z.infer<typeof ContainerIssue>;

/** Whether and why a container's alerts are silenced. Derived in Core. */
export const ContainerAlertState = z
  .object({
    muted: z.boolean(),
    /** `label`: `guardian.alerts=off`; `override`: turned off in Guardian; `snooze`: until `until`; `ephemeral`: matches an ephemeral project pattern. */
    reason: z.enum(['label', 'override', 'snooze', 'ephemeral']).optional(),
    /** Epoch ms when a snooze ends. */
    until: z.number().optional(),
  })
  .openapi('ContainerAlertState');
export type ContainerAlertState = z.infer<typeof ContainerAlertState>;

export const ContainerState = z
  .enum(['running', 'exited', 'restarting', 'paused', 'dead', 'created'])
  .openapi('ContainerState');
export const ContainerHealth = z.enum(['healthy', 'unhealthy', 'starting', 'none']).openapi('ContainerHealth');

export const ContainerItem = z
  .object({
    id: z.string(),
    name: z.string(),
    image: z.string(),
    state: ContainerState,
    status: z.string(),
    health: ContainerHealth,
    created: z.number(),
    composeProject: z.string().optional(),
    ports: z.array(ContainerPort),
    cpuPercent: z.number().optional(),
    memoryBytes: z.number().optional(),
    memoryLimitBytes: z.number().optional(),
    /** True when the operator set an explicit `-m`; otherwise the limit is host RAM. */
    memoryLimitIsExplicit: z.boolean().optional(),
    cpuLimitCores: z.number().optional(),
    /** Share of its own CPU allowance, not of the host. */
    cpuPercentOfLimit: z.number().optional(),
    cpuThrottlingNow: z.boolean().optional(),
    networkRxBytesPerSec: z.number().optional(),
    networkTxBytesPerSec: z.number().optional(),
    blockReadBytesPerSec: z.number().optional(),
    blockWriteBytesPerSec: z.number().optional(),
    /** Age of the stats sample in ms; large values mean the stream is stalled. */
    statAgeMs: z.number().optional(),
    restartCount: z.number().optional(),
    exitCode: z.number().optional(),
    stateError: z.string().optional(),
    oomKilled: z.boolean().optional(),
    startedAt: z.number().optional(),
    finishedAt: z.number().optional(),
    /** Recent healthcheck probes, newest last. Only in `GET /containers/{id}`; lists carry `lastHealthCheck`. */
    healthLog: z.array(HealthProbe).optional(),
    /** The newest probe, trimmed. Carried by list payloads in place of `healthLog`. */
    lastHealthCheck: HealthCheckSummary.optional(),
    /** e.g. "bridge", "host", or "container:<parent>" for a shared namespace. */
    networkMode: z.string().optional(),
    networkParent: z.string().optional(),
    /** The container carries the `guardian.alerts=off` label. */
    alertsLabelOff: z.boolean().optional(),
    /** Derived in Core: whether and why this container's alerts are silenced. */
    alerts: ContainerAlertState.optional(),
    displayName: z.string().optional(),
    iconUrl: z.string().optional(),
    customUrl: z.string().optional(),
    category: z.string().optional(),
    hidden: z.boolean().optional(),
    pinned: z.boolean().optional(),
    order: z.number().optional(),
    integration: z.string().optional(),
    integrationConfig: IntegrationConfig.optional(),
    integrationSecretsSet,
    widget: AppWidgetData.optional(),
    /** Derived in Core: everything wrong with this container, worst first. */
    issues: z.array(ContainerIssue).optional(),
    /** Derived in Core: the worst issue's severity, `ok` when none. */
    severity: Severity.optional(),
    /** Derived in Core: stopped cleanly on purpose, so not a problem. */
    quietlyStopped: z.boolean().optional(),
  })
  .openapi('ContainerItem');
export type ContainerItem = z.infer<typeof ContainerItem>;

export const CustomAppBookmark = z
  .object({
    id: z.string(),
    name: z.string(),
    url: z.string(),
    iconUrl: z.string().optional(),
    category: z.string().optional(),
    description: z.string().optional(),
    pinned: z.boolean().optional(),
    order: z.number().optional(),
    integration: z.string().optional(),
    integrationConfig: IntegrationConfig.optional(),
    integrationSecretsSet,
    widget: AppWidgetData.optional(),
  })
  .openapi('CustomAppBookmark');
export type CustomAppBookmark = z.infer<typeof CustomAppBookmark>;

/** Per-container user overrides, keyed by container name in `UserConfigStore.containers`. */
export const ContainerOverride = z
  .object({
    displayName: z.string().optional(),
    iconUrl: z.string().optional(),
    customUrl: z.string().optional(),
    category: z.string().optional(),
    hidden: z.boolean().optional(),
    pinned: z.boolean().optional(),
    order: z.number().optional(),
    integration: z.string().optional(),
    integrationConfig: IntegrationConfig.optional(),
    integrationSecretsSet,
    /** Never alert on this container. */
    alertsOff: z.boolean().optional(),
    /** Epoch ms; alerts are snoozed until then. */
    mutedUntil: z.number().optional(),
  })
  .openapi('ContainerOverride');

/** `POST /containers/{name}/custom`. `""` or `null` clears iconUrl, customUrl and integration. */
export const ContainerOverrideUpdate = z
  .object({
    displayName: z.string().optional(),
    iconUrl: z.string().nullable().optional(),
    customUrl: z.string().nullable().optional(),
    category: z.string().optional(),
    hidden: z.boolean().optional(),
    pinned: z.boolean().optional(),
    order: z.number().optional(),
    integration: z.string().nullable().optional(),
    integrationConfig: IntegrationConfigUpdate.optional(),
    /** Never alert on this container. */
    alertsOff: z.boolean().optional(),
    /** Snooze alerts until this epoch ms (capped at 30 days ahead); `null` or `0` ends a snooze. */
    mutedUntil: z.number().nullable().optional(),
  })
  .openapi('ContainerOverrideUpdate');

/** `POST /custom-apps`. Omit `id` to create; pass it to update. */
export const CustomAppUpsertRequest = z
  .object({
    id: z.string().optional(),
    name: z.string(),
    url: z.string(),
    iconUrl: z.string().optional(),
    category: z.string().optional(),
    description: z.string().optional(),
    pinned: z.boolean().optional(),
    integration: z.string().optional(),
    integrationConfig: IntegrationConfigUpdate.optional(),
  })
  .openapi('CustomAppUpsertRequest');

export const DockerSystemDf = z
  .object({
    imagesTotal: z.number(),
    imagesActive: z.number(),
    imagesSize: z.number(),
    imagesReclaimable: z.number(),
    containersTotal: z.number(),
    containersActive: z.number(),
    containersSize: z.number(),
    volumesTotal: z.number(),
    volumesSize: z.number(),
    volumesReclaimable: z.number(),
    reclaimableTotalBytes: z.number(),
    reclaimableFormatted: z.string(),
    /** Untagged layers. Safe to remove; this is what "Prune" frees. */
    danglingBytes: z.number(),
    danglingCount: z.number(),
    /** Tagged images no container uses. Removing them means re-pulling. */
    unusedTaggedBytes: z.number(),
    unusedTaggedCount: z.number(),
  })
  .openapi('DockerSystemDf');

export const ContainerLogSignal = z
  .object({
    name: z.string(),
    containerName: z.string(),
    stderrPerMin: z.number(),
    errorsPerMin: z.number(),
    errorLines: z.number(),
    windowSec: z.number(),
    consecutiveScans: z.number(),
    sample: z.string().optional(),
    checkedAt: z.number(),
  })
  .openapi('ContainerLogSignal');

export const ServiceHealthIssue = z
  .object({ source: z.string(), type: z.enum(['warning', 'error']), message: z.string() })
  .openapi('ServiceHealthIssue');

export const ServiceHealthReport = z
  .object({
    name: z.string(),
    service: z.string(),
    issues: z.array(ServiceHealthIssue),
    recentFailures: z.number().optional(),
    failureWindowHours: z.number(),
    unreachable: z.string().optional(),
    checkedAt: z.number(),
  })
  .openapi('ServiceHealthReport');

export const ContainerLogLine = z
  .object({
    stream: z.enum(['stdout', 'stderr']),
    timestamp: z.string().nullable(),
    message: z.string(),
  })
  .openapi('ContainerLogLine');

/** `GET /containers/{id}/logs`. `tail` is the number of lines returned. */
export const ContainerLogsResponse = z
  .object({ lines: z.array(ContainerLogLine), tail: z.number() })
  .openapi('ContainerLogsResponse');

/** `POST /containers/{id}/{restart,stop,start}` */
export const ContainerActionResponse = z
  .object({ ok: z.boolean(), message: z.string() })
  .openapi('ContainerActionResponse');

/** `POST /containers/{id}/update`. The container is recreated, so its id changes. */
export const ContainerUpdateResponse = z
  .object({ ok: z.boolean(), message: z.string(), newId: z.string() })
  .openapi('ContainerUpdateResponse');

export const PruneScope = z.enum(['dangling', 'all']).openapi('PruneScope');

/** `POST /docker/prune`. `all` also removes tagged images no container uses. */
export const PruneRequest = z.object({ scope: PruneScope.optional() }).openapi('PruneRequest');

export const PruneResponse = z
  .object({ success: z.boolean(), spaceReclaimedBytes: z.number(), scope: PruneScope })
  .openapi('PruneResponse');
