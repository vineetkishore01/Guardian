import { z } from './zod.js';

export const Severity = z.enum(['ok', 'warn', 'crit']).openapi('Severity');
export type Severity = z.infer<typeof Severity>;

/** A single thing currently wrong, from any source. Worst first in the state. */
export const Problem = z
  .object({
    /** Stable across samples and keyed on the subject, never the reading. */
    id: z.string(),
    severity: Severity,
    scope: z.enum(['host', 'disk', 'container', 'probe']),
    label: z.string(),
    detail: z.string(),
  })
  .openapi('Problem');
export type Problem = z.infer<typeof Problem>;
