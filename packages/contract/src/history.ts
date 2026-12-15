import { z } from './zod.js';

export const MetricKey = z
  .enum(['cpu', 'ram', 'swap', 'temp', 'netRx', 'netTx', 'disk', 'battery'])
  .openapi('MetricKey');
export type MetricKey = z.infer<typeof MetricKey>;

export const HistoryRange = z.enum(['1h', '6h', '24h', '7d', '30d']).openapi('HistoryRange');
export type HistoryRange = z.infer<typeof HistoryRange>;

/** Short-term sparkline point carried in every state frame. */
export const HistoryPoint = z
  .object({
    timestamp: z.number(),
    cpu: z.number(),
    ram: z.number(),
    netRx: z.number(),
    netTx: z.number(),
    temp: z.number(),
    battery: z.number().optional(),
  })
  .openapi('HistoryPoint');

export const HistoryPointValue = z.object({ t: z.number(), v: z.number() }).openapi('HistoryPointValue');

export const HistoryStats = z
  .object({
    min: z.number(),
    max: z.number(),
    avg: z.number(),
    latest: z.number(),
    count: z.number(),
  })
  .openapi('HistoryStats');

export const HistorySeries = z
  .object({
    metric: MetricKey,
    range: HistoryRange,
    resolution: z.enum(['fine', 'medium', 'coarse']),
    bucketMs: z.number(),
    points: z.array(HistoryPointValue),
    stats: HistoryStats.nullable(),
  })
  .openapi('HistorySeries');
export type HistorySeries = z.infer<typeof HistorySeries>;

/** How much long-term history the store holds. */
export const HistoryCoverage = z
  .object({ oldest: z.number().nullable(), newest: z.number().nullable(), totalPoints: z.number() })
  .openapi('HistoryCoverage');

/** `GET /history/{metric}`: one series plus store coverage. */
export const HistorySeriesResponse = HistorySeries.extend({ coverage: HistoryCoverage }).openapi(
  'HistorySeriesResponse'
);

/** `GET /history`: several series in one round trip. */
export const HistoryMultiResponse = z
  .object({ range: HistoryRange, coverage: HistoryCoverage, series: z.array(HistorySeries) })
  .openapi('HistoryMultiResponse');
