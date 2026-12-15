import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

import {
  redactState,
  redactConfig,
  redactSettings,
  redactIntegrationConfig,
  isSecretKey,
  redactRouterConfig,
} from './redact.js';
import { mergeIntegrationConfig, mergeSettings, sanitizeSettings } from './store.js';
import { DashboardSettings, FullDashboardState, UserConfigStore } from './types.js';

/*
 * A trimmed status payload with the shape the server publishes. Values are
 * placeholders (TEST-NET addresses, dummy keys); only the structure matters.
 */
function sampleState(): FullDashboardState {
  const config: UserConfigStore = {
    settings: {
      defaultHostMode: 'lan',
      lanIp: '192.0.2.10',
      tailscaleIp: '',
      refreshIntervalSec: 15,
      title: 'Guardian Dashboard',
      alertTelegramBotToken: '123456:dummy-bot-token',
      alertTelegramChatId: '42',
      alertWhatsappApiKey: 'dummy-whatsapp-key',
    },
    containers: {
      jellyfin: {
        displayName: 'Jellyfin',
        integration: 'jellyfin',
        integrationConfig: { url: 'http://127.0.0.1:8096', apiKey: 'dummy-jellyfin-key' },
      },
      sonarr: { integration: 'sonarr', integrationConfig: { apiKey: 'dummy-sonarr-key' } },
      adguard: {
        integration: 'adguard',
        integrationConfig: { username: 'admin', password: 'dummy-password', api_key: '' },
      },
      plain: { displayName: 'No integration' },
    },
    customApps: [
      {
        id: 'app_plex',
        name: 'Plex',
        url: 'http://192.0.2.10:32400',
        integration: 'plex',
        integrationConfig: { url: 'http://192.0.2.10:32400', token: 'dummy-plex-token' },
      },
      { id: 'app_plain', name: 'Plain', url: 'http://192.0.2.10:3000' },
    ],
  };

  const container = (name: string) => ({
    id: `${name}-id`,
    name,
    image: `${name}:latest`,
    state: 'running' as const,
    status: 'Up',
    health: 'healthy' as const,
    created: 0,
    ports: [],
    integration: config.containers[name]?.integration,
    integrationConfig: config.containers[name]?.integrationConfig,
  });

  return {
    host: {} as FullDashboardState['host'],
    containers: ['jellyfin', 'sonarr', 'adguard', 'plain'].map(container),
    dockerDf: null,
    probes: [],
    problems: [],
    config,
    history: [],
    sources: { host: 'live', docker: 'live' },
  };
}

/** Every key path in `value` whose name looks like a credential. */
function secretPaths(value: unknown, path = '$'): string[] {
  if (Array.isArray(value)) return value.flatMap((v, i) => secretPaths(v, `${path}[${i}]`));
  if (!value || typeof value !== 'object') return [];
  return Object.entries(value).flatMap(([k, v]) => [
    // The flag list itself names secrets, it does not hold them.
    ...(isSecretKey(k) && k !== 'integrationSecretsSet' ? [`${path}.${k}`] : []),
    ...secretPaths(v, `${path}.${k}`),
  ]);
}

const WRITE_ONLY = ['alertTelegramBotToken', 'alertTelegramChatId', 'alertWhatsappPhone', 'alertWhatsappApiKey'];

test('secret key pattern', () => {
  for (const k of ['apiKey', 'api_key', 'api-key', 'APIKEY', 'token', 'X-Plex-Token', 'password', 'clientSecret']) {
    assert.ok(isSecretKey(k), k);
  }
  for (const k of ['url', 'username', 'host', 'integration']) assert.ok(!isSecretKey(k), k);
});

test('redacted state carries no secret keys and no secret values', () => {
  const state = sampleState();
  const json = JSON.stringify(redactState(state));
  assert.deepEqual(secretPaths(JSON.parse(json)), []);
  assert.ok(!json.includes('dummy-'), 'a secret value leaked');
  for (const key of WRITE_ONLY) assert.ok(!json.includes(key), `${key} leaked`);
});

