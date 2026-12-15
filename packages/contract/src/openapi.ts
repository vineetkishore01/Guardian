/**
 * OpenAPI registry for every Guardian API v1 route.
 *
 * Routes are documented under `/api/v1`; Core keeps `/api/*` as an alias for
 * one minor version. GETs are open. Every state-changing operation carries the
 * `deviceToken` bearer scheme (enforced from Phase 2: control pairing).
 */
import {
  OpenAPIRegistry,
  OpenApiGeneratorV31,
  type RouteConfig,
  type ResponseConfig,
} from '@asteasolutions/zod-to-openapi';
import type { ZodType } from 'zod';
import { z } from './zod.js';
import { ApiError, OkResponse } from './errors.js';
import { FullDashboardState } from './state.js';
import { LiveSummary, LiveProblems, LiveContainers, LiveHost, LiveStorage, LiveNetwork, LiveRouters, RecentHistoryResponse } from './live.js';
import { Meta, HealthResponse, Session, PairRequest, PairResponse, PairingCode, DevicesResponse } from './meta.js';
import {
  ContainerOverrideUpdate,
  CustomAppUpsertRequest,
  ContainerItem,
  ContainerLogsResponse,
  ContainerActionResponse,
  ContainerUpdateResponse,
  PruneRequest,
  PruneResponse,
} from './containers.js';
import { UserConfigStore, SettingsUpdateRequest } from './settings.js';
import { ServiceProbeResult } from './network.js';
import {
  SpeedtestRunResponse,
  SpeedtestHistoryResponse,
  SpeedtestProgressResponse,
  WanRefreshResponse,
} from './network.js';
import { MetricKey, HistoryRange, HistorySeriesResponse, HistoryMultiResponse } from './history.js';
import { LogLevel, LogsResponse } from './logs.js';
import { ProcessSort, ProcessesResponse } from './processes.js';
import { SmartDisksResponse, SmartRefreshResponse } from './storage.js';
import { PowerAction, PowerCapability, PowerActionRequest, PowerActionResponse } from './power.js';
import {
  RouterTelemetry,
  RoutersResponse,
  RouterProbeRequest,
  RouterProbeResponse,
  RouterUpsertRequest,
} from './routers.js';

export const API_PREFIX = '/api/v1';
/** Bumped on any contract change a deployed client cannot tolerate. Served by `GET /meta`. */
export const API_LEVEL = 1;
/** Contract version; independent of the Guardian release. */
export const CONTRACT_VERSION = '1.0.0';

export const registry = new OpenAPIRegistry();

registry.registerComponent('securitySchemes', 'deviceToken', {
  type: 'http',
  scheme: 'bearer',
  description:
    'Paired-device token. Required for every state-changing operation once control pairing (Phase 2) is enabled; reads stay open.',
});

type Method = 'get' | 'post' | 'delete';

const errorResponse = (description: string): ResponseConfig => ({
  description,
  content: { 'application/json': { schema: ApiError } },
});

interface RouteSpec {
  method: Method;
  path: string;
  operationId: string;
  tag: string;
  summary: string;
  description?: string;
  params?: z.ZodObject;
  query?: z.ZodObject;
  body?: ZodType;
  bodyRequired?: boolean;
  response: ZodType;
  responseDescription?: string;
  /** Extra non-2xx statuses beyond 500 (and 401 for secured routes). */
  errors?: Record<number, string>;
  /** A write that needs no device token (pairing itself). */
  open?: boolean;
  /** A read that needs a device token. */
  secured?: boolean;
}

const STATE_CHANGING: ReadonlySet<Method> = new Set(['post', 'delete']);

function route(spec: RouteSpec): void {
  const secured = spec.secured ?? (STATE_CHANGING.has(spec.method) && !spec.open);
  const responses: RouteConfig['responses'] = {
    200: {
      description: spec.responseDescription ?? 'OK',
      content: { 'application/json': { schema: spec.response } },
    },
  };
  for (const [code, desc] of Object.entries(spec.errors ?? {})) {
    responses[Number(code)] = errorResponse(desc);
  }
  if (secured) responses[401] = errorResponse('Missing or invalid device token');
  responses[500] = errorResponse('Unexpected server error');

  const request: NonNullable<RouteConfig['request']> = {};
  if (spec.params) request.params = spec.params;
  if (spec.query) request.query = spec.query;
  if (spec.body) {
    request.body = {
      required: spec.bodyRequired ?? true,
      content: { 'application/json': { schema: spec.body } },
    };
  }

  registry.registerPath({
    method: spec.method,
    path: `${API_PREFIX}${spec.path}`,
    operationId: spec.operationId,
    tags: [spec.tag],
    summary: spec.summary,
    ...(spec.description ? { description: spec.description } : {}),
    ...(Object.keys(request).length > 0 ? { request } : {}),
    ...(secured ? { security: [{ deviceToken: [] }] } : {}),
    responses,
  });
}

