import type { Response } from 'express';

/*
 * The one error envelope every non-2xx API response uses:
 *
 *   { "error": { "code": "not_found", "message": "…", "detail"?: … } }
 *
 * `code` is stable and machine-readable; `message` is safe to show in a UI.
 * Clients branch on the code, never on the message text.
 */

export type ErrorCode =
  | 'invalid_request'
  | 'unauthorized'
  | 'forbidden'
  | 'not_found'
  | 'conflict'
  | 'rate_limited'
  | 'not_supported'
  | 'internal_error';

const DEFAULT_CODES: Record<number, ErrorCode> = {
  400: 'invalid_request',
  401: 'unauthorized',
  403: 'forbidden',
  404: 'not_found',
  409: 'conflict',
  429: 'rate_limited',
  501: 'not_supported',
};

export function codeForStatus(status: number): ErrorCode {
  return DEFAULT_CODES[status] ?? 'internal_error';
}

export function sendError(
  res: Response,
  status: number,
  message: string,
  code: ErrorCode = codeForStatus(status),
  detail?: unknown
): Response {
  return res
    .status(status)
    .json({ error: { code, message, ...(detail !== undefined ? { detail } : {}) } });
}

/** Throw from a handler to answer with a specific status; the error middleware formats it. */
export class HttpError extends Error {
  constructor(
    readonly status: number,
    message: string,
    readonly code: ErrorCode = codeForStatus(status),
    readonly detail?: unknown
  ) {
    super(message);
  }
}
