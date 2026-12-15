/*
 * Derived "at a glance" data. Computed once in Core so every client shows the
 * same verdict (ported from the web client's lib/glance.ts).
 */
import { z } from './zod.js';
import { Severity } from './problems.js';

export const PulseLevel = z.enum(['ok', 'warn', 'crit', 'sample']).openapi('PulseLevel');

export const Verdict = z
  .object({
    level: PulseLevel,
    /** Short headline, e.g. "All clear". */
    lead: z.string(),
    /** One-sentence elaboration. */
    body: z.string(),
    /** `lead` and `body` joined, for plain-text surfaces (widgets, notifications). */
    text: z.string(),
  })
  .openapi('Verdict');

export const FleetSummary = z
  .object({
    total: z.number(),
    running: z.number(),
    stopped: z.number(),
    unhealthy: z.number(),
    restarting: z.number(),
    flagged: z.number(),
  })
  .openapi('FleetSummary');

export const StorageSummary = z
  .object({
    usedPercent: z.number(),
    usedBytes: z.number(),
    totalBytes: z.number(),
    freeBytes: z.number(),
    tightestMount: z.string(),
    tightestPercent: z.number(),
    volumeCount: z.number(),
  })
  .openapi('StorageSummary');

export const MemoryBreakdown = z
  .object({
    appBytes: z.number(),
    cacheBytes: z.number(),
    freeBytes: z.number(),
    otherBytes: z.number(),
    totalBytes: z.number(),
    /** False when the kernel did not expose the anon/cache split and the figures are estimated. */
    detailed: z.boolean(),
  })
  .openapi('MemoryBreakdown');

export const LoadSummary = z
  .object({
    load1: z.number(),
    threads: z.number(),
    perThread: z.number(),
    severity: Severity,
  })
  .openapi('LoadSummary');

export const HottestDrive = z
  .object({ name: z.string(), model: z.string(), tempC: z.number() })
  .openapi('HottestDrive');

export const Glance = z
  .object({
    verdict: Verdict,
    fleet: FleetSummary,
    storage: StorageSummary.nullable(),
    memory: MemoryBreakdown,
    load: LoadSummary,
    cpuTempC: z.number().optional(),
    hottestDrive: HottestDrive.optional(),
    pruneWorthwhile: z.boolean(),
    rebootRequired: z.boolean(),
  })
  .openapi('Glance');
export type Glance = z.infer<typeof Glance>;
