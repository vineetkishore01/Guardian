import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Response } from 'express';

/*
 * Core checks its own output against @guardian/contract. The parity check in
 * the contract package proves the *types* agree; this proves the bytes Core
 * actually emits parse under the strict schemas, so an undeclared field or a
 * missed redaction fails here before a client sees it.
 */
import * as C from '@guardian/contract';
import { deepStrict } from '@guardian/contract/test/strict';
import { LiveHub, parseTopics, trimState } from './live.js';
import { redactState } from './redact.js';
import { deriveGlance, annotateContainers } from './derive/glance.js';
import type { FullDashboardState } from './types.js';

const FIXTURE = fileURLToPath(new URL('../../../packages/contract/test/fixtures/status.json', import.meta.url));

function loadState(): FullDashboardState {
  const state = JSON.parse(fs.readFileSync(FIXTURE, 'utf8')) as FullDashboardState;
  state.containers = annotateContainers(state.containers);
  state.glance = deriveGlance(state);
  return state;
}

function parse(schema: C.z.ZodType, value: unknown, what: string): void {
  const result = deepStrict(schema).safeParse(value);
  assert.ok(result.success, `${what}: ${result.success ? '' : JSON.stringify(result.error.issues.slice(0, 3))}`);
}

test('GET /status (trimmed, redacted) parses as FullDashboardState', () => {
  parse(C.FullDashboardState, trimState(redactState(loadState())), '/status');
});

test('every live topic payload parses under its schema', () => {
  const chunks: string[] = [];
  const res = {} as Response;
  const hub = new LiveHub((_r, chunk) => chunks.push(chunk));
  hub.attach(res, parseTopics('summary,problems,containers,host,storage,network,routers'), loadState());
  const next = loadState();
  next.containers[0] = { ...next.containers[0], cpuPercent: 12.5 };
  hub.publish(next);

  const schemas: Record<string, C.z.ZodType> = {
    summary: C.LiveSummary,
    problems: C.LiveProblems,
    containers: C.LiveContainers,
    host: C.LiveHost,
    storage: C.LiveStorage,
    network: C.LiveNetwork,
    routers: C.LiveRouters,
  };
  const seen = new Set<string>();
  for (const raw of chunks.join('').split('\n\n').filter((e) => e.includes('data: '))) {
    const event = /^event: (\w+)$/m.exec(raw)?.[1];
    assert.ok(event && schemas[event], `unexpected event ${event}`);
    parse(schemas[event], JSON.parse(raw.slice(raw.indexOf('data: ') + 6)), event);
    seen.add(event);
  }
  assert.deepEqual([...seen].sort(), Object.keys(schemas).sort());
});

test('GET /summary parses as LiveSummary', () => {
  const hub = new LiveHub(() => undefined);
  parse(C.LiveSummary, hub.summaryFor(loadState()), '/summary');
});

test('GET /meta reports the contract API level', async () => {
  const { API_LEVEL } = await import('./meta.js');
  assert.equal(API_LEVEL, C.API_LEVEL);
});
