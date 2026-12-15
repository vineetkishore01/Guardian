/*
 * Human-readable formatting for text Core sends to clients (verdict sentences
 * and the like). Must stay identical to the web client's `formatBytes` in
 * client/src/lib/utils.ts so a sentence reads the same wherever it is rendered.
 */

const BYTE_UNITS = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];

export function formatBytes(bytes: number, decimals: number = 1): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B';
  const k = 1024;
  const dm = Math.max(0, decimals);
  // Clamp so a pathological value can never index past the unit table.
  const i = Math.min(Math.floor(Math.log(bytes) / Math.log(k)), BYTE_UNITS.length - 1);
  return `${parseFloat((bytes / Math.pow(k, i)).toFixed(dm))} ${BYTE_UNITS[i]}`;
}
