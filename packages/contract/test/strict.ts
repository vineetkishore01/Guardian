/**
 * Rebuilds a schema with every nested object made strict, so a parse fails on
 * any field the contract does not declare. zod's `.strict()` only applies to
 * the object it is called on; this walks the whole tree.
 *
 * Schemas without object descendants are returned untouched, which keeps their
 * refinements (e.g. the IntegrationConfig secret-key check) intact.
 */
import { z } from 'zod';

type AnySchema = z.ZodType;
const cache = new Map<AnySchema, AnySchema>();

export function deepStrict<T extends AnySchema>(schema: T): T {
  return walk(schema) as T;
}

function walk(schema: AnySchema): AnySchema {
  const hit = cache.get(schema);
  if (hit) return hit;
  const out = rebuild(schema);
  cache.set(schema, out);
  return out;
}

function rebuild(schema: AnySchema): AnySchema {
  if (schema instanceof z.ZodObject) {
    const shape: Record<string, AnySchema> = {};
    for (const [key, value] of Object.entries(schema.shape)) shape[key] = walk(value as AnySchema);
    return z.strictObject(shape);
  }
  if (schema instanceof z.ZodArray) return z.array(walk(schema.element as AnySchema));
  if (schema instanceof z.ZodOptional) return walk(schema.unwrap() as AnySchema).optional();
  if (schema instanceof z.ZodNullable) return walk(schema.unwrap() as AnySchema).nullable();
  if (schema instanceof z.ZodUnion) {
    const options = (schema.options as AnySchema[]).map(walk);
    return z.union(options as [AnySchema, AnySchema, ...AnySchema[]]);
  }
  if (schema instanceof z.ZodRecord) {
    const value = walk(schema.valueType as AnySchema);
    return value === schema.valueType ? schema : z.record(schema.keyType as z.ZodString, value);
  }
  if (schema instanceof z.ZodTuple) {
    const items = (schema.def.items as AnySchema[]).map(walk);
    return z.tuple(items as [AnySchema, ...AnySchema[]]);
  }
  return schema;
}
