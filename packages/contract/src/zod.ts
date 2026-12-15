/**
 * The single zod instance every schema module imports.
 *
 * `extendZodWithOpenApi` must run before any schema calls `.openapi(...)`, so
 * schema modules import `z` from here and never from `zod` directly.
 */
import { z } from 'zod';
import { extendZodWithOpenApi } from '@asteasolutions/zod-to-openapi';

extendZodWithOpenApi(z);

export { z };

/**
 * A fixed-length numeric tuple, e.g. load averages. OpenAPI 3.1 renders a
 * tuple as `prefixItems`, which some generators (swift-openapi-generator among
 * them) ignore; the explicit `items`/`minItems`/`maxItems` give them a plain
 * `[Double]` to fall back on.
 */
export function numberTriple() {
  return z
    .tuple([z.number(), z.number(), z.number()])
    .openapi({ type: 'array', items: { type: 'number' }, minItems: 3, maxItems: 3 });
}
