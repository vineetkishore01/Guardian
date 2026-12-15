import { z } from './zod.js';

export const PowerAction = z.enum(['shutdown', 'reboot']).openapi('PowerAction');

export const PowerCapability = z
  .object({
    enabled: z.boolean(),
    mechanism: z.string().nullable(),
    description: z.string().nullable(),
    inContainer: z.boolean(),
    /** The exact string a caller must echo back to confirm. */
    confirmationPhrase: z.string(),
    reason: z.string().optional(),
  })
  .openapi('PowerCapability');

/** `POST /power/{action}`. `confirmation` must match `PowerCapability.confirmationPhrase`. */
export const PowerActionRequest = z.object({ confirmation: z.string() }).openapi('PowerActionRequest');

export const PowerActionResponse = z
  .object({
    ok: z.boolean(),
    action: PowerAction,
    /** The action fires after this delay, once the response is flushed. */
    scheduledInMs: z.number(),
    mechanism: z.string(),
  })
  .openapi('PowerActionResponse');
