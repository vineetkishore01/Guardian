/**
 * The web UI's one API client, typed end to end from @guardian/contract.
 *
 * Every request goes through `api` (openapi-fetch over the generated `paths`),
 * so a route or payload change in the contract is a compile error here, not a
 * runtime surprise. `call()` turns the error envelope into an `ApiError` and
 * handles the one cross-cutting flow: a control action from an unpaired
 * browser opens the "Unlock controls" prompt, then retries once paired.
 */
import createClient from 'openapi-fetch';
import type { paths, components } from './schema';

export type Schemas = components['schemas'];

export const api = createClient<paths>({ baseUrl: '', credentials: 'same-origin' });

/** A non-2xx response, from the `{ error: { code, message, detail? } }` envelope. */
export class ApiError extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
    message: string,
    readonly detail?: unknown
  ) {
    super(message);
  }
}

function toApiError(status: number, body: unknown): ApiError {
  const envelope = (body as { error?: { code?: unknown; message?: unknown; detail?: unknown } } | undefined)?.error;
  if (envelope && typeof envelope === 'object') {
    return new ApiError(
      status,
      typeof envelope.code === 'string' ? envelope.code : 'internal_error',
      typeof envelope.message === 'string' ? envelope.message : `HTTP ${status}`,
      envelope.detail
    );
  }
  return new ApiError(status, 'internal_error', `HTTP ${status}`);
}

/* ------------------------------ unlock flow ------------------------------ */

/**
 * Registered by <UnlockControlsProvider>. Resolves true once the browser is
 * paired, false if the user dismissed the prompt.
 */
type UnlockHandler = () => Promise<boolean>;
let unlockHandler: UnlockHandler | null = null;

export function setUnlockHandler(handler: UnlockHandler | null): void {
  unlockHandler = handler;
}

interface Result<T> {
  data?: T;
  error?: unknown;
  response: Response;
}

/**
 * Runs a request and returns its data, or throws ApiError. A 401 asks the user
 * to pair this browser and retries once.
 */
export async function call<T>(request: () => Promise<Result<T>>): Promise<T> {
  let result = await request();
  if (result.response.status === 401 && unlockHandler && (await unlockHandler())) {
    result = await request();
  }
  if (!result.response.ok) throw toApiError(result.response.status, result.error);
  return result.data as T;
}

/** A human message for any thrown value. */
export function errorMessage(err: unknown): string {
  return err instanceof Error ? err.message : String(err);
}
