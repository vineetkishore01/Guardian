/**
 * Generates the iOS app's wire models from openapi.json.
 *
 *   tsx scripts/generate-swift.ts [--check]
 *
 * Writes apps/ios/Guardian/Shared/Generated/GuardianAPI.swift.
 * With --check, exits 1 if the checked-in file is stale (CI runs this).
 *
 * Zero dependencies on purpose: the app needs Codable value types, not a
 * networking stack, and a plain script keeps the Xcode project free of package
 * plugins. Conventions:
 *   - every type lives in `enum API`, so contract names never collide with app types;
 *   - a property that is optional or nullable in the contract is Optional;
 *   - string enums are open: an unknown value decodes to `.unrecognized(raw)`, so a
 *     newer server never breaks an older app (Swift enums are otherwise closed);
 *   - `number` is Double, `integer` is Int, records are [String: T], untyped is JSONValue.
 */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

type Schema = Record<string, any>;

const doc = JSON.parse(readFileSync(fileURLToPath(new URL('../openapi.json', import.meta.url)), 'utf8'));
const schemas: Record<string, Schema> = doc.components.schemas;
const target = fileURLToPath(
  new URL('../../../apps/ios/Guardian/Shared/Generated/GuardianAPI.swift', import.meta.url)
);

const SWIFT_KEYWORDS = new Set([
  'associatedtype', 'class', 'deinit', 'enum', 'extension', 'fileprivate', 'func', 'import', 'init', 'inout',
  'internal', 'let', 'open', 'operator', 'private', 'protocol', 'public', 'rethrows', 'static', 'struct',
  'subscript', 'typealias', 'var', 'break', 'case', 'continue', 'default', 'defer', 'do', 'else', 'fallthrough',
  'for', 'guard', 'if', 'in', 'repeat', 'return', 'switch', 'where', 'while', 'as', 'catch', 'false', 'is',
  'nil', 'super', 'self', 'Self', 'throw', 'throws', 'true', 'try', 'Type', 'Protocol', 'Any',
]);
/** Nested type names that would shadow something important inside their parent. */
const RESERVED_TYPE_NAMES = new Set(['Error', 'Type', 'Protocol', 'Self', 'Any', 'Data', 'Date', 'URL', 'Codable', 'Kind']);

function camel(raw: string): string {
  const parts = raw.split(/[^A-Za-z0-9]+/).filter(Boolean);
  if (parts.length === 0) return 'value';
  const [first, ...rest] = parts;
  let out = first.charAt(0).toLowerCase() + first.slice(1) + rest.map((p) => p.charAt(0).toUpperCase() + p.slice(1)).join('');
  if (/^\d/.test(out)) out = `v${out}`;
  return out;
}

function pascal(raw: string): string {
  const c = camel(raw);
  return c.charAt(0).toUpperCase() + c.slice(1);
}

function identifier(name: string): string {
  return SWIFT_KEYWORDS.has(name) ? `\`${name}\`` : name;
}

function caseName(value: string): string {
  if (value === 'none') return 'noValue';
  return identifier(camel(value));
}

function nestedTypeName(prop: string): string {
  const n = pascal(prop);
  return RESERVED_TYPE_NAMES.has(n) ? `${n}Info` : n;
}

function refName(ref: string): string {
  return ref.split('/').pop() as string;
}

function isNullable(s: Schema | undefined): boolean {
  if (!s) return false;
  if (Array.isArray(s.type) && s.type.includes('null')) return true;
  if (s.$ref) return isNullable(schemas[refName(s.$ref)]);
  return (s.anyOf ?? s.oneOf ?? []).some((x: Schema) => x.type === 'null');
}

function baseType(s: Schema): string | undefined {
  if (Array.isArray(s.type)) return s.type.find((t: string) => t !== 'null');
  return s.type;
}

function doc_(s: Schema, indent: string): string {
  if (!s.description) return '';
  return (
    s.description
      .split('\n')
      .map((line: string) => `${indent}/// ${line}`.trimEnd())
      .join('\n') + '\n'
  );
}

/** Nested declarations collected while resolving a type's properties. */
interface Ctx {
  nested: string[];
  indent: string;
}