/* ------------------------------ Params ------------------------------ */

const containerIdParam = z.object({
  id: z.string().openapi({ description: 'Container id or name', param: { name: 'id', in: 'path' } }),
});
const containerNameParam = z.object({
  name: z.string().openapi({ description: 'Container name (overrides are keyed by name)', param: { name: 'name', in: 'path' } }),
});
const idParam = z.object({ id: z.string().openapi({ param: { name: 'id', in: 'path' } }) });

/* ------------------------------ System ------------------------------ */

route({
  method: 'get',
  path: '/meta',
  operationId: 'getMeta',
  tag: 'system',
  summary: 'Server version, API level and capabilities',
  response: Meta,
});

route({
  method: 'get',
  path: '/health',
  operationId: 'getHealth',
  tag: 'system',
  summary: 'Liveness of the Core process',
  response: HealthResponse,
});

route({
  method: 'get',
  path: '/status',
  operationId: 'getStatus',
  tag: 'state',
  summary: 'The latest full dashboard snapshot',
  response: FullDashboardState,
});

registry.registerPath({
  method: 'get',
  path: `${API_PREFIX}/live`,
  operationId: 'streamLive',
  tags: ['state'],
  summary: 'Server-sent event stream: topic events, or whole-state frames',
  description: [
    'A `text/event-stream`. Lines starting with `:` are keep-alive comments.',
    '',
    'With `topics`, each event is named after its topic, carries `id: <seq>`, and its `data:` is that topic\'s payload:',
    '`summary` → LiveSummary (every tick), `problems` → LiveProblems (on connect, then on change), `containers` → LiveContainers (a snapshot on connect, then diffs whose `baseSeq` chains them),',
    '`host` → LiveHost (every tick), `storage` → LiveStorage (on connect, then on change), `network` → LiveNetwork (every tick),',
    '`routers` → LiveRouters (on connect, then on change). Every connect starts with a snapshot of each subscribed topic;',
    'a client that sees a containers diff with an unexpected `baseSeq` reconnects.',
    '',
    'Without `topics` (deprecated; kept for one minor version), each unnamed `data:` frame is a whole FullDashboardState.',
  ].join('\n'),
  request: {
    query: z.object({
      topics: z.string().optional().openapi({
        description: 'Comma-separated LiveTopic list; unknown names are ignored.',
        example: 'summary,containers',
        param: { name: 'topics', in: 'query' },
      }),
    }),
  },
  responses: {
    200: {
      description: 'Event stream. Each topic event\'s data is the matching Live* schema; legacy frames are FullDashboardState.',
      content: {
        'text/event-stream': {
          schema: z.union([LiveSummary, LiveProblems, LiveContainers, LiveHost, LiveStorage, LiveNetwork, LiveRouters, FullDashboardState]),
        },
      },
    },
  },
});

route({
  method: 'get',
  path: '/summary',
  operationId: 'getSummary',
  tag: 'state',
  summary: 'The `summary` topic as one request, for widgets and Shortcuts',
  description: 'Sends an `ETag`; a matching `If-None-Match` gets an empty 304.',
  response: LiveSummary,
});

route({
  method: 'get',
  path: '/history/recent',
  operationId: 'getRecentHistory',
  tag: 'history',
  summary: 'The short-term series behind the sparklines',
  description: 'Fetch once, then append `summary.point` from each live tick.',
  response: RecentHistoryResponse,
});

route({
  method: 'get',
  path: '/containers/{id}',
  operationId: 'getContainer',
  tag: 'containers',
  summary: 'One container, with its full healthcheck log',
  params: containerIdParam,
  response: ContainerItem,
  errors: { 404: 'No such container' },
});

/* ------------------------------ Pairing ----------------------------- */

route({
  method: 'get',
  path: '/session',
  operationId: 'getSession',
  tag: 'pairing',
  summary: 'Whether controls need pairing, and whether this caller is paired',
  response: Session,
});