test('redaction does not mutate internal state', () => {
  const state = sampleState();
  redactState(state);
  assert.equal(state.containers[0].integrationConfig?.apiKey, 'dummy-jellyfin-key');
  assert.equal(state.config.containers.sonarr.integrationConfig?.apiKey, 'dummy-sonarr-key');
  assert.equal(state.config.settings.alertTelegramBotToken, '123456:dummy-bot-token');
});

test('integrationSecretsSet lists only non-empty secret keys', () => {
  const pub = redactState(sampleState());
  const byName = Object.fromEntries(pub.containers.map((c) => [c.name, c]));

  assert.deepEqual(byName.jellyfin.integrationSecretsSet, ['apiKey']);
  assert.deepEqual(byName.jellyfin.integrationConfig, { url: 'http://127.0.0.1:8096' });
  assert.deepEqual(byName.sonarr.integrationSecretsSet, ['apiKey']);
  assert.deepEqual(byName.sonarr.integrationConfig, {});
  // The empty api_key is not "set"; the username is not a secret.
  assert.deepEqual(byName.adguard.integrationSecretsSet, ['password']);
  assert.deepEqual(byName.adguard.integrationConfig, { username: 'admin' });
  assert.equal(byName.plain.integrationSecretsSet, undefined);
  assert.equal('integrationConfig' in byName.plain, false);

  assert.deepEqual(pub.config.containers.jellyfin.integrationSecretsSet, ['apiKey']);
  assert.deepEqual(pub.config.customApps[0].integrationSecretsSet, ['token']);
  assert.deepEqual(pub.config.customApps[0].integrationConfig, { url: 'http://192.0.2.10:32400' });
  assert.equal(pub.config.customApps[1].integrationSecretsSet, undefined);

  assert.deepEqual(redactIntegrationConfig(undefined), {});
});

test('settings flags require both halves of a channel', () => {
  const base = sampleState().config.settings;
  const pub = redactSettings(base);
  assert.equal(pub.alertTelegramConfigured, true);
  // Key without phone is not a usable channel.
  assert.equal(pub.alertWhatsappConfigured, false);
  for (const key of WRITE_ONLY) assert.equal(key in pub, false, key);
  assert.equal(pub.lanIp, '192.0.2.10');

  const both = redactSettings({ ...base, alertWhatsappPhone: '+10000000000' });
  assert.equal(both.alertWhatsappConfigured, true);

  const none = redactSettings({ ...base, alertTelegramBotToken: '  ', alertWhatsappApiKey: undefined });
  assert.equal(none.alertTelegramConfigured, false);
  assert.equal(none.alertWhatsappConfigured, false);
});

test('router entries and unknown config sections lose secret-looking keys', () => {
  const config = {
    ...sampleState().config,
    routers: [{ id: 'r1', host: '192.0.2.1', username: 'root', password: 'dummy-router', hasPassword: true }],
  } as unknown as UserConfigStore;
  const pub = redactConfig(config) as unknown as { routers: Record<string, unknown>[] };
  // Boolean flags such as hasPassword are not credentials and survive.
  assert.deepEqual(pub.routers, [{ id: 'r1', host: '192.0.2.1', username: 'root', hasPassword: true }]);
  assert.deepEqual(redactRouterConfig({ id: 'r1', password: 'x', hasPassword: true }), { id: 'r1', hasPassword: true });
});

test('integrationConfig write merge: absent / "" keep, null clears, value replaces', () => {
  const stored = { url: 'http://old', apiKey: 'dummy-stored' };

  // The whole object absent: nothing changes.
  assert.deepEqual(mergeIntegrationConfig(stored, undefined), stored);
  // Re-saving the redacted form: secret absent, url edited.
  assert.deepEqual(mergeIntegrationConfig(stored, { url: 'http://new' }), {
    url: 'http://new',
    apiKey: 'dummy-stored',
  });
  // Empty string keeps the secret.
  assert.deepEqual(mergeIntegrationConfig(stored, { url: 'http://old', apiKey: '' }), stored);
  // null clears it; an object left empty collapses to undefined.
  assert.deepEqual(mergeIntegrationConfig(stored, { url: 'http://old', apiKey: null }), { url: 'http://old' });
  assert.equal(mergeIntegrationConfig({ apiKey: 'x' }, { apiKey: null }), undefined);
  // A new value replaces.
  assert.deepEqual(mergeIntegrationConfig(stored, { apiKey: 'dummy-new' }), { apiKey: 'dummy-new' });
  // Non-secret keys still follow the incoming object as a whole.
  assert.deepEqual(mergeIntegrationConfig(stored, {}), { apiKey: 'dummy-stored' });
  assert.deepEqual(mergeIntegrationConfig(undefined, { url: 'http://a', token: '' }), { url: 'http://a' });
});

