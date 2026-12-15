import type { ContainerAlertState, ContainerItem, ContainerOverride, DashboardSettings, Problem } from '../types.js';

/* ------------------------------------------------------------------ *
 * Per-container alert controls
 *
 * A container can be silenced four ways, checked in this order:
 *   1. the `guardian.alerts=off` label, set by whoever wrote the compose file;
 *   2. "alerts off" in Guardian (a container override);
 *   3. a snooze that ends at a fixed time ("mute for 24 h");
 *   4. its Compose project matches an ephemeral pattern such as `cms-pr*`.
 *
 * Silenced containers are still shown with their issues. Only their problems
 * are marked `muted`, which keeps them out of outbound alerts and the verdict.
 * ------------------------------------------------------------------ */

/** Upper bound for a snooze, so a typo cannot mute a container for a decade. */
export const MAX_SNOOZE_MS = 30 * 24 * 60 * 60 * 1000;

/** `*` matches any run of characters; everything else is literal; case-insensitive. */
export function matchesGlob(value: string, pattern: string): boolean {
  const escaped = pattern
    .trim()
    .split('*')
    .map((part) => part.replace(/[.+?^${}()|[\]\\]/g, '\\$&'))
    .join('.*');
  if (!escaped) return false;
  return new RegExp(`^${escaped}$`, 'i').test(value);
}

export function containerAlertState(
  container: Pick<ContainerItem, 'alertsLabelOff' | 'composeProject'>,
  override: Pick<ContainerOverride, 'alertsOff' | 'mutedUntil'> | undefined,
  settings: Pick<DashboardSettings, 'ephemeralProjectPatterns'>,
  now: number
): ContainerAlertState {
  if (container.alertsLabelOff) return { muted: true, reason: 'label' };
  if (override?.alertsOff) return { muted: true, reason: 'override' };
  if (override?.mutedUntil && override.mutedUntil > now) {
    return { muted: true, reason: 'snooze', until: override.mutedUntil };
  }
  const project = container.composeProject;
  if (project && (settings.ephemeralProjectPatterns ?? []).some((p) => matchesGlob(project, p))) {
    return { muted: true, reason: 'ephemeral' };
  }
  return { muted: false };
}

/** Marks every problem about a silenced container as `muted`. Returns a new array. */
export function applyAlertMutes(problems: Problem[], containers: ContainerItem[]): Problem[] {
  const muted = new Set(containers.filter((c) => c.alerts?.muted).map((c) => c.name));
  if (muted.size === 0) return problems;
  return problems.map((p) => (p.container && muted.has(p.container) ? { ...p, muted: true } : p));
}

/** Problems that may page someone or colour the verdict. */
export function activeProblems(problems: Problem[] | undefined): Problem[] {
  return (problems ?? []).filter((p) => !p.muted);
}