route({
  method: 'post',
  path: '/pair',
  operationId: 'pair',
  tag: 'pairing',
  summary: 'Exchange a one-time pairing code for a device token',
  description:
    'Codes are six digits, valid 10 minutes and single-use. Limited to 5 attempts per minute per IP; a code is invalidated after 10 failures. With `client: "web"` the token is set as an httpOnly cookie and omitted from the body.',
  open: true,
  body: PairRequest,
  response: PairResponse,
  errors: {
    400: 'Malformed code',
    401: 'Wrong or expired code',
    409: 'Control auth is off; nothing to pair',
    429: 'Too many attempts',
  },
});

route({
  method: 'post',
  path: '/pair/new-code',
  operationId: 'requestPairingCode',
  tag: 'pairing',
  summary: 'Print a fresh pairing code to the Guardian log',
  description: 'The code is never returned; read it with `docker logs guardian`. Rate-limited like `/pair`.',
  open: true,
  response: OkResponse,
  errors: { 429: 'Too many attempts' },
});

route({
  method: 'post',
  path: '/pairing-code',
  operationId: 'createPairingCode',
  tag: 'pairing',
  summary: 'Mint a one-time code to pair another device',
  description: 'Shown as a QR code: `guardian://pair?url=<server url>&code=<code>`.',
  response: PairingCode,
  errors: { 409: 'Control auth is off; nothing to pair' },
});

route({
  method: 'get',
  path: '/devices',
  operationId: 'listDevices',
  tag: 'pairing',
  summary: 'Paired devices',
  secured: true,
  response: DevicesResponse,
  errors: { 401: 'Missing or invalid device token' },
});

route({
  method: 'delete',
  path: '/devices/{id}',
  operationId: 'revokeDevice',
  tag: 'pairing',
  summary: 'Revoke a paired device (`current` revokes the caller)',
  params: idParam,
  response: OkResponse,
  errors: { 404: 'No such device' },
});

/* ------------------------------ Config ------------------------------ */

route({
  method: 'get',
  path: '/config',
  operationId: 'getConfig',
  tag: 'config',
  summary: 'User configuration, with all secrets removed',
  response: UserConfigStore,
});

route({
  method: 'post',
  path: '/config/settings',
  operationId: 'updateSettings',
  tag: 'config',
  summary: 'Patch dashboard settings',
  body: SettingsUpdateRequest,
  response: UserConfigStore,
  responseDescription: 'The updated configuration',
  errors: { 400: 'Invalid settings payload' },
});

route({
  method: 'post',
  path: '/containers/{name}/custom',
  operationId: 'updateContainerOverride',
  tag: 'config',
  summary: 'Set display overrides and integration for a container',
  params: containerNameParam,
  body: ContainerOverrideUpdate,
  response: UserConfigStore,
  responseDescription: 'The updated configuration',
  errors: { 400: 'Invalid container override payload' },
});

route({
  method: 'post',
  path: '/custom-apps',
  operationId: 'upsertCustomApp',
  tag: 'config',
  summary: 'Create or update a custom app bookmark',
  body: CustomAppUpsertRequest,
  response: UserConfigStore,
  responseDescription: 'The updated configuration',
  errors: { 400: 'A bookmark requires a name and a url' },
});

route({
  method: 'delete',
  path: '/custom-apps/{id}',
  operationId: 'deleteCustomApp',
  tag: 'config',
  summary: 'Delete a custom app bookmark',
  params: idParam,
  response: UserConfigStore,
  responseDescription: 'The updated configuration',
});

/* ---------------------------- Containers ---------------------------- */

route({
  method: 'get',
  path: '/containers/{id}/logs',
  operationId: 'getContainerLogs',
  tag: 'containers',
  summary: 'Recent stdout/stderr lines of a container',
  params: containerIdParam,
  query: z.object({
    tail: z.coerce
      .number()
      .int()
      .optional()
      .openapi({ description: 'Lines to return, 1..2000 (default 200)', param: { name: 'tail', in: 'query' } }),
  }),
  response: ContainerLogsResponse,
});

for (const [action, verb] of [
  ['restart', 'Restart'],
  ['stop', 'Stop'],
  ['start', 'Start'],
] as const) {
  route({
    method: 'post',
    path: `/containers/{id}/${action}`,
    operationId: `${action}Container`,
    tag: 'containers',
    summary: `${verb} a container`,
    params: containerIdParam,
    response: ContainerActionResponse,
  });
}

