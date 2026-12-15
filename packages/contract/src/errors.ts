import { z } from './zod.js';

/** The one error envelope every non-2xx v1 response uses. */
export const ApiError = z
  .object({
    error: z.object({
      /** Machine-readable, stable, e.g. `not_found`, `invalid_body`, `docker_unavailable`. */
      code: z.string(),
      /** Human-readable; safe to show in a UI. */
      message: z.string(),
      detail: z.unknown().optional(),
    }),
  })
  .openapi('ApiError');
export type ApiError = z.infer<typeof ApiError>;

/** `{ ok, message }` acknowledgement used by simple control endpoints. */
export const OkResponse = z.object({ ok: z.boolean() }).openapi('OkResponse');
export type OkResponse = z.infer<typeof OkResponse>;
