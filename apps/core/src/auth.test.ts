import { test, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

// secrets.ts resolves DATA_DIR at import time, so point it at a throwaway
// directory before loading anything that persists devices.
const dataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'guardian-auth-'));
process.env.DATA_DIR = dataDir;

const auth = await import('./auth.js');
const secrets = await import('./secrets.js');

/** The code currently on offer, as the owner would read it from the log. */
function readCode(): string {
  return auth.currentPairingCode().code;
}

beforeEach(() => {
  auth.resetAuthStateForTests();
  secrets.saveDevices([]);
  delete process.env.GUARDIAN_CONTROL_AUTH;
});

test('a correct code pairs once and stores only the token hash', () => {
  const code = readCode();
  const result = auth.pairDevice(code, 'iPhone', '10.0.0.2');
  assert.ok(result.ok);
  if (!result.ok) return;

  assert.equal(result.token.length, 43, '256-bit base64url token');
  const stored = secrets.listDevices();
  assert.equal(stored.length, 1);
  assert.equal(stored[0].name, 'iPhone');
  assert.equal(stored[0].tokenHash, auth.hashToken(result.token));
  assert.ok(!JSON.stringify(stored).includes(result.token), 'raw token is never persisted');

  // Single-use: the same code cannot pair a second device.
  const again = auth.pairDevice(code, 'Mallory', '10.0.0.3');
  assert.equal(again.ok, false);
});

test('a wrong or malformed code is refused', () => {
  readCode();
  const wrong = auth.pairDevice('000000' === readCode() ? '111111' : '000000', 'x', '10.0.0.4');
  assert.deepEqual(wrong.ok ? null : wrong.status, 401);
  const malformed = auth.pairDevice('12ab', 'x', '10.0.0.5');
  assert.deepEqual(malformed.ok ? null : malformed.status, 400);
});

test('pairing allows 5 attempts per minute per IP', () => {
  const code = readCode();
  const bad = code === '000000' ? '111111' : '000000';
  const now = Date.now();
  for (let i = 0; i < 5; i++) auth.pairDevice(bad, 'x', '10.0.0.6', now + i);
  const limited = auth.pairDevice(code, 'x', '10.0.0.6', now + 10);
  assert.equal(limited.ok ? null : limited.status, 429, 'even the right code is refused while limited');

  // Another IP is unaffected, and the window slides.
  assert.equal(auth.pairDevice(code, 'y', '10.0.0.7', now + 20).ok, true);
});

test('a code is invalidated after 10 failures', () => {
  const code = readCode();
  const bad = code === '000000' ? '111111' : '000000';
  for (let i = 0; i < 10; i++) auth.pairDevice(bad, 'x', `10.0.1.${i}`);
  const late = auth.pairDevice(code, 'x', '10.0.2.1');
  assert.equal(late.ok, false, 'the burned code no longer works');
});

test('an expired code is refused', () => {
  const code = readCode();
  const result = auth.pairDevice(code, 'x', '10.0.0.8', Date.now() + 11 * 60 * 1000);
  assert.equal(result.ok ? null : result.status, 401);
});

test('the write guard: reads open, writes need a device, pairing is open', () => {
  const code = readCode();
  const paired = auth.pairDevice(code, 'web', '10.0.0.9');
  assert.ok(paired.ok);
  if (!paired.ok) return;

  const run = (method: string, p: string, headers: Record<string, string> = {}) => {
    let status = 200;
    let nexted = false;
    const req = { method, path: p, headers, ip: '10.0.0.9' } as never;
    const res = {
      on: () => undefined,
      status(code: number) {
        status = code;
        return this;
      },
      json() {
        return this;
      },
    } as never;
    auth.requireDeviceForWrites(req, res, () => {
      nexted = true;
    });
    return nexted ? 'next' : status;
  };

  assert.equal(run('GET', '/status'), 'next');
  assert.equal(run('POST', '/containers/x/restart'), 401);
  assert.equal(run('POST', '/pair'), 'next');
  assert.equal(run('POST', '/containers/x/restart', { authorization: `Bearer ${paired.token}` }), 'next');
  assert.equal(run('POST', '/containers/x/restart', { cookie: `a=b; guardian_device=${paired.token}` }), 'next');
  assert.equal(run('POST', '/containers/x/restart', { authorization: 'Bearer forged' }), 401);

  process.env.GUARDIAN_CONTROL_AUTH = 'off';
  assert.equal(run('POST', '/containers/x/restart'), 'next', 'escape hatch restores open controls');
});

test('revoking a device stops its token working', () => {
  const paired = auth.pairDevice(readCode(), 'old phone', '10.0.0.10');
  assert.ok(paired.ok);
  if (!paired.ok) return;
  const req = { headers: { authorization: `Bearer ${paired.token}` }, ip: '10.0.0.10' } as never;
  assert.ok(auth.deviceForRequest(req));
  assert.equal(auth.revokeDevice(paired.device.id), true);
  assert.equal(auth.deviceForRequest(req), undefined);
});
