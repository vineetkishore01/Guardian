/**
 * Writes the iOS app's preview fixture: every live topic as Core emits it,
 * built from the scrubbed serverx capture in packages/contract/test/fixtures.
 *
 *   npx tsx scripts/preview-fixture.ts
 */
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Response } from 'express';
import { LiveHub, parseTopics } from '../src/live.js';
import { deriveGlance, annotateContainers } from '../src/derive/glance.js';
import type { FullDashboardState } from '../src/types.js';

const source = fileURLToPath(new URL('../../../packages/contract/test/fixtures/status.json', import.meta.url));
const target = fileURLToPath(new URL('../../ios/Guardian/Guardian/Preview Content/PreviewFixture.json', import.meta.url));

const state = JSON.parse(fs.readFileSync(source, 'utf8')) as FullDashboardState;
state.containers = annotateContainers(state.containers);
state.glance = deriveGlance(state);

const chunks: string[] = [];
const hub = new LiveHub((_res, chunk) => chunks.push(chunk));
hub.attach({} as Response, parseTopics('summary,problems,containers,host,storage,network,routers'), state);

const out: Record<string, unknown> = {
  meta: {
    version: '2.0.0',
    apiLevel: 1,
    instanceId: '00000000-0000-4000-8000-000000000000',
    hostname: state.host.hostname,
    capabilities: { docker: true, smart: true, gpu: false, routers: true, power: true, speedtest: true, reclaim: true, controlAuth: true },
    sources: state.sources,
  },
  history: state.history,
};
for (const raw of chunks.join('').split('\n\n').filter((e) => e.includes('data: '))) {
  const event = /^event: (\w+)$/m.exec(raw)?.[1];
  if (event) out[event] = JSON.parse(raw.slice(raw.indexOf('data: ') + 6));
}
fs.mkdirSync(fileURLToPath(new URL('.', `file://${target}`)), { recursive: true });
fs.writeFileSync(target, `${JSON.stringify(out)}\n`);
console.log(`Wrote ${target} (${Object.keys(out).join(', ')})`);
