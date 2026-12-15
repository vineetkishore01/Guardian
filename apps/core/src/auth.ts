import crypto from 'node:crypto';
import type { Request, Response, NextFunction } from 'express';
import { logger } from './logger.js';
import { listDevices, saveDevices, type DeviceRecord } from './secrets.js';
import { sendError } from './http.js';

/* ------------------------------------------------------------------ *
 * Control pairing (no login)
 *
 * Reading is open. Every state-changing request needs a paired-device token,
 * sent as `Authorization: Bearer <token>` (native apps) or the httpOnly
 * `guardian_device` cookie (the web UI).
 *
 * Trust anchor: a one-time 6-digit pairing code printed to the container log.
 * Whoever can run `docker logs guardian` owns the instance. A paired device can
 * also mint a code on demand (Devices → Pair iPhone), which the web UI shows as
 * a QR code.
 *
 * Tokens are 256-bit random values. Only their SHA-256 is stored, in
 * secrets.json, so a leaked config backup cannot be replayed.
 *
 * GUARDIAN_CONTROL_AUTH=off restores the old fully open behaviour; /meta then
 * reports controlAuth: false and the web UI shows a permanent badge.
 * ------------------------------------------------------------------ */

export const COOKIE_NAME = 'guardian_device';
const CODE_TTL_MS = 10 * 60 * 1000;
const MAX_CODE_FAILURES = 10;
const ATTEMPTS_PER_MINUTE = 5;
/** Last-seen timestamps are written to disk at most this often per device. */
const LAST_SEEN_PERSIST_MS = 5 * 60 * 1000;
const COOKIE_MAX_AGE_S = 400 * 24 * 60 * 60; // the longest browsers honour

export function isControlAuthEnabled(): boolean {
  return !/^(off|false|0|no|disabled)$/i.test(process.env.GUARDIAN_CONTROL_AUTH ?? '');
}

/* ------------------------------ tokens ------------------------------ */

export function hashToken(token: string): string {
  return crypto.createHash('sha256').update(token).digest('hex');
}

function newToken(): string {
  return crypto.randomBytes(32).toString('base64url');
}

/** Reads the device token from the bearer header, falling back to the cookie. */
export function tokenFromRequest(req: Request): string | undefined {
  const header = req.headers.authorization;
  if (header?.startsWith('Bearer ')) {
    const token = header.slice(7).trim();
    if (token) return token;
  }
  const cookies = req.headers.cookie;
  if (!cookies) return undefined;
  for (const part of cookies.split(';')) {
    const [name, ...rest] = part.trim().split('=');
    if (name === COOKIE_NAME) {
      const value = decodeURIComponent(rest.join('='));
      return value || undefined;
    }
  }
  return undefined;
}

const lastPersisted = new Map<string, number>();

/** The device a request is authenticated as, updating its last-seen record. */
export function deviceForRequest(req: Request): DeviceRecord | undefined {
  const token = tokenFromRequest(req);
  if (!token) return undefined;
  const hash = hashToken(token);
  const devices = listDevices();
  const idx = devices.findIndex((d) =>
    d.tokenHash.length === hash.length &&
    crypto.timingSafeEqual(Buffer.from(d.tokenHash), Buffer.from(hash))
  );
  if (idx < 0) return undefined;

  const now = Date.now();
  const device = { ...devices[idx], lastSeenAt: now, lastIp: req.ip };
  devices[idx] = device;
  const persist = now - (lastPersisted.get(device.id) ?? 0) >= LAST_SEEN_PERSIST_MS;
  if (persist) lastPersisted.set(device.id, now);
  saveDevices(devices, persist);
  return device;
}

/* ------------------------------ pairing code ------------------------------ */

interface PairingCode {
  code: string;
  expiresAt: number;
  failures: number;
}

let pairingCode: PairingCode | null = null;
const attempts = new Map<string, number[]>();

function generateCode(): PairingCode {
  // crypto.randomInt is uniform; Math.random is not fit for a credential.
  const code = String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
  pairingCode = { code, expiresAt: Date.now() + CODE_TTL_MS, failures: 0 };
  return pairingCode;
}

/** A valid code, minting a new one if the old one expired or was burned. */
export function currentPairingCode(): PairingCode {
  if (!pairingCode || pairingCode.expiresAt <= Date.now() || pairingCode.failures >= MAX_CODE_FAILURES) {
    return generateCode();
  }
  return pairingCode;
}

/** Prints a code to the log, where the host owner reads it with `docker logs`. */
export function announcePairingCode(reason: string): void {
  if (!isControlAuthEnabled()) return;
  const { code, expiresAt } = currentPairingCode();
  const minutes = Math.round((expiresAt - Date.now()) / 60000);
  // Plain console as well as the logger, so it stands out in `docker logs`.
  console.log(`\n  Guardian pairing code: ${code}  (valid ${minutes} min; ${reason})\n`);
  logger.info('auth', `Pairing code issued (${reason})`, { expiresAt });
}

/** Sliding one-minute window per IP. Returns false when the caller is over the limit. */
function allowAttempt(ip: string, now: number): boolean {
  const recent = (attempts.get(ip) ?? []).filter((t) => now - t < 60_000);
  if (recent.length >= ATTEMPTS_PER_MINUTE) {
    attempts.set(ip, recent);
    return false;
  }
  recent.push(now);
  attempts.set(ip, recent);
  return true;
}

