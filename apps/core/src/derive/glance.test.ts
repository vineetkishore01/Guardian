import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { ContainerItem, DiskMount, FullDashboardState, HostTelemetry, PhysicalDisk, Problem } from '../types.js';
import { containerIssues, containerSeverity } from './containers.js';
import {
  annotateContainers,
  breakdownMemory,
  buildVerdict,
  deriveGlance,
  glanceVolumes,
  hottestDrive,
  isPruneWorthwhile,
  loadSeverity,
  packageTemp,
  PRUNE_THRESHOLD_BYTES,
  summarizeFleet,
  summarizeStorage,
  syntheticSourcesOf,
} from './glance.js';

const GiB = 1024 ** 3;

/* ------------------------------- fixtures -------------------------------- */

function disk(overrides: Partial<DiskMount> = {}): DiskMount {
  return {
    mountPoint: '/',
    label: 'root',
    device: '/dev/sda1',
    fsType: 'ext4',
    totalBytes: 100 * GiB,
    usedBytes: 40 * GiB,
    freeBytes: 60 * GiB,
    usedPercent: 40,
    isCritical: false,
    isWarning: false,
    ...overrides,
  };
}

function container(overrides: Partial<ContainerItem> = {}): ContainerItem {
  return {
    id: 'abc',
    name: 'app',
    image: 'example/app',
    state: 'running',
    status: 'Up',
    health: 'none',
    created: 0,
    ports: [],
    ...overrides,
  };
}

function physical(overrides: Partial<PhysicalDisk> = {}): PhysicalDisk {
  return {
    device: '/dev/nvme0n1',
    name: 'nvme0n1',
    model: 'Example NVMe 1TB',
    protocol: 'nvme',
    mediaType: 'nvme',
    rotational: false,
    sizeBytes: 1000 * GiB,
    health: 'passed',
    ...overrides,
  } as PhysicalDisk;
}

function host(overrides: Partial<HostTelemetry> = {}): HostTelemetry {
  return {
    hostname: 'testhost',
    os: 'Linux',
    kernel: '6.0',
    uptimeSeconds: 100,
    uptimeFormatted: '1m',
    cpu: { usagePercent: 5, cores: [1, 2, 3, 4], model: 'cpu', loadAvg: [0.5, 0.4, 0.3], iowaitPercent: 0, stealPercent: 0 },
    memory: {
      totalBytes: 16 * GiB,
      usedBytes: 6 * GiB,
      freeBytes: 2 * GiB,
      availableBytes: 10 * GiB,
      buffersBytes: 0,
      cachedBytes: 0,
      usedPercent: 37.5,
      swapTotalBytes: 0,
      swapUsedBytes: 0,
      swapPercent: 0,
    },
    disks: [disk()],
    thermals: [],
    ...overrides,
  } as HostTelemetry;
}

function problem(id: string, severity: 'warn' | 'crit', label = id): Problem {
  return { id, severity, scope: 'host', label, detail: `${label} detail.` };
}

const baseInput = { host: host(), containers: [container()], disks: [disk()], syntheticSources: [] as string[] };

/* -------------------------------- verdict -------------------------------- */

test('nothing connected yields Connecting', () => {
  const v = buildVerdict({ disks: [], syntheticSources: [] });
  assert.equal(v.lead, 'Connecting');
  assert.equal(v.text, 'Connecting…');
  assert.equal(v.level, 'ok');
});

test('synthetic sources yield the Sample data verdict, even with problems', () => {
  const v = buildVerdict({ ...baseInput, problems: [problem('x', 'crit')], syntheticSources: ['host', 'Docker'] });
  assert.equal(v.level, 'sample');
  assert.equal(v.lead, 'Sample data');
  assert.equal(
    v.text,
    'Sample data: Guardian could not reach the real host / Docker source, so figures shown are placeholders.'
  );
  assert.deepEqual(syntheticSourcesOf({ sources: { host: 'synthetic', docker: 'live' } }), ['host']);
});

