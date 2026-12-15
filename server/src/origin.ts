import { Request, Response, NextFunction } from 'express';
import type { CorsOptions } from 'cors';

/*
 * Browser origin policy.
 *
 * `cors()` with no options let any web page open on a LAN browser call the API,
 * so a drive-by page could stop containers. Allowed now:
 *   - the page Guardian itself serves (Origin host equals the request host, or
 *     the X-Forwarded-Host a reverse proxy set),
 *   - every origin listed in GUARDIAN_ALLOWED_ORIGINS (comma-separated),
 *   - the Vite dev server on :5173, outside production.
 * Requests with no Origin header (curl, native apps, same-origin GETs) are not
 * browser cross-origin requests and pass untouched.
 */

const DEV_ORIGINS = ['http://localhost:5173', 'http://127.0.0.1:5173'];

function normalise(origin: string): string {
  return origin.trim().replace(/\/+$/, '').toLowerCase();
}

function configuredOrigins(): Set<string> {
  const list = (process.env.GUARDIAN_ALLOWED_ORIGINS || '')
    .split(',')
    .map(normalise)
    .filter(Boolean);
  if (process.env.NODE_ENV !== 'production') list.push(...DEV_ORIGINS);
  return new Set(list);
}

const allowedOrigins = configuredOrigins();

function firstHeader(value: string | string[] | undefined): string | undefined {
  const v = Array.isArray(value) ? value[0] : value;
  return v?.split(',')[0]?.trim().toLowerCase() || undefined;
}

export function isAllowedOrigin(origin: string, req: Request): boolean {
  const normalised = normalise(origin);
  if (allowedOrigins.has(normalised)) return true;

  let originHost: string;
  try {
    originHost = new URL(normalised).host;
  } catch {
    // Includes the literal "null" origin of sandboxed frames and file:// pages.
    return false;
  }
  const hosts = [firstHeader(req.headers.host), firstHeader(req.headers['x-forwarded-host'])];
  return hosts.some((h) => h !== undefined && h === originHost);
}

/** Reflects allowed origins; foreign ones get no Access-Control-* headers at all. */
export function corsOptionsDelegate(
  req: Request,
  callback: (err: Error | null, options?: CorsOptions) => void
): void {
  const origin = req.header('Origin');
  callback(null, { origin: origin !== undefined && isAllowedOrigin(origin, req) });
}

/*
 * CORS alone only stops a foreign page from *reading* a response. A simple
 * cross-origin POST (a form, or fetch with no custom headers) still reaches the
 * handler, so state-changing requests from a foreign origin are refused here.
 */
const SAFE_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);

export function rejectForeignWrites(req: Request, res: Response, next: NextFunction): void {
  const origin = req.header('Origin');
  if (SAFE_METHODS.has(req.method) || origin === undefined || isAllowedOrigin(origin, req)) {
    next();
    return;
  }
  res.status(403).json({ error: 'Origin not allowed' });
}
