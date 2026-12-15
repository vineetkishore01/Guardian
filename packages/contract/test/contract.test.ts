import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import {
  FullDashboardState,
  HistorySeries,
  HistorySeriesResponse,
  ContainerItem,
  UserConfigStore,
  DashboardSettings,
  ApiError,
  Meta,
  SECRET_KEY_PATTERN,
} from '../src/index.js';
import { serializeOpenApiDocument } from '../src/openapi.js';
import { deepStrict } from './strict.js';

/*
 * Fixtures are real payloads from a reference server, scrubbed of secrets,
 * addresses, MACs and SSIDs. status.json already follows the Phase 1a
 * redaction contract: secret integrationConfig keys are absent and their names
 * are listed in integrationSecretsSet.
 */
const fixture = (name: string): unknown =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`./fixtures/${name}`, import.meta.url)), 'utf8'));

function strictParse(schema: Parameters<typeof deepStrict>[0], data: unknown): void {
  const result = deepStrict(schema).safeParse(data);
  if (!result.success) {
    const issues = result.error.issues
      .slice(0, 20)
      .map((i) => `  ${i.path.join('.')}: ${i.message}`)
      .join('\n');
    assert.fail(`fixture does not match schema:\n${issues}`);
  }
}

test('GET /status fixture matches FullDashboardState exactly', () => {
  strictParse(FullDashboardState, fixture('status.json'));
});

test('GET /history/:metric fixture matches HistorySeriesResponse exactly', () => {
  strictParse(HistorySeriesResponse, fixture('history-cpu.json'));
});

test('the series part of the history fixture matches HistorySeries exactly', () => {
  const { coverage: _coverage, ...series } = fixture('history-cpu.json') as Record<string, unknown>;
  strictParse(HistorySeries, series);
});

test('deep strict parsing rejects undeclared fields', () => {
  const state = structuredClone(fixture('status.json')) as { host: { cpu: Record<string, unknown> } };
  state.host.cpu.surprise = 1;
  assert.equal(deepStrict(FullDashboardState).safeParse(state).success, false);
});

test('a secret key in integrationConfig is rejected', () => {
  const base = (fixture('status.json') as { containers: unknown[] }).containers[0] as object;
  const leaked = { ...base, integrationConfig: { url: 'http://example.invalid', apiKey: 'x' } };
  assert.equal(ContainerItem.safeParse(leaked).success, false);
  assert.ok(SECRET_KEY_PATTERN.test('api_key') && SECRET_KEY_PATTERN.test('Password'));
});

test('public settings never carry alert credentials', () => {
  const keys = Object.keys(DashboardSettings.shape);
  for (const secret of ['alertTelegramBotToken', 'alertTelegramChatId', 'alertWhatsappPhone', 'alertWhatsappApiKey']) {
    assert.ok(!keys.includes(secret), `${secret} must not be in DashboardSettings`);
  }
  const settings = (fixture('status.json') as { config: { settings: object } }).config.settings;
  assert.equal(
    DashboardSettings.strict().safeParse({ ...settings, alertTelegramBotToken: 'x' }).success,
    false
  );
  assert.ok(UserConfigStore.safeParse((fixture('status.json') as { config: unknown }).config).success);
});

test('ApiError and Meta accept their documented shapes', () => {
  assert.ok(ApiError.safeParse({ error: { code: 'not_found', message: 'Not found' } }).success);
  assert.ok(
    Meta.safeParse({
      version: '2.0.0',
      apiLevel: 1,
      instanceId: 'abc',
      hostname: 'host',
      capabilities: {
        docker: true, smart: true, gpu: false, routers: true,
        power: false, speedtest: true, reclaim: false, controlAuth: false,
      },
      sources: { host: 'live', docker: 'live' },
    }).success
  );
});

test('openapi.json is up to date (run `npm run generate -w @guardian/contract`)', () => {
  const onDisk = readFileSync(fileURLToPath(new URL('../openapi.json', import.meta.url)), 'utf8');
  assert.equal(onDisk, serializeOpenApiDocument());
});

/** The only exceptions to "GETs open, writes secured". Adding one is a security decision. */
const SECURED_READS = new Set(['/api/v1/devices']);
const OPEN_WRITES = new Set(['post /api/v1/pair', 'post /api/v1/pair/new-code']);

test('openapi.json: every route under /api/v1, mutations secured, GETs open', () => {
  const doc = JSON.parse(serializeOpenApiDocument()) as {
    openapi: string;
    paths: Record<string, Record<string, { security?: unknown[]; operationId?: string }>>;
  };
  assert.equal(doc.openapi, '3.1.0');
  const ids = new Set<string>();
  for (const [path, ops] of Object.entries(doc.paths)) {
    assert.ok(path.startsWith('/api/v1/'), path);
    for (const [method, op] of Object.entries(ops)) {
      assert.ok(op.operationId && !ids.has(op.operationId), `operationId for ${method} ${path}`);
      ids.add(op.operationId);
      const secured =
        method === 'get' ? SECURED_READS.has(path) : !OPEN_WRITES.has(`${method} ${path}`);
      if (secured) assert.deepEqual(op.security, [{ deviceToken: [] }], `${method} ${path} must be secured`);
      else assert.equal(op.security, undefined, `${method} ${path} must be open`);
    }
  }
  for (const required of [
    '/api/v1/meta', '/api/v1/status', '/api/v1/live', '/api/v1/health', '/api/v1/config',
    '/api/v1/config/settings', '/api/v1/containers/{id}/logs', '/api/v1/containers/{id}/update',
    '/api/v1/containers/{name}/custom', '/api/v1/custom-apps/{id}', '/api/v1/docker/prune',
    '/api/v1/history/{metric}', '/api/v1/history', '/api/v1/logs', '/api/v1/processes',
    '/api/v1/disks/smart/refresh', '/api/v1/speedtest/progress', '/api/v1/network/wan/refresh',
    '/api/v1/power/{action}', '/api/v1/routers/probe', '/api/v1/routers/{id}', '/api/v1/router',
    '/api/v1/session', '/api/v1/pair', '/api/v1/pairing-code', '/api/v1/devices', '/api/v1/devices/{id}',
  ]) {
    assert.ok(doc.paths[required], `missing ${required}`);
  }
});