test('crit faults are named before warn faults', () => {
  const v = buildVerdict({ ...baseInput, problems: [problem('a', 'warn', 'A'), problem('b', 'crit', 'B')] });
  assert.equal(v.level, 'crit');
  assert.equal(v.text, 'Critical: B, A.');
});

test('warn-only faults read Attention required', () => {
  const v = buildVerdict({ ...baseInput, problems: [problem('a', 'warn', 'A')] });
  assert.equal(v.level, 'warn');
  assert.equal(v.text, 'Attention required: A.');
});

test('faults beyond three become "+N more", followed by housekeeping', () => {
  const problems = ['A', 'B', 'C', 'D', 'E'].map((l) => problem(l, 'warn', l));
  const v = buildVerdict({
    ...baseInput,
    host: host({ rebootRequired: true }),
    problems,
    dockerDf: { danglingBytes: 2 * GiB } as never,
  });
  assert.equal(v.body, 'A, B, C, +2 more, reboot required, 2 GB prune available.');
});

test('the host temperature fault uses its detail, not the bare reading', () => {
  const p: Problem = { id: 'host:temp', severity: 'warn', scope: 'host', label: '74°C', detail: 'CPU package at 74°C.' };
  assert.equal(buildVerdict({ ...baseInput, problems: [p] }).body, 'CPU package at 74°C.');
});

test('a healthy host says what healthy is made of', () => {
  const v = buildVerdict({
    ...baseInput,
    host: host({ physicalDisks: [physical({ tempC: 41 }), physical({ name: 'sdb', protocol: 'sata', mediaType: 'hdd', rotational: true, tempC: 35 })] }),
  });
  assert.equal(v.level, 'ok');
  assert.equal(v.text, 'All systems nominal: 1 container running, CPU load 0.50 on 4 cores, NVMe storage at 41°C with 60 GB headroom. No action required.');

  const noDrives = buildVerdict({ ...baseInput, dockerDf: { danglingBytes: PRUNE_THRESHOLD_BYTES } as never });
  assert.equal(noDrives.body, '1 container running, CPU load 0.50 on 4 cores, 60 GB storage headroom. Housekeeping: 512 MB prune available.');
});

/* ------------------------------- summaries ------------------------------- */

test('summarizeStorage counts each device once and reports the tightest mount', () => {
  const s = summarizeStorage([
    disk({ mountPoint: '/', device: '/dev/sda1', usedPercent: 40 }),
    // Bind mount of the same device: must not double the capacity.
    disk({ mountPoint: '/srv', device: '/dev/sda1', usedPercent: 40 }),
    disk({ mountPoint: '/mnt/data', device: '/dev/sdb1', totalBytes: 200 * GiB, usedBytes: 180 * GiB, freeBytes: 20 * GiB, usedPercent: 90 }),
  ]);
  assert.deepEqual(s, {
    usedPercent: (220 / 300) * 100,
    usedBytes: 220 * GiB,
    totalBytes: 300 * GiB,
    freeBytes: 80 * GiB,
    tightestMount: '/mnt/data',
    tightestPercent: 90,
    volumeCount: 2,
  });
  assert.equal(summarizeStorage([]), null);
});

test('glanceVolumes drops boot and EFI partitions', () => {
  const kept = glanceVolumes([
    disk({ mountPoint: '/boot', label: 'x' }),
    disk({ mountPoint: '/boot/efi', label: 'x' }),
    disk({ mountPoint: '/efi', label: 'x' }),
    disk({ mountPoint: '/mnt/esp', label: 'EFI' }),
    disk({ mountPoint: '/bootstrap', label: 'x' }),
    disk({ mountPoint: '/', label: 'root' }),
  ]);
  assert.deepEqual(kept.map((d) => d.mountPoint), ['/bootstrap', '/']);
});

