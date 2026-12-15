/**
 * Fails when openapi.json changed in a way a deployed client cannot tolerate,
 * unless the API level was bumped.
 *
 *   tsx scripts/check-breaking.ts <base openapi.json> [<head openapi.json>]
 *
 * Breaking (for a client built against the base document):
 *   - an operation was removed;
 *   - a response property was removed, or became optional/nullable;
 *   - an enum in a response changed at all: a removed value breaks a client
 *     that relies on it, and an added one breaks a strict decoder (Swift enums
 *     are closed);
 *   - a request property became required, or a required parameter was added;
 *   - a property's type changed.
 * Additions elsewhere (new routes, new optional response fields, new optional
 * request fields) are fine.
 *
 * The API level lives in `info.x-api-level` of the document.
 */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

type Json = Record<string, any>;

const [basePath, headArg] = process.argv.slice(2);
if (!basePath) {
  console.error('usage: check-breaking <base openapi.json> [<head openapi.json>]');
  process.exit(2);
}
const headPath = headArg ?? fileURLToPath(new URL('../openapi.json', import.meta.url));
const base: Json = JSON.parse(readFileSync(basePath, 'utf8'));
const head: Json = JSON.parse(readFileSync(headPath, 'utf8'));

const problems: string[] = [];

function resolve(doc: Json, schema: Json | undefined): Json | undefined {
  let s = schema;
  for (let i = 0; s && s.$ref && i < 20; i++) {
    s = doc.components?.schemas?.[s.$ref.split('/').pop()];
  }
  return s;
}

function typeOf(s: Json | undefined): string {
  if (!s) return 'unknown';
  if (s.type) return Array.isArray(s.type) ? [...s.type].sort().join('|') : s.type;
  if (s.enum) return 'enum';
  if (s.anyOf || s.oneOf) return 'union';
  return 'object';
}

function nullable(s: Json | undefined): boolean {
  if (!s) return false;
  if (Array.isArray(s.type) && s.type.includes('null')) return true;
  return (s.anyOf ?? s.oneOf ?? []).some((x: Json) => x.type === 'null');
}

/** Compares a response schema: the client reads it, so nothing it relies on may go. */
function compareResponse(b: Json | undefined, h: Json | undefined, where: string, seen: Set<string>): void {
  const key = `${where}`;
  if (seen.has(key) || !b || !h) return;
  seen.add(key);
  const rb = resolve(base, b);
  const rh = resolve(head, h);
  if (!rb || !rh) return;

  if (typeOf(rb) !== typeOf(rh) && typeOf(rb) !== 'unknown' && typeOf(rh) !== 'unknown') {
    problems.push(`${where}: type changed ${typeOf(rb)} → ${typeOf(rh)}`);
    return;
  }
  if (!nullable(rb) && nullable(rh)) problems.push(`${where}: became nullable`);

  const eb: unknown[] | undefined = rb.enum;
  const eh: unknown[] | undefined = rh.enum;
  if (eb && eh && JSON.stringify([...eb].sort()) !== JSON.stringify([...eh].sort())) {
    problems.push(`${where}: enum changed [${eb.join(', ')}] → [${eh.join(', ')}]`);
  }

  const pb: Json = rb.properties ?? {};
  const ph: Json = rh.properties ?? {};
  const reqB = new Set<string>(rb.required ?? []);
  const reqH = new Set<string>(rh.required ?? []);
  for (const name of Object.keys(pb)) {
    if (!(name in ph)) {
      problems.push(`${where}.${name}: removed`);
      continue;
    }
    if (reqB.has(name) && !reqH.has(name)) problems.push(`${where}.${name}: became optional`);
    compareResponse(pb[name], ph[name], `${where}.${name}`, seen);
  }
  if (rb.items && rh.items) compareResponse(rb.items, rh.items, `${where}[]`, seen);
}

/** Compares a request body: the server reads it, so nothing new may be demanded. */
function compareRequest(b: Json | undefined, h: Json | undefined, where: string): void {
  const rb = resolve(base, b);
  const rh = resolve(head, h);
  if (!rh) return;
  const reqB = new Set<string>(rb?.required ?? []);
  for (const name of rh.required ?? []) {
    if (!reqB.has(name)) problems.push(`${where}.${name}: newly required in the request`);
  }
}

const METHODS = ['get', 'post', 'put', 'patch', 'delete'];

for (const [path, ops] of Object.entries<Json>(base.paths ?? {})) {
  for (const method of METHODS) {
    const ob = ops[method];
    if (!ob) continue;
    const oh = head.paths?.[path]?.[method];
    const where = `${method.toUpperCase()} ${path}`;
    if (!oh) {
      problems.push(`${where}: operation removed`);
      continue;
    }
    const json = (op: Json) => op.responses?.['200']?.content?.['application/json']?.schema;
    compareResponse(json(ob), json(oh), `${where} → 200`, new Set());
    compareRequest(
      ob.requestBody?.content?.['application/json']?.schema,
      oh.requestBody?.content?.['application/json']?.schema,
      `${where} body`
    );
    const requiredParams = (op: Json) =>
      new Set<string>((op.parameters ?? []).filter((p: Json) => p.required).map((p: Json) => `${p.in}:${p.name}`));
    const pb = requiredParams(ob);
    for (const p of requiredParams(oh)) if (!pb.has(p)) problems.push(`${where}: new required parameter ${p}`);
  }
}

const levelB = Number(base.info?.['x-api-level'] ?? 1);
const levelH = Number(head.info?.['x-api-level'] ?? 1);

if (problems.length === 0) {
  console.log('openapi.json: no breaking changes.');
} else if (levelH > levelB) {
  console.log(`openapi.json: ${problems.length} breaking change(s), covered by the API level bump ${levelB} → ${levelH}:`);
  for (const p of problems) console.log(`  - ${p}`);
} else {
  console.error(`openapi.json: ${problems.length} breaking change(s) without an API level bump (still ${levelH}):`);
  for (const p of problems) console.error(`  - ${p}`);
  console.error('Make the change additive, or bump API_LEVEL in packages/contract/src/openapi.ts (and apps/core/src/meta.ts).');
  process.exit(1);
}
