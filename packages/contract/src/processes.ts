import { z } from './zod.js';

export const ProcessItem = z
  .object({
    pid: z.number(),
    ppid: z.number().optional(),
    user: z.string(),
    name: z.string(),
    cmd: z.string(),
    cpuPercent: z.number(),
    memPercent: z.number(),
    memBytes: z.number(),
    netRxBytesPerSec: z.number().optional(),
    netTxBytesPerSec: z.number().optional(),
  })
  .openapi('ProcessItem');

export const ProcessSort = z.enum(['cpu', 'mem', 'net']).openapi('ProcessSort');

/** `GET /processes` */
export const ProcessesResponse = z
  .object({ processes: z.array(ProcessItem), count: z.number(), sortBy: ProcessSort })
  .openapi('ProcessesResponse');
