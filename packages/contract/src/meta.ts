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

/** A paired device as listed in Devices. The token itself is never returned after pairing. */
export const Device = z
  .object({
    id: z.string(),
    name: z.string(),
    createdAt: z.number(),
    lastSeenAt: z.number().optional(),
    lastIp: z.string().optional(),
    /** This is the device making the request. */
    current: z.boolean(),
  })
  .openapi('Device');
export type Device = z.infer<typeof Device>;

/** `GET /session`: whether controls need pairing and whether this caller is paired. */
export const Session = z
  .object({
    controlAuth: z.boolean(),
    /** Always true when controlAuth is false. */
    paired: z.boolean(),
    device: Device.optional(),
  })
  .openapi('Session');
export type Session = z.infer<typeof Session>;

/** `POST /pair`. `client: "web"` sets an httpOnly cookie instead of returning the token. */
export const PairRequest = z
  .object({
    code: z.string().openapi({ description: 'Six digits, from the Guardian log or a paired device', example: '042917' }),
    name: z.string().optional().openapi({ description: 'Shown in Devices, e.g. "iPhone"' }),
    client: z.enum(['web', 'native']).optional(),
  })
  .openapi('PairRequest');

export const PairResponse = z
  .object({
    /** Present for native clients only. Store it in the Keychain; it is never shown again. */
    token: z.string().optional(),
    device: Device,
  })
  .openapi('PairResponse');
export type PairResponse = z.infer<typeof PairResponse>;

/** `POST /pairing-code`: a one-time code a paired device shows (as a QR code) to pair another. */
export const PairingCode = z
  .object({ code: z.string(), expiresAt: z.number() })
  .openapi('PairingCode');

export const DevicesResponse = z.object({ devices: z.array(Device) }).openapi('DevicesResponse');