/** The Swift type for a schema, emitting nested declarations into ctx where needed. */
function swiftType(s: Schema, nameHint: string, ctx: Ctx): string {
  if (s.$ref) return refName(s.$ref);
  if (s.allOf) {
    const name = nestedTypeName(nameHint);
    ctx.nested.push(emitObject(name, mergeAllOf(s), ctx.indent));
    return name;
  }
  if (s.anyOf || s.oneOf) {
    const options: Schema[] = (s.anyOf ?? s.oneOf).filter((x: Schema) => x.type !== 'null');
    if (options.length === 1) return swiftType(options[0], nameHint, ctx);
    const types = new Set(options.map((o) => o.type));
    if (types.size === 2 && types.has('string') && types.has('number')) return 'StringOrNumber';
    return 'JSONValue';
  }
  if (s.enum && baseType(s) === 'string') {
    if (s.enum.length === 1) return 'String';
    const name = nestedTypeName(nameHint);
    ctx.nested.push(emitEnum(name, s, ctx.indent));
    return name;
  }
  switch (baseType(s)) {
    case 'string':
      return 'String';
    case 'number':
      return 'Double';
    case 'integer':
      return 'Int';
    case 'boolean':
      return 'Bool';
    case 'array': {
      if (s.items) return `[${swiftType(s.items, singular(nameHint), ctx)}]`;
      return '[JSONValue]';
    }
    case 'object': {
      if (s.properties) {
        const name = nestedTypeName(nameHint);
        ctx.nested.push(emitObject(name, s, ctx.indent));
        return name;
      }
      if (s.additionalProperties && typeof s.additionalProperties === 'object') {
        const value = swiftType(s.additionalProperties, nameHint, ctx);
        return `[String: ${value}${isNullable(s.additionalProperties) ? '?' : ''}]`;
      }
      return '[String: JSONValue]';
    }
    default:
      return 'JSONValue';
  }
}

function singular(name: string): string {
  if (name.endsWith('ies')) return `${name.slice(0, -3)}y`;
  if (name.endsWith('sses')) return name.slice(0, -2);
  if (name.endsWith('s') && !name.endsWith('ss')) return name.slice(0, -1);
  return `${name}Item`;
}

function mergeAllOf(s: Schema): Schema {
  const out: Schema = { type: 'object', properties: {}, required: [] };
  for (const part of s.allOf as Schema[]) {
    const resolved = part.$ref ? schemas[refName(part.$ref)] : part;
    const merged = resolved.allOf ? mergeAllOf(resolved) : resolved;
    Object.assign(out.properties, merged.properties ?? {});
    out.required.push(...(merged.required ?? []));
  }
  if (s.description) out.description = s.description;
  return out;
}

function emitEnum(name: string, s: Schema, indent: string): string {
  const values: string[] = s.enum;
  const i = indent;
  const lines = [
    `${doc_(s, i)}${i}nonisolated enum ${name}: Codable, Sendable, Hashable, CaseIterable {`,
    ...values.map((v) => `${i}    case ${caseName(v)}`),
    `${i}    /// A value this build does not know yet. Never sent by the app.`,
    `${i}    case unrecognized(String)`,
    '',
    `${i}    static let allCases: [${name}] = [${values.map((v) => `.${caseName(v)}`).join(', ')}]`,
    '',
    `${i}    var rawValue: String {`,
    `${i}        switch self {`,
    ...values.map((v) => `${i}        case .${caseName(v)}: ${JSON.stringify(v)}`),
    `${i}        case .unrecognized(let raw): raw`,
    `${i}        }`,
    `${i}    }`,
    '',
    `${i}    init(rawValue: String) {`,
    `${i}        switch rawValue {`,
    ...values.map((v) => `${i}        case ${JSON.stringify(v)}: self = .${caseName(v)}`),
    `${i}        default: self = .unrecognized(rawValue)`,
    `${i}        }`,
    `${i}    }`,
    '',
    `${i}    init(from decoder: any Decoder) throws {`,
    `${i}        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))`,
    `${i}    }`,
    '',
    `${i}    func encode(to encoder: any Encoder) throws {`,
    `${i}        var container = encoder.singleValueContainer()`,
    `${i}        try container.encode(rawValue)`,
    `${i}    }`,
    `${i}}`,
  ];
  return lines.join('\n');
}

