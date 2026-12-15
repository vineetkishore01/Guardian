import { z } from './zod.js';

/**
 * Where each slice of the payload came from. `synthetic` means the collector
 * could not reach the real source and returned sample data.
 */
export const DataSources = z
  .object({ host: z.enum(['live', 'synthetic']), docker: z.enum(['live', 'synthetic']) })
  .openapi('DataSources');

export const Capabilities = z
  .object({
    docker: z.boolean(),
    smart: z.boolean(),
    gpu: z.boolean(),
    routers: z.boolean(),
    power: z.boolean(),
    speedtest: z.boolean(),
    reclaim: z.boolean(),
    /** Control endpoints require a paired device token. */
    controlAuth: z.boolean(),
  })
  .openapi('Capabilities');

/** `GET /meta`: lets a client detect an outdated server and hide unsupported features. */
export const Meta = z
  .object({
    /** Guardian release, e.g. "2.0.0". */
    version: z.string(),
    /** Integer bumped on any backwards-incompatible-for-clients contract change. */
    apiLevel: z.number().int(),
    /** Stable random id for this install; lets a client tell two servers apart. */
    instanceId: z.string(),
    hostname: z.string(),
    capabilities: Capabilities,
    sources: DataSources,
  })
  .openapi('Meta');
export type Meta = z.infer<typeof Meta>;

/** `GET /health`: liveness of the Core process itself. */
export const HealthResponse = z
  .object({
    ok: z.boolean(),
    uptimeSeconds: z.number(),
    sseClients: z.number(),
    containerStatStreams: z.number(),
    lastSampleAt: z.number().nullable(),
  })
  .openapi('HealthResponse');
