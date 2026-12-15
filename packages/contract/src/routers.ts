/*
 * OpenWrt router telemetry. These payloads come from the router daemon / ubus
 * and are deliberately snake_case on the wire; keep them that way.
 */
import { z, numberTriple } from './zod.js';

export const RouterRole = z.enum(['gateway', 'ap']).openapi('RouterRole');

/** A configured router as served. The password is write-only; `hasPassword` says whether one is stored. */
export const RouterConfig = z
  .object({
    id: z.string(),
    label: z.string(),
    host: z.string(),
    port: z.number().optional(),
    ssl: z.boolean().optional(),
    username: z.string(),
    hasPassword: z.boolean().optional(),
    role: RouterRole,
    enabled: z.boolean(),
  })
  .openapi('RouterConfig');

export const RouterMemory = z
  .object({
    total_bytes: z.number(),
    available_bytes: z.number(),
    used_bytes: z.number(),
    used_percent: z.number(),
    swap_total_bytes: z.number(),
    swap_free_bytes: z.number(),
    swap_used_percent: z.number(),
  })
  .openapi('RouterMemory');

export const RouterStorage = z
  .object({
    mount: z.string(),
    total_bytes: z.number(),
    free_bytes: z.number(),
    used_bytes: z.number(),
    used_percent: z.number(),
  })
  .openapi('RouterStorage');

export const RouterSystem = z
  .object({
    hostname: z.string(),
    model: z.string(),
    kernel: z.string(),
    uptime_secs: z.number(),
    load_average: numberTriple(),
    cpu_count: z.number(),
    cpu_usage_percent: z.number(),
    memory: RouterMemory,
    usb_storage: RouterStorage.nullable(),
  })
  .openapi('RouterSystem');

export const RouterWanRole = z.enum(['primary', 'backup']).openapi('RouterWanRole');

export const RouterWanInterface = z
  .object({
    name: z.string(),
    device: z.string(),
    label: z.string(),
    role: RouterWanRole,
    status: z.string(),
    online: z.boolean(),
    latency_ms: z.number().nullable(),
    uptime: z.string().nullable(),
    rx_rate_mbps: z.number().optional(),
    tx_rate_mbps: z.number().optional(),
  })
  .openapi('RouterWanInterface');

export const RouterMultiWan = z
  .object({
    source: z.enum(['mwan3', 'sysfs']),
    interfaces: z.array(RouterWanInterface),
    active: z.string().nullable(),
    failover: z.boolean(),
  })
  .openapi('RouterMultiWan');

export const RouterIspBandwidth = z
  .object({
    interface: z.string(),
    label: z.string(),
    role: RouterWanRole,
    today_rx_bytes: z.number(),
    today_tx_bytes: z.number(),
    month_rx_bytes: z.number(),
    month_tx_bytes: z.number(),
  })
  .openapi('RouterIspBandwidth');

export const RouterWifiRadio = z
  .object({
    device: z.string(),
    ssid: z.string(),
    mode: z.string(),
    channel: z.number().nullable(),
    frequency_ghz: z.number().nullable(),
    clients: z.number(),
  })
  .openapi('RouterWifiRadio');

export const RouterConnectedClient = z
  .object({
    hostname: z.string(),
    ip: z.string(),
    mac: z.string(),
    connection_type: z.string(),
    signal_dbm: z.number().nullable(),
    tx_rate_mbps: z.number().nullable(),
  })
  .openapi('RouterConnectedClient');

export const RouterWifi = z
  .object({
    total_clients: z.number(),
    radios: z.array(RouterWifiRadio),
    clients: z.array(RouterConnectedClient).optional(),
  })
  .openapi('RouterWifi');

export const RouterAdGuard = z
  .object({ port53_tcp: z.boolean(), port53_udp: z.boolean(), dns_responding: z.boolean() })
  .openapi('RouterAdGuard');

export const RouterApInfo = z
  .object({
    upstream_ip: z.string(),
    upstream_reachable: z.boolean(),
    upstream_latency_ms: z.number().nullable(),
    bridge_dev: z.string(),
  })
  .openapi('RouterApInfo');

/** Payload served by the router daemon or normalised from ubus RPC. */
export const RouterTelemetryPayload = z
  .object({
    timestamp: z.number(),
    version: z.string(),
    role: RouterRole.optional(),
    system: RouterSystem,
    multi_wan: RouterMultiWan.optional(),
    isp_bandwidth: z.array(RouterIspBandwidth).optional(),
    wifi: RouterWifi.optional(),
    adguard: RouterAdGuard.optional(),
    ap: RouterApInfo.optional(),
  })
  .openapi('RouterTelemetryPayload');

/** `status`: `live` from this sample, `stale` from the last good fetch, `offline` when nothing is known. */
export const RouterTelemetry = z
  .object({
    id: z.string().optional(),
    label: z.string().optional(),
    role: RouterRole.optional(),
    status: z.enum(['live', 'stale', 'offline']),
    endpoint: z.string(),
    fetchedAt: z.number().nullable(),
    error: z.string().optional(),
    data: RouterTelemetryPayload.nullable(),
  })
  .openapi('RouterTelemetry');

export const RouterFleetSummary = z
  .object({
    total: z.number(),
    live: z.number(),
    stale: z.number(),
    offline: z.number(),
    totalClients: z.number(),
  })
  .openapi('RouterFleetSummary');

export const RouterFleet = z
  .object({ nodes: z.array(RouterTelemetry), summary: RouterFleetSummary })
  .openapi('RouterFleet');

/** `GET /routers`, and the result of every router mutation. */
export const RoutersResponse = z
  .object({ fleet: RouterFleet, configs: z.array(RouterConfig) })
  .openapi('RoutersResponse');

/** `POST /routers/probe`. Only private LAN IPv4 hosts are accepted. */
export const RouterProbeRequest = z
  .object({
    host: z.string(),
    port: z.number().optional(),
    ssl: z.boolean().optional(),
    username: z.string().optional(),
    password: z.string().optional(),
    role: RouterRole.optional(),
  })
  .openapi('RouterProbeRequest');

export const RouterProbeResponse = z
  .object({
    ok: z.boolean(),
    model: z.string().optional(),
    hostname: z.string().optional(),
    release: z.string().optional(),
    kernel: z.string().optional(),
    error: z.string().optional(),
  })
  .openapi('RouterProbeResponse');

/**
 * `POST /routers` (create or update by `id`). `password`: absent or `""`
 * keeps the stored value, `null` clears it.
 */
export const RouterUpsertRequest = z
  .object({
    id: z.string(),
    label: z.string(),
    host: z.string(),
    port: z.number().optional(),
    ssl: z.boolean().optional(),
    username: z.string().optional(),
    password: z.string().nullable().optional(),
    role: RouterRole.optional(),
    enabled: z.boolean().optional(),
  })
  .openapi('RouterUpsertRequest');
