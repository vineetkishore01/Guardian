import { test } from 'node:test';
import assert from 'node:assert/strict';
import { matchesGlob, containerAlertState, applyAlertMutes, activeProblems } from './alerts.js';
import type { ContainerItem, Problem } from '../types.js';

test('globs: * wildcard, case-insensitive, otherwise literal', () => {
  assert.ok(matchesGlob('cms-pr123', 'cms-pr*'));
  assert.ok(matchesGlob('CMS-PR9', 'cms-pr*'));
  assert.ok(!matchesGlob('cms-prod', 'cms-pr?'), '? is literal, not a wildcard');
  assert.ok(!matchesGlob('xcms-pr1', 'cms-pr*'), 'anchored at the start');
  assert.ok(matchesGlob('a.b', 'a.b'));
  assert.ok(!matchesGlob('axb', 'a.b'), '. is literal');
  assert.ok(!matchesGlob('anything', ''), 'an empty pattern matches nothing');
});

test('alert state: label, override, snooze, ephemeral, in that order', () => {
  const now = 1_000_000;
  const settings = { ephemeralProjectPatterns: ['cms-pr*'] };
  assert.deepEqual(containerAlertState({ alertsLabelOff: true }, { alertsOff: true }, settings, now), {
    muted: true,
    reason: 'label',
  });
  assert.deepEqual(containerAlertState({}, { alertsOff: true }, settings, now), { muted: true, reason: 'override' });
  assert.deepEqual(containerAlertState({}, { mutedUntil: now + 5 }, settings, now), {
    muted: true,
    reason: 'snooze',
    until: now + 5,
  });
  assert.deepEqual(containerAlertState({}, { mutedUntil: now - 5 }, settings, now), { muted: false }, 'an ended snooze');
  assert.deepEqual(containerAlertState({ composeProject: 'cms-pr42' }, undefined, settings, now), {
    muted: true,
    reason: 'ephemeral',
  });
  assert.deepEqual(containerAlertState({ composeProject: 'media' }, undefined, settings, now), { muted: false });
});

test('problems about muted containers are marked muted and leave the active list', () => {
  const containers = [
    { name: 'pr-proxy', alerts: { muted: true, reason: 'ephemeral' } },
    { name: 'jellyfin', alerts: { muted: false } },
  ] as ContainerItem[];
  const problems: Problem[] = [
    { id: 'logs:pr-proxy', severity: 'warn', scope: 'container', label: 'x', detail: 'x', container: 'pr-proxy' },
    { id: 'container:jellyfin:dead', severity: 'crit', scope: 'container', label: 'y', detail: 'y', container: 'jellyfin' },
    { id: 'host:cpu', severity: 'warn', scope: 'host', label: 'z', detail: 'z' },
  ];
  const marked = applyAlertMutes(problems, containers);
  assert.equal(marked[0].muted, true);
  assert.equal(marked[1].muted, undefined);
  assert.deepEqual(
    activeProblems(marked).map((p) => p.id),
    ['container:jellyfin:dead', 'host:cpu']
  );
});