route({
  method: 'post',
  path: '/containers/{id}/update',
  operationId: 'updateContainer',
  tag: 'containers',
  summary: 'Pull the latest image and recreate the container',
  description: 'The container is recreated, so it comes back with a new id (`newId`).',
  params: containerIdParam,
  response: ContainerUpdateResponse,
});

route({
  method: 'post',
  path: '/docker/prune',
  operationId: 'pruneImages',
  tag: 'containers',
  summary: 'Remove unused Docker images',
  description: '`dangling` (default) removes untagged layers only; `all` also removes tagged images no container uses.',
  body: PruneRequest,
  bodyRequired: false,
  response: PruneResponse,
});

/* ------------------------------ Probes ------------------------------ */

route({
  method: 'post',
  path: '/probes/refresh',
  operationId: 'refreshProbes',
  tag: 'network',
  summary: 'Re-run every service probe now',
  response: z.array(ServiceProbeResult),
});

/* ------------------------------ History ----------------------------- */

const rangeQuery = HistoryRange.optional().openapi({
  description: 'Defaults to 24h; an unknown value falls back to 24h.',
  param: { name: 'range', in: 'query' },
});

route({
  method: 'get',
  path: '/history/{metric}',
  operationId: 'getMetricHistory',
  tag: 'history',
  summary: 'Long-term history of one metric',
  params: z.object({ metric: MetricKey.openapi({ param: { name: 'metric', in: 'path' } }) }),
  query: z.object({ range: rangeQuery }),
  response: HistorySeriesResponse,
  errors: { 400: 'Unknown metric' },
});

route({
  method: 'get',
  path: '/history',
  operationId: 'getHistory',
  tag: 'history',
  summary: 'Several metric series in one round trip',
  query: z.object({
    range: rangeQuery,
    metrics: z.string().optional().openapi({
      description: 'Comma-separated MetricKey list; unknown keys are ignored; empty means all.',
      example: 'cpu,ram,temp',
      param: { name: 'metrics', in: 'query' },
    }),
  }),
  response: HistoryMultiResponse,
});

/* -------------------------------- Logs ------------------------------ */

route({
  method: 'get',
  path: '/logs',
  operationId: 'getLogs',
  tag: 'logs',
  summary: "Guardian's own application log",
  query: z.object({
    level: LogLevel.optional().openapi({ description: 'Minimum level', param: { name: 'level', in: 'query' } }),
    scope: z.string().optional().openapi({ param: { name: 'scope', in: 'query' } }),
    limit: z.coerce.number().int().optional().openapi({ description: 'Default 200', param: { name: 'limit', in: 'query' } }),
    since: z.coerce.number().optional().openapi({ description: 'Epoch ms', param: { name: 'since', in: 'query' } }),
  }),
  response: LogsResponse,
});

route({
  method: 'delete',
  path: '/logs',
  operationId: 'clearLogs',
  tag: 'logs',
  summary: "Clear Guardian's application log",
  response: OkResponse,
});

/* ----------------------------- Processes ---------------------------- */

route({
  method: 'get',
  path: '/processes',
  operationId: 'getProcesses',
  tag: 'host',
  summary: 'Top host processes',
  query: z.object({
    sort: ProcessSort.optional().openapi({ description: 'Default cpu', param: { name: 'sort', in: 'query' } }),
    limit: z.coerce.number().int().optional().openapi({ description: '1..100, default 30', param: { name: 'limit', in: 'query' } }),
    search: z.string().optional().openapi({ param: { name: 'search', in: 'query' } }),
  }),
  response: ProcessesResponse,
});

/* ------------------------------- Disks ------------------------------ */

route({
  method: 'get',
  path: '/disks/smart',
  operationId: 'getSmartDisks',
  tag: 'storage',
  summary: 'Physical disks with S.M.A.R.T. health (cached, 60 s TTL)',
  response: SmartDisksResponse,
});

route({
  method: 'post',
  path: '/disks/smart/refresh',
  operationId: 'refreshSmartDisks',
  tag: 'storage',
  summary: 'Re-read S.M.A.R.T. data now, bypassing the cache',
  response: SmartRefreshResponse,
});

/* --------------------------- Speedtest & WAN ------------------------ */

route({
  method: 'post',
  path: '/speedtest/run',
  operationId: 'runSpeedtest',
  tag: 'network',
  summary: 'Run a speed test and wait for the result',
  response: SpeedtestRunResponse,
});

route({
  method: 'get',
  path: '/speedtest/history',
  operationId: 'getSpeedtestHistory',
  tag: 'network',
  summary: 'Past speed test results and current progress',
  response: SpeedtestHistoryResponse,
});

