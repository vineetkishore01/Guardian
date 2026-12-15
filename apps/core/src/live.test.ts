import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Response } from 'express';

import { LiveHub, parseTopics, trimContainer, sseEvent } from './live.js';
import { deriveGlance, annotateContainers } from './derive/glance.js';
import type { FullDashboardState, LiveContainers, LiveSummary } from './types.js';

/** The scrubbed serverx capture the contract tests use: 42 real containers. */
const FIXTURE = fileURLToPath(new URL('../../../packages/contract/test/fixtures/status.json', import.meta.url));

function loadState(): FullDashboardState {
  const state = JSON.parse(fs.readFileSync(FIXTURE, 'utf8')) as FullDashboardState;
  state.containers = annotateContainers(state.containers);
  state.glance = deriveGlance(state);
  return state;
}

/** Collects what the hub writes to one fake client, parsed back into events. */
function fakeClient() {
  const chunks: string[] = [];
  const res = {} as Response;
  const events = () =>
    chunks
      .join('')
      .split('\n\n')
      .filter((e) => e.includes('data: '))
      .map((e) => ({
        id: /^id: (\d+)$/m.exec(e)?.[1],
        event: /^event: (\w+)$/m.exec(e)?.[1] ?? 'message',
        data: JSON.parse(e.slice(e.indexOf('data: ') + 6)),
      }));
  return { res, chunks, events };
}

function hubWith(client: ReturnType<typeof fakeClient>) {
  return new LiveHub((res, chunk) => {
    if (res === client.res) client.chunks.push(chunk);
  });
}

test('topics: unknown names are ignored; none means legacy full frames', () => {
  assert.deepEqual([...parseTopics('summary, containers,bogus')], ['summary', 'containers']);
  assert.equal(parseTopics(undefined).size, 0);
});

test('lists carry a trimmed lastHealthCheck instead of the healthcheck log', () => {
  const long = 'x'.repeat(500);
  const trimmed = trimContainer({
    healthLog: [
      { start: 1, exitCode: 0, output: 'ok' },
      { start: 2, exitCode: 1, output: `  ${long}\n` },
    ],
  } as never);
  assert.equal('healthLog' in trimmed, false);
  assert.equal(trimmed.lastHealthCheck?.start, 2);
  assert.equal(trimmed.lastHealthCheck?.exitCode, 1);
  assert.equal(trimmed.lastHealthCheck?.output.length, 120);
});

test('summary is small and complete', () => {
  const client = fakeClient();
  const hub = hubWith(client);
  hub.attach(client.res, parseTopics('summary'), loadState());
  const [first] = client.events();
  const summary = first.data as LiveSummary;
  assert.equal(first.event, 'summary');
  assert.equal(first.id, String(summary.seq));
  assert.ok(summary.glance.verdict.text.length > 0);
  assert.ok(summary.problems.length <= 8);
  assert.equal(summary.problemCount, loadState().problems?.length);
  assert.ok(JSON.stringify(summary).length < 3 * 1024, `summary is ${JSON.stringify(summary).length} bytes`);
});

test('containers: snapshot on connect, then chained diffs with upserts and removals', () => {
  const client = fakeClient();
  const hub = hubWith(client);
  const s1 = loadState();
  hub.attach(client.res, parseTopics('containers'), s1);

  // Tick 2: one container changes, one disappears.
  const s2 = loadState();
  s2.containers[0] = { ...s2.containers[0], cpuPercent: 99.5 };
  const gone = s2.containers.pop()!;
  hub.publish(s2);

  // Tick 3: nothing changes.
  hub.publish(loadState() === s2 ? s2 : { ...s2 });

  const [snap, diff, quiet] = client.events().map((e) => e.data as LiveContainers);
  assert.equal(snap.kind, 'snapshot');
  assert.equal(snap.kind === 'snapshot' && snap.containers.length, 42);
  assert.ok(snap.kind === 'snapshot' && snap.containers.every((c) => !('healthLog' in c)));

  assert.equal(diff.kind, 'diff');
  if (diff.kind !== 'diff') return;
  assert.equal(diff.baseSeq, snap.seq);
  assert.deepEqual(diff.upserts.map((c) => c.id), [s2.containers[0].id]);
  assert.deepEqual(diff.removed, [gone.id]);

  assert.equal(quiet.kind, 'diff');
  if (quiet.kind !== 'diff') return;
  assert.equal(quiet.baseSeq, diff.seq, 'each diff names the seq it applies to');
  assert.equal(quiet.upserts.length, 0);
  assert.equal(quiet.removed.length, 0);
  assert.equal(quiet.customApps, undefined, 'unchanged side lists are omitted');
});

test('a late joiner gets a snapshot of the newest sample, and existing clients get the diff first', () => {
  const early = fakeClient();
  const late = fakeClient();
  const hub = new LiveHub((res, chunk) => {
    if (res === early.res) early.chunks.push(chunk);
    if (res === late.res) late.chunks.push(chunk);
  });
  hub.attach(early.res, parseTopics('containers'), loadState());

  // A new sample arrives while nobody published it (no tick ran yet).
  const newer = loadState();
  newer.containers[1] = { ...newer.containers[1], state: 'exited', exitCode: 1 };
  hub.attach(late.res, parseTopics('containers'), newer);

  const earlyEvents = early.events().map((e) => e.data as LiveContainers);
  assert.equal(earlyEvents.length, 2, 'the early client saw the change as a diff');
  assert.equal(earlyEvents[1].kind, 'diff');

  const [lateSnap] = late.events().map((e) => e.data as LiveContainers);
  assert.equal(lateSnap.kind, 'snapshot');
  assert.equal(lateSnap.seq, earlyEvents[1].seq, 'both clients now agree on the same seq');
});

test('storage is sent on connect, then only on a meaningful change', () => {
  const client = fakeClient();
  const hub = hubWith(client);
  const base = loadState();
  hub.attach(client.res, parseTopics('storage'), base);

  // A few bytes of drift: not sent (within the minute).
  const drift = loadState();
  drift.host.disks[0] = { ...drift.host.disks[0], usedBytes: drift.host.disks[0].usedBytes + 4096 };
  hub.publish(drift);

  // A whole percent: sent.
  const jump = loadState();
  jump.host.disks[0] = { ...jump.host.disks[0], usedPercent: jump.host.disks[0].usedPercent + 2 };
  hub.publish(jump);

  const names = client.events().map((e) => e.event);
  assert.deepEqual(names, ['storage', 'storage']);
});

test('legacy clients (no topics) still get whole-state frames, without secrets or health logs', () => {
  const client = fakeClient();
  const hub = hubWith(client);
  hub.attach(client.res, new Set(), loadState());
  const [frame] = client.events();
  assert.equal(frame.event, 'message');
  const state = frame.data as FullDashboardState;
  assert.equal(state.containers.length, 42);
  assert.ok(state.containers.every((c) => !('healthLog' in c)));
});

test('sseEvent formats id, event and data', () => {
  assert.equal(sseEvent('summary', { a: 1 }, 7), 'id: 7\nevent: summary\ndata: {"a":1}\n\n');
  assert.equal(sseEvent(null, 1), 'data: 1\n\n');
});
