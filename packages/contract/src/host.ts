import { z, numberTriple } from './zod.js';
import { DiskMount, PhysicalDisk, DiskIo } from './storage.js';
import { NetworkInterface, WanTelemetry } from './network.js';

export const CpuInfo = z
  .object({
    usagePercent: z.number(),
    cores: z.array(z.number()),
    model: z.string(),
    /** 1m, 5m, 15m. */
    loadAvg: numberTriple(),
    iowaitPercent: z.number(),
    stealPercent: z.number(),
  })
  .openapi('CpuInfo');

export const MemoryInfo = z
  .object({
    totalBytes: z.number(),
    usedBytes: z.number(),
    freeBytes: z.number(),
    availableBytes: z.number(),
    buffersBytes: z.number(),
    cachedBytes: z.number(),
    usedPercent: z.number(),
    swapTotalBytes: z.number(),
    swapUsedBytes: z.number(),
    swapPercent: z.number(),
    swapInBytesPerSec: z.number().optional(),
    swapOutBytesPerSec: z.number().optional(),
    /** Active(anon): recently-touched application pages. */
    activeAnonBytes: z.number().optional(),
    /** Inactive(anon): application pages not touched recently. */
    inactiveAnonBytes: z.number().optional(),
    /** Cached + Buffers: reclaimable file cache. */
    pageCacheBytes: z.number().optional(),
  })
  .openapi('MemoryInfo');

export const PressureMetric = z
  .object({
    some10: z.number(),
    some60: z.number(),
    full10: z.number(),
    full60: z.number(),
  })
  .openapi('PressureMetric');

export const PressureInfo = z
  .object({
    cpu: PressureMetric.optional(),
    io: PressureMetric.optional(),
    memory: PressureMetric.optional(),
  })
  .openapi('PressureInfo');

export const UptimeInfo = z
  .object({
    seconds: z.number(),
    formatted: z.string(),
    bootTime: z.number(),
    bootFormatted: z.string(),
    days: z.number(),
    hours: z.number(),
    minutes: z.number(),
    lifetimeIdlePercent: z.number().optional(),
    lifetimeActivePercent: z.number().optional(),
    status: z.enum(['stable', 'fresh_boot', 'long_running']),
  })
  .openapi('UptimeInfo');

export const ThermalSensor = z
  .object({
    name: z.string(),
    label: z.string(),
    tempC: z.number(),
    isCritical: z.boolean(),
  })
  .openapi('ThermalSensor');

export const FanSensor = z
  .object({ name: z.string(), label: z.string(), rpm: z.number() })
  .openapi('FanSensor');

export const GpuTelemetry = z
  .object({
    id: z.string(),
    name: z.string(),
    driver: z.string().optional(),
    utilizationPercent: z.number(),
    memoryUsedBytes: z.number(),
    memoryTotalBytes: z.number(),
    memoryPercent: z.number(),
    temperatureC: z.number().optional(),
    powerWatts: z.number().optional(),
    fanSpeedPercent: z.number().optional(),
    clockMhz: z.number().optional(),
    clockMaxMhz: z.number().optional(),
    /** True when the GPU shares system RAM, so the memory fields carry no meaning. */
    sharedMemory: z.boolean().optional(),
  })
  .openapi('GpuTelemetry');

export const CpuThrottle = z
  .object({
    coreEvents: z.number(),
    packageEvents: z.number(),
    coreTotalTimeMs: z.number(),
    packageTotalTimeMs: z.number(),
    currentMhz: z.number().optional(),
    maxMhz: z.number().optional(),
    throttlingNow: z.boolean(),
  })
  .openapi('CpuThrottle');

export const BatteryTelemetry = z
  .object({
    present: z.boolean(),
    onMains: z.boolean(),
    chargePercent: z.number().optional(),
    status: z.string().optional(),
    technology: z.string().optional(),
    cycleCount: z.number().optional(),
    minutesRemaining: z.number().optional(),
    powerWatts: z.number().optional(),
    voltageVolts: z.number().optional(),
  })
  .openapi('BatteryTelemetry');

export const HostTelemetry = z
  .object({
    hostname: z.string(),
    os: z.string(),
    kernel: z.string(),
    uptimeSeconds: z.number(),
    uptimeFormatted: z.string(),
    uptimeInfo: UptimeInfo.optional(),
    cpu: CpuInfo,
    packageTempC: z.number().optional(),
    memory: MemoryInfo,
    disks: z.array(DiskMount),
    physicalDisks: z.array(PhysicalDisk).optional(),
    thermals: z.array(ThermalSensor),
    fans: z.array(FanSensor).optional(),
    throttle: CpuThrottle.optional(),
    battery: BatteryTelemetry.optional(),
    diskIo: z.array(DiskIo).optional(),
    gpu: z.array(GpuTelemetry).optional(),
    wan: WanTelemetry.optional(),
    pressure: PressureInfo.optional(),
    /** The distro flagged a pending reboot (`/var/run/reboot-required`). */
    rebootRequired: z.boolean().optional(),
    rebootRequiredPackages: z.array(z.string()).optional(),
    network: z.array(NetworkInterface),
    timestamp: z.number(),
  })
  .openapi('HostTelemetry');
export type HostTelemetry = z.infer<typeof HostTelemetry>;
