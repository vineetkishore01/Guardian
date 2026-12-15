import { z } from './zod.js';

export const DiskMount = z
  .object({
    mountPoint: z.string(),
    label: z.string(),
    device: z.string(),
    fsType: z.string(),
    totalBytes: z.number(),
    usedBytes: z.number(),
    freeBytes: z.number(),
    usedPercent: z.number(),
    /** > 90 %. */
    isCritical: z.boolean(),
    /** > 80 %. */
    isWarning: z.boolean(),
    tempC: z.number().optional(),
  })
  .openapi('DiskMount');
export type DiskMount = z.infer<typeof DiskMount>;

export const DiskHealthStatus = z.enum(['passed', 'warning', 'critical', 'unknown']).openapi('DiskHealthStatus');
export const DiskProtocol = z
  .enum(['nvme', 'sata', 'sas', 'scsi', 'usb', 'virtual', 'unknown'])
  .openapi('DiskProtocol');
export const DiskMediaType = z.enum(['hdd', 'ssd', 'nvme']).openapi('DiskMediaType');

export const SmartAttribute = z
  .object({
    id: z.number(),
    name: z.string(),
    value: z.number(),
    worst: z.number(),
    threshold: z.number(),
    rawValue: z.number(),
    rawFormatted: z.string(),
    status: z.enum(['ok', 'warn', 'crit']),
    description: z.string().optional(),
  })
  .openapi('SmartAttribute');

export const PhysicalDiskPartition = z
  .object({
    device: z.string(),
    name: z.string(),
    mountPoint: z.string().optional(),
    label: z.string().optional(),
    fsType: z.string().optional(),
    sizeBytes: z.number().optional(),
    usedBytes: z.number().optional(),
    freeBytes: z.number().optional(),
    usedPercent: z.number().optional(),
  })
  .openapi('PhysicalDiskPartition');

export const PhysicalDisk = z
  .object({
    device: z.string(),
    name: z.string(),
    model: z.string(),
    vendor: z.string().optional(),
    serial: z.string().optional(),
    firmware: z.string().optional(),
    protocol: DiskProtocol,
    mediaType: DiskMediaType,
    rotational: z.boolean(),
    rotationRate: z.number().optional(),
    sizeBytes: z.number(),
    health: DiskHealthStatus,
    healthMessage: z.string().optional(),
    failureReasons: z.array(z.string()).optional(),
    tempC: z.number().optional(),
    powerOnHours: z.number().optional(),
    powerCycles: z.number().optional(),
    wearoutPercent: z.number().optional(),
    healthPercent: z.number().optional(),
    tbw: z.number().optional(),
    tbr: z.number().optional(),
    reallocatedSectors: z.number().optional(),
    pendingSectors: z.number().optional(),
    uncorrectableSectors: z.number().optional(),
    crcErrors: z.number().optional(),
    mediaErrors: z.number().optional(),
    criticalWarnings: z.number().optional(),
    unsafeShutdowns: z.number().optional(),
    partitions: z.array(PhysicalDiskPartition),
    smartAttributes: z.array(SmartAttribute).optional(),
    smartEnabled: z.boolean().optional(),
    isSynthetic: z.boolean().optional(),
  })
  .openapi('PhysicalDisk');
export type PhysicalDisk = z.infer<typeof PhysicalDisk>;

/** Per-device block I/O from /proc/diskstats deltas. */
export const DiskIo = z
  .object({
    device: z.string(),
    readBytesPerSec: z.number(),
    writeBytesPerSec: z.number(),
    readIopsPerSec: z.number(),
    writeIopsPerSec: z.number(),
    utilPercent: z.number(),
  })
  .openapi('DiskIo');

/** Projected fill trajectory for one filesystem. */
export const DiskTrend = z
  .object({
    mountPoint: z.string(),
    /** Signed; negative means the volume is being reclaimed. */
    bytesPerDay: z.number(),
    direction: z.enum(['filling', 'draining', 'stable']),
    /** Only present when filling, and only when the answer is under a year. */
    daysUntilFull: z.number().optional(),
    sampleCount: z.number(),
    spanHours: z.number(),
  })
  .openapi('DiskTrend');

export const ReclaimEntry = z
  .object({
    name: z.string(),
    path: z.string(),
    bytes: z.number(),
    fileCount: z.number(),
    isActive: z.boolean(),
    torrentState: z.string().optional(),
    isSeeding: z.boolean(),
    linkedFiles: z.number(),
    linkedBytes: z.number(),
    reclaimable: z.boolean(),
  })
  .openapi('ReclaimEntry');

/** Download-volume cross-reference. Report-only. */
export const ReclaimReport = z
  .object({
    generatedAt: z.number(),
    roots: z.array(z.string()),
    scannedRoots: z.number(),
    totalBytes: z.number(),
    entries: z.array(ReclaimEntry),
    reclaimableBytes: z.number(),
    reclaimableCount: z.number(),
    totalFiles: z.number(),
    linkedFiles: z.number(),
    finishedFiles: z.number(),
    finishedLinkedFiles: z.number(),
    finishedUnlinkedBytes: z.number(),
    source: z.string(),
  })
  .openapi('ReclaimReport');

/** `GET /disks/smart` */
export const SmartDisksResponse = z
  .object({ physicalDisks: z.array(PhysicalDisk), count: z.number() })
  .openapi('SmartDisksResponse');

/** `POST /disks/smart/refresh` */
export const SmartRefreshResponse = z
  .object({ success: z.boolean(), count: z.number(), physicalDisks: z.array(PhysicalDisk) })
  .openapi('SmartRefreshResponse');