export type PairResult =
  | { ok: true; token: string; device: DeviceRecord }
  | { ok: false; status: 400 | 401 | 429; message: string };

export function pairDevice(code: unknown, name: unknown, ip: string, now = Date.now()): PairResult {
  if (!allowAttempt(ip, now)) {
    return { ok: false, status: 429, message: 'Too many attempts. Wait a minute and try again.' };
  }
  if (typeof code !== 'string' || !/^\d{6}$/.test(code.trim())) {
    return { ok: false, status: 400, message: 'The pairing code is six digits.' };
  }

  const active = pairingCode;
  if (!active || active.expiresAt <= now || active.failures >= MAX_CODE_FAILURES) {
    // Expired or burned: print a fresh one so the owner can retry straight away.
    announcePairingCode('previous code expired');
    return { ok: false, status: 401, message: 'That code has expired. A new one was printed to the Guardian log.' };
  }

  const matches = crypto.timingSafeEqual(Buffer.from(active.code), Buffer.from(code.trim()));
  if (!matches) {
    active.failures += 1;
    logger.warn('auth', 'Pairing attempt with a wrong code', { ip, failures: active.failures });
    if (active.failures >= MAX_CODE_FAILURES) {
      logger.warn('auth', 'Pairing code invalidated after repeated failures', { ip });
      pairingCode = null;
    }
    return { ok: false, status: 401, message: 'That code is not right.' };
  }

  // One-time: a used code is gone.
  pairingCode = null;

  const token = newToken();
  const cleanName = typeof name === 'string' && name.trim() ? name.trim().slice(0, 80) : 'Unnamed device';
  const device: DeviceRecord = {
    id: crypto.randomUUID(),
    name: cleanName,
    tokenHash: hashToken(token),
    createdAt: now,
    lastSeenAt: now,
    lastIp: ip,
  };
  saveDevices([...listDevices(), device]);
  logger.info('auth', `Paired device "${cleanName}"`, { device: device.id, ip });
  return { ok: true, token, device };
}

/**
 * "I don't have a code": prints a fresh one to the log. Open, because the code
 * only reaches someone who can read the host's logs; rate-limited like pairing.
 */
export function requestNewCode(ip: string, now = Date.now()): boolean {
  if (!allowAttempt(ip, now)) return false;
  pairingCode = null;
  announcePairingCode('requested from a client');
  return true;
}

export function revokeDevice(id: string): boolean {
  const devices = listDevices();
  const remaining = devices.filter((d) => d.id !== id);
  if (remaining.length === devices.length) return false;
  saveDevices(remaining);
  logger.info('auth', 'Revoked device', { device: id });
  return true;
}

/* ------------------------------ cookies ------------------------------ */

export function setDeviceCookie(res: Response, token: string, secure: boolean): void {
  res.append(
    'Set-Cookie',
    `${COOKIE_NAME}=${encodeURIComponent(token)}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${COOKIE_MAX_AGE_S}${secure ? '; Secure' : ''}`
  );
}

export function clearDeviceCookie(res: Response): void {
  res.append('Set-Cookie', `${COOKIE_NAME}=; Path=/; HttpOnly; SameSite=Strict; Max-Age=0`);
}

/* ------------------------------ middleware ------------------------------ */

/** Writes that need no device: pairing itself. Paths are relative to the API mount. */
const OPEN_WRITES = new Set(['POST /pair', 'POST /pair/new-code']);

declare module 'express-serve-static-core' {
  interface Request {
    device?: DeviceRecord;
  }
}

/**
 * Mounted on the API router. Reads pass; writes need a paired device unless
 * control auth is off. Every write is audited with the device, IP and result.
 */
export function requireDeviceForWrites(req: Request, res: Response, next: NextFunction): void {
  const isWrite = req.method !== 'GET' && req.method !== 'HEAD' && req.method !== 'OPTIONS';
  if (!isWrite) {
    next();
    return;
  }

  const routeKey = `${req.method} ${req.path}`;
  const device = deviceForRequest(req);
  req.device = device;

  res.on('finish', () => {
    logger.info('audit', routeKey, {
      device: device ? `${device.name} (${device.id.slice(0, 8)})` : 'unpaired',
      ip: req.ip,
      status: res.statusCode,
    });
  });

  if (OPEN_WRITES.has(routeKey) || !isControlAuthEnabled() || device) {
    next();
    return;
  }
  sendError(res, 401, 'Pair this device to use controls.', 'unauthorized');
}

/** For write-protected reads (the device list carries IPs). */
export function requireDevice(req: Request, res: Response, next: NextFunction): void {
  if (!isControlAuthEnabled()) {
    next();
    return;
  }
  const device = req.device ?? deviceForRequest(req);
  if (!device) {
    sendError(res, 401, 'Pair this device to use controls.', 'unauthorized');
    return;
  }
  req.device = device;
  next();
}

/** Public view of a device: never the hash. */
export function publicDevice(d: DeviceRecord, currentId?: string) {
  return {
    id: d.id,
    name: d.name,
    createdAt: d.createdAt,
    ...(d.lastSeenAt !== undefined ? { lastSeenAt: d.lastSeenAt } : {}),
    ...(d.lastIp ? { lastIp: d.lastIp } : {}),
    current: d.id === currentId,
  };
}

/** Test hook: forget the pairing code and rate-limit windows. */
export function resetAuthStateForTests(): void {
  pairingCode = null;
  attempts.clear();
  lastPersisted.clear();
}