test('summarizeFleet ignores hidden containers and keeps crashed ones in view', () => {
  const fleet = summarizeFleet([
    container(),
    container({ state: 'exited', exitCode: 0 }),
    container({ state: 'exited', exitCode: 1 }),
    container({ state: 'restarting' }),
    container({ health: 'unhealthy' }),
    container({ state: 'exited', hidden: true, exitCode: 2 }),
  ]);
  assert.deepEqual(fleet, { total: 5, running: 2, stopped: 1, unhealthy: 1, restarting: 1, flagged: 3 });
});

test('annotateContainers attaches issues, severity and quietlyStopped', () => {
  const [ok, crashed, quiet] = annotateContainers([
    container(),
    container({ state: 'exited', exitCode: 1 }),
    container({ state: 'created' }),
  ]);
  assert.deepEqual(ok.issues, []);
  assert.equal(ok.severity, 'ok');
  assert.equal(ok.quietlyStopped, false);
  assert.equal(crashed.severity, 'warn');
  assert.equal(crashed.quietlyStopped, false);
  assert.equal(quiet.quietlyStopped, true);
});

test('breakdownMemory degrades to used-vs-free without anon figures', () => {
  const m = host().memory;
  assert.deepEqual(breakdownMemory(m), {
    appBytes: 6 * GiB,
    cacheBytes: 0,
    freeBytes: 2 * GiB,
    otherBytes: 8 * GiB,
    totalBytes: 16 * GiB,
    detailed: false,
  });
  assert.deepEqual(
    breakdownMemory({ ...m, activeAnonBytes: 3 * GiB, inactiveAnonBytes: 1 * GiB, pageCacheBytes: 9 * GiB }),
    { appBytes: 4 * GiB, cacheBytes: 9 * GiB, freeBytes: 2 * GiB, otherBytes: 1 * GiB, totalBytes: 16 * GiB, detailed: true }
  );
});

test('compute helpers', () => {
  assert.equal(loadSeverity(1, 0), 'ok');
  assert.equal(loadSeverity(3.5, 4), 'ok');
  assert.equal(loadSeverity(3.6, 4), 'warn');
  assert.equal(loadSeverity(6, 4), 'crit');
  assert.equal(packageTemp(host({ packageTempC: 50 })), 50);
  assert.equal(
    packageTemp(host({ thermals: [{ name: 'a', label: 'acpitz', tempC: 30, isCritical: false }, { name: 'b', label: 'Tctl', tempC: 60, isCritical: false }] })),
    60
  );
  assert.equal(packageTemp(host()), undefined);
  assert.equal(hottestDrive([physical(), physical({ tempC: 40 }), physical({ tempC: 50 })])?.tempC, 50);
  assert.equal(hottestDrive([]), null);
  assert.equal(isPruneWorthwhile(null), false);
  assert.equal(isPruneWorthwhile({ danglingBytes: PRUNE_THRESHOLD_BYTES - 1 } as never), false);
});

test('deriveGlance assembles every block from one snapshot', () => {
  const state = {
    host: host({
      disks: [disk(), disk({ mountPoint: '/boot', device: '/dev/sda0', usedPercent: 99 })],
      physicalDisks: [physical({ tempC: 44 })],
      packageTempC: 55,
      rebootRequired: true,
    }),
    containers: [container()],
    dockerDf: null,
    probes: [],
    problems: [],
    config: {} as never,
    history: [],
    sources: { host: 'live', docker: 'live' },
  } as FullDashboardState;
  const g = deriveGlance(state);
  assert.equal(g.storage?.tightestMount, '/');
  assert.equal(g.storage?.volumeCount, 1);
  assert.deepEqual(g.load, { load1: 0.5, threads: 4, perThread: 0.125, severity: 'ok' });
  assert.equal(g.cpuTempC, 55);
  assert.deepEqual(g.hottestDrive, { name: 'nvme0n1', model: 'Example NVMe 1TB', tempC: 44 });
  assert.equal(g.rebootRequired, true);
  assert.equal(g.pruneWorthwhile, false);
  assert.equal(g.verdict.body, '1 container running, CPU load 0.50 on 4 cores, NVMe storage at 44°C with 60 GB headroom. Housekeeping: reboot required.');
});