function emitObject(name: string, s: Schema, indent: string): string {
  const i = indent;
  const required = new Set<string>(s.required ?? []);
  const props: Array<{ json: string; swift: string; type: string; optional: boolean; schema: Schema }> = [];
  const ctx: Ctx = { nested: [], indent: `${i}    ` };

  for (const [json, ps] of Object.entries<Schema>(s.properties ?? {})) {
    const type = swiftType(ps, json, ctx);
    const optional = !required.has(json) || isNullable(ps);
    props.push({ json, swift: identifier(camel(json)), type, optional, schema: ps });
  }

  const renamed = props.some((p) => p.swift.replace(/`/g, '') !== p.json);
  const body: string[] = [];
  for (const p of props) {
    body.push(`${doc_(p.schema, `${i}    `)}${i}    var ${p.swift}: ${p.type}${p.optional ? '?' : ''}`);
  }
  if (renamed) {
    body.push('');
    body.push(`${i}    enum CodingKeys: String, CodingKey {`);
    for (const p of props) {
      const bare = p.swift.replace(/`/g, '');
      body.push(bare === p.json ? `${i}        case ${p.swift}` : `${i}        case ${p.swift} = ${JSON.stringify(p.json)}`);
    }
    body.push(`${i}    }`);
  }
  // A public-style memberwise init with defaults for optionals, so previews and tests stay short.
  if (props.length > 0) {
    body.push('');
    const params = props.map((p) => `${p.swift.replace(/`/g, '')}: ${p.type}${p.optional ? '? = nil' : ''}`);
    body.push(`${i}    init(${params.join(', ')}) {`);
    for (const p of props) body.push(`${i}        self.${p.swift.replace(/`/g, '')} = ${p.swift}`);
    body.push(`${i}    }`);
  }
  const nested = ctx.nested.length > 0 ? `\n${ctx.nested.join('\n\n')}\n` : '';
  const decl = `${doc_(s, i)}${i}nonisolated struct ${name}: Codable, Sendable, Hashable {\n${body.join('\n')}\n${nested}${i}}`;
  return decl;
}

/* ------------------------------ emit ------------------------------ */

const out: string[] = [];
out.push(`//
//  GuardianAPI.swift
//  Guardian
//
//  GENERATED from packages/contract/openapi.json by
//  packages/contract/scripts/generate-swift.ts. Do not edit by hand:
//  run \`npm run generate:swift -w @guardian/contract\`.
//
//  Contract ${doc.info.version}, API level ${doc.info['x-api-level']}.
//

import Foundation

/// Every type of the Guardian API v1 wire format.
nonisolated enum API {
    /// The API level this build was generated against. Compare with \`Meta.apiLevel\`.
    static let level = ${doc.info['x-api-level']}
}

/// A JSON value of any shape, for the few untyped fields (\`ApiError.detail\`).
nonisolated enum JSONValue: Codable, Sendable, Hashable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
}

/// A value the contract allows to be either text or a number (widget metrics).
nonisolated enum StringOrNumber: Codable, Sendable, Hashable {
    case string(String)
    case number(Double)

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .string(try c.decode(String.self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        }
    }

    var text: String {
        switch self {
        case .string(let v): v
        case .number(let v): v.rounded() == v ? String(Int(v)) : String(v)
        }
    }
}
`);

out.push('extension API {');
for (const name of Object.keys(schemas).sort()) {
  const s = schemas[name];
  const ctx: Ctx = { nested: [], indent: '    ' };
  if (s.enum && baseType(s) === 'string') {
    out.push(emitEnum(name, s, '    '));
  } else if (s.allOf) {
    out.push(emitObject(name, mergeAllOf(s), '    '));
  } else if (baseType(s) === 'object' && s.properties) {
    out.push(emitObject(name, s, '    '));
  } else {
    const t = swiftType(s, name, ctx);
    out.push(`${doc_(s, '    ')}    typealias ${name} = ${t}`);
    out.push(...ctx.nested);
  }
  out.push('');
}
out.push('}');
const text = `${out.join('\n').replace(/\n{3,}/g, '\n\n').trimEnd()}\n`;

if (process.argv.includes('--check')) {
  let current = '';
  try {
    current = readFileSync(target, 'utf8');
  } catch {
    // missing counts as stale
  }
  if (current !== text) {
    console.error('GuardianAPI.swift is stale: run `npm run generate:swift -w @guardian/contract`.');
    process.exit(1);
  }
  console.log('GuardianAPI.swift is up to date.');
} else {
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, text);
  console.log(`Wrote ${target}`);
}
