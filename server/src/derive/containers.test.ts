import { test } from 'node:test';
import assert from 'node:assert/strict';
import { ContainerItem } from '../types.js';
import { containerIssues, containerSeverity, RESTART_LOOP_THRESHOLD } from './containers.js';

const GiB = 1024 ** 3;

function container(overrides: Partial<ContainerItem> = {}): ContainerItem {
  return {
    id: 'abc123',
    name: 'app',
    image: 'example/app:latest',
    state: 'running',
    status: 'Up 2 hours',
    health: 'none',
    created: 0,
    ports: [],
    ...overrides,
  };
}

test('a healthy running container has no issues and is ok', () => {
  assert.deepEqual(containerIssues(container()), []);
  assert.equal(containerSeverity(container()), 'ok');
});

test('a restart loop on a running container is warn, on a stopped one crit', () => {
  const running = container({ restartCount: RESTART_LOOP_THRESHOLD });
  assert.deepEqual(containerIssues(running), [
    {
      severity: 'warn',
      label: '3 restarts',
      detail: 'Restarted 3 times. A container that keeps restarting still reports "running" in between.',
    },
  ]);
  assert.equal(containerSeverity(running), 'warn');

  assert.equal(containerSeverity(container({ state: 'exited', restartCount: 5 })), 'crit');
  assert.equal(containerSeverity(container({ restartCount: RESTART_LOOP_THRESHOLD - 1 })), 'ok');
});

test('a non-zero exit is warn and prefers the daemon error string', () => {
  const crashed = container({ state: 'exited', exitCode: 137 });
  assert.deepEqual(containerIssues(crashed), [
    { severity: 'warn', label: 'Exit 137', detail: 'Container exited with code 137.' },
  ]);
  const withError = container({ state: 'exited', exitCode: 1, stateError: 'boom' });
  assert.equal(containerIssues(withError)[0].detail, 'boom');
  assert.equal(containerSeverity(container({ state: 'exited', exitCode: 0 })), 'ok');
});

test('memory share only counts against an explicit limit', () => {
  const nearLimit = { memoryBytes: 0.95 * GiB, memoryLimitBytes: GiB };
  assert.deepEqual(containerIssues(container({ ...nearLimit, memoryLimitIsExplicit: false })), []);
  assert.deepEqual(containerIssues(container(nearLimit)), []);
  const issues = containerIssues(container({ ...nearLimit, memoryLimitIsExplicit: true }));
  assert.equal(issues.length, 1);
  assert.equal(issues[0].severity, 'warn');
  assert.equal(issues[0].label, '95% of limit');
  assert.deepEqual(
    containerIssues(container({ memoryBytes: 0.5 * GiB, memoryLimitBytes: GiB, memoryLimitIsExplicit: true })),
    []
  );
});

test('throttling wins over the % of CPU cap branch', () => {
  const throttled = containerIssues(container({ cpuThrottlingNow: true, cpuLimitCores: 2, cpuPercentOfLimit: 99 }));
  assert.deepEqual(throttled, [
    {
      severity: 'warn',
      label: 'CPU throttled',
      detail: 'Held at its 2 CPU limit by the kernel. Raise the cap or reduce its work.',
    },
  ]);
  assert.equal(
    containerIssues(container({ cpuThrottlingNow: true }))[0].detail,
    'The kernel is throttling this container against its CPU quota.'
  );

  const nearCap = containerIssues(container({ cpuLimitCores: 1.5, cpuPercentOfLimit: 92.4 }));
  assert.deepEqual(nearCap, [
    {
      severity: 'warn',
      label: '92% of CPU cap',
      detail: 'Using 92% of its 1.5 CPU allowance — close to being throttled.',
    },
  ]);
  assert.deepEqual(containerIssues(container({ cpuLimitCores: 1, cpuPercentOfLimit: 89 })), []);
});

test('unhealthy, OOM, restarting and dead are crit, and crit outranks warn', () => {
  const unhealthy = container({ health: 'unhealthy', healthLog: [{ start: 0, exitCode: 1, output: 'timeout' }] });
  assert.equal(containerIssues(unhealthy)[0].detail, 'Healthcheck failing: timeout');
  assert.equal(containerSeverity(unhealthy), 'crit');
  assert.equal(containerSeverity(container({ oomKilled: true, state: 'exited', exitCode: 137 })), 'crit');
  assert.equal(containerSeverity(container({ state: 'restarting' })), 'crit');
  assert.equal(containerSeverity(container({ state: 'dead' })), 'crit');
  assert.equal(containerSeverity(container({ cpuThrottlingNow: true, health: 'unhealthy' })), 'crit');
});