route({
  method: 'get',
  path: '/speedtest/progress',
  operationId: 'getSpeedtestProgress',
  tag: 'network',
  summary: 'Live progress of a running speed test (null when idle)',
  response: SpeedtestProgressResponse,
});

route({
  method: 'post',
  path: '/network/wan/refresh',
  operationId: 'refreshWan',
  tag: 'network',
  summary: 'Re-resolve public IP, ISP and WAN latency',
  response: WanRefreshResponse,
});

/* ------------------------------- Power ------------------------------ */

route({
  method: 'get',
  path: '/power',
  operationId: 'getPowerCapability',
  tag: 'power',
  summary: 'Whether shutdown/reboot is available, and the confirmation phrase',
  response: PowerCapability,
});

route({
  method: 'post',
  path: '/power/{action}',
  operationId: 'executePowerAction',
  tag: 'power',
  summary: 'Shut down or reboot the host',
  params: z.object({ action: PowerAction.openapi({ param: { name: 'action', in: 'path' } }) }),
  body: PowerActionRequest,
  response: PowerActionResponse,
  errors: {
    400: 'Unknown action or confirmation mismatch',
    403: 'Power controls are disabled',
    501: 'No supported power mechanism',
  },
});

/* ------------------------------ Routers ----------------------------- */

route({
  method: 'get',
  path: '/router',
  operationId: 'getPrimaryRouter',
  tag: 'routers',
  summary: 'The gateway router (status offline when none)',
  response: RouterTelemetry,
});

route({
  method: 'get',
  path: '/routers',
  operationId: 'getRouters',
  tag: 'routers',
  summary: 'Router fleet telemetry and configs (passwords never included)',
  response: RoutersResponse,
});

route({
  method: 'post',
  path: '/routers/probe',
  operationId: 'probeRouter',
  tag: 'routers',
  summary: 'Test a router connection without saving it',
  description: 'Only private LAN IPv4 hosts are accepted. A failed connection is a 200 with `ok: false`.',
  body: RouterProbeRequest,
  response: RouterProbeResponse,
  errors: { 400: 'Missing or non-LAN host' },
});

route({
  method: 'post',
  path: '/routers',
  operationId: 'upsertRouter',
  tag: 'routers',
  summary: 'Add or update a router',
  body: RouterUpsertRequest,
  response: RoutersResponse,
  errors: { 400: 'Invalid router configuration or non-LAN host' },
});

route({
  method: 'delete',
  path: '/routers/{id}',
  operationId: 'deleteRouter',
  tag: 'routers',
  summary: 'Remove a router',
  params: idParam,
  response: RoutersResponse,
  errors: { 400: 'Router id is required' },
});

/* ----------------------------- Generation --------------------------- */

/** Recursively sorts object keys so the serialised document is byte-stable. */
function sortKeys(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(sortKeys);
  if (value && typeof value === 'object') {
    const out: Record<string, unknown> = {};
    for (const key of Object.keys(value).sort()) {
      out[key] = sortKeys((value as Record<string, unknown>)[key]);
    }
    return out;
  }
  return value;
}

/** Builds the OpenAPI 3.1 document, with deterministic key order. */
export function buildOpenApiDocument(): Record<string, unknown> {
  const generator = new OpenApiGeneratorV31(registry.definitions);
  const doc = generator.generateDocument({
    openapi: '3.1.0',
    info: {
      title: 'Guardian API',
      version: CONTRACT_VERSION,
      description:
        'Guardian Core API v1. Reads are open; state-changing operations require a paired device token. `/api/*` is an alias of `/api/v1/*` for one minor version.',
      license: { name: 'MIT', identifier: 'MIT' },
      // Read by scripts/check-breaking.ts and mirrored by GET /meta.
      'x-api-level': API_LEVEL,
    },
    servers: [{ url: '/', description: 'The Guardian instance serving this document' }],
    tags: [
      { name: 'system' },
      { name: 'pairing' },
      { name: 'state' },
      { name: 'config' },
      { name: 'containers' },
      { name: 'host' },
      { name: 'storage' },
      { name: 'network' },
      { name: 'history' },
      { name: 'logs' },
      { name: 'power' },
      { name: 'routers' },
    ],
  });
  return sortKeys(doc) as Record<string, unknown>;
}

/** The exact bytes written to `openapi.json`. */
export function serializeOpenApiDocument(): string {
  return `${JSON.stringify(buildOpenApiDocument(), null, 2)}\n`;
}