test('settings write merge: absent / "" keep, null clears, value replaces', () => {
  const stored = sampleState().config.settings;
  const apply = (body: Record<string, unknown>): DashboardSettings => {
    const patch = sanitizeSettings(body);
    assert.ok(patch);
    return mergeSettings(stored, patch);
  };

  // Absent: a client re-saving the redacted settings form.
  const resaved = apply({ ...redactSettings(stored), title: 'Renamed' });
  assert.equal(resaved.title, 'Renamed');
  assert.equal(resaved.alertTelegramBotToken, stored.alertTelegramBotToken);
  assert.equal(resaved.alertTelegramChatId, stored.alertTelegramChatId);
  assert.equal(resaved.alertWhatsappApiKey, stored.alertWhatsappApiKey);
  // The redaction flags are not settings and must not be persisted.
  assert.equal('alertTelegramConfigured' in resaved, false);

  // Empty string keeps.
  assert.equal(apply({ alertTelegramBotToken: '' }).alertTelegramBotToken, stored.alertTelegramBotToken);
  // null clears.
  const cleared = apply({ alertTelegramBotToken: null, alertTelegramChatId: null });
  assert.equal('alertTelegramBotToken' in cleared, false);
  assert.equal('alertTelegramChatId' in cleared, false);
  assert.equal(cleared.alertWhatsappApiKey, stored.alertWhatsappApiKey);
  // A value replaces.
  assert.equal(apply({ alertWhatsappPhone: '+10000000000' }).alertWhatsappPhone, '+10000000000');
});

/*
 * Optional: point GUARDIAN_STATUS_FIXTURE at a captured /api/status payload to
 * check a real one. It is not committed, since it would describe a real host.
 */
const fixturePath = process.env.GUARDIAN_STATUS_FIXTURE;
test('captured status fixture redacts cleanly', { skip: !fixturePath && 'GUARDIAN_STATUS_FIXTURE not set' }, () => {
  const state = JSON.parse(fs.readFileSync(fixturePath!, 'utf-8')) as FullDashboardState;
  const before = state.containers.filter((c) => c.integrationConfig?.apiKey).map((c) => c.name);
  assert.ok(before.length > 0, 'fixture has no apiKey to redact');

  const pub = redactState(state);
  assert.deepEqual(secretPaths(pub), []);
  assert.ok(!JSON.stringify(pub).includes('"apiKey":'), 'an apiKey value leaked');
  for (const c of pub.containers) {
    if (before.includes(c.name)) assert.ok(c.integrationSecretsSet?.includes('apiKey'), c.name);
  }

  // The per-container override map in config carries the same keys.
  const overrides = Object.entries(state.config.containers).filter(([, o]) => o.integrationConfig?.apiKey);
  assert.ok(overrides.length > 0, 'fixture has no override apiKey to redact');
  for (const [name] of overrides) {
    assert.equal(pub.config.containers[name].integrationConfig?.apiKey, undefined, name);
    assert.ok(pub.config.containers[name].integrationSecretsSet?.includes('apiKey'), name);
  }

  // Zero "apiKey" anywhere in the serialised output once the flag lists,
  // which name secrets without holding them, are set aside.
  const withoutFlags = JSON.stringify(pub, (k, v) => (k === 'integrationSecretsSet' ? undefined : v));
  assert.equal(withoutFlags.match(/apiKey/gi)?.length ?? 0, 0);
});
