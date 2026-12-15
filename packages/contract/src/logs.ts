import { z } from './zod.js';

export const LogLevel = z.enum(['debug', 'info', 'warn', 'error']).openapi('LogLevel');

export const LogEntry = z
  .object({
    id: z.number(),
    t: z.number(),
    level: LogLevel,
    scope: z.string(),
    message: z.string(),
    /** Arbitrary structured context; shape depends on the scope. */
    detail: z.unknown().optional(),
  })
  .openapi('LogEntry');

/** `GET /logs`: newest first. */
export const LogsResponse = z
  .object({
    entries: z.array(LogEntry),
    /** Entries matching the filter, before `limit`. */
    total: z.number(),
    /** Entries per level across the whole buffer, ignoring the filter. */
    counts: z
      .object({ debug: z.number(), info: z.number(), warn: z.number(), error: z.number() })
      .openapi('LogLevelCounts'),
    scopes: z.array(z.string()),
  })
  .openapi('LogsResponse');
