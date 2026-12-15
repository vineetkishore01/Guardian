import { z } from './zod.js';

export const NetworkInterface = z
  .object({
    name: z.string(),
    rxBytesPerSec: z.number(),
    txBytesPerSec: z.number(),
    rxTotalBytes: z.number(),
    txTotalBytes: z.number(),
  })
  .openapi('NetworkInterface');

export const WanTelemetry = z
  .object({
    publicIp: z.string().optional(),
    isp: z.string().optional(),
    city: z.string().optional(),
    country: z.string().optional(),
    countryCode: z.string().optional(),
    pingMs: z.number().optional(),
    lastChecked: z.number().optional(),
  })
  .openapi('WanTelemetry');

export const ServiceProbeResult = z
  .object({
    name: z.string(),
    url: z.string(),
    port: z.number(),
    statusCode: z.number().nullable(),
    status: z.enum(['up', 'down', 'unauthorized', 'redirect']),
    latencyMs: z.number(),
    lastChecked: z.number(),
    notes: z.string().optional(),
  })
  .openapi('ServiceProbeResult');

export const SpeedtestResult = z
  .object({
    id: z.string(),
    timestamp: z.number(),
    downloadMbps: z.number(),
    uploadMbps: z.number(),
    pingMs: z.number(),
    jitterMs: z.number().optional(),
    server: z.string().optional(),
  })
  .openapi('SpeedtestResult');

export const SpeedtestProgress = z
  .object({
    phase: z.enum(['idle', 'ping', 'download', 'upload', 'complete', 'error']),
    currentMbps: z.number(),
    progressPercent: z.number(),
    downloadMbps: z.number().optional(),
    uploadMbps: z.number().optional(),
    pingMs: z.number().optional(),
    error: z.string().optional(),
  })
  .openapi('SpeedtestProgress');

/** `POST /speedtest/run` */
export const SpeedtestRunResponse = z
  .object({ ok: z.boolean(), result: SpeedtestResult })
  .openapi('SpeedtestRunResponse');

/** `GET /speedtest/history` */
export const SpeedtestHistoryResponse = z
  .object({ history: z.array(SpeedtestResult), progress: SpeedtestProgress.nullable() })
  .openapi('SpeedtestHistoryResponse');

/** `GET /speedtest/progress`; `progress` is null when nothing is running. */
export const SpeedtestProgressResponse = z
  .object({ progress: SpeedtestProgress.nullable() })
  .openapi('SpeedtestProgressResponse');

/** `POST /network/wan/refresh` */
export const WanRefreshResponse = z
  .object({ ok: z.boolean(), wan: WanTelemetry })
  .openapi('WanRefreshResponse');
