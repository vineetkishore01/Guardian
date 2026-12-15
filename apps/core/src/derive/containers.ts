import { ContainerIssue, ContainerItem, Severity } from '../types.js';

/* ------------------------------------------------------------------ *
 * Container attention
 *
 * One place decides whether a container needs looking at, so the grid, the
 * ordering and the summary line can never disagree about what "a problem" is.
 * Ported from the web client (client/src/lib/utils.ts) so every client gets the
 * same judgement as data instead of re-deriving it.
 * ------------------------------------------------------------------ */

/** Restarts above this in a container's lifetime read as a loop, not a blip. */
export const RESTART_LOOP_THRESHOLD = 3;

export function containerIssues(c: ContainerItem): ContainerIssue[] {
  const issues: ContainerIssue[] = [];

  if (c.oomKilled) {
    issues.push({
      severity: 'crit',
      label: 'OOM killed',
      detail: 'The kernel killed this container for exceeding its memory limit.',
    });
  }

  if (c.health === 'unhealthy') {
    const lastProbe = c.healthLog?.[c.healthLog.length - 1];
    issues.push({
      severity: 'crit',
      label: 'Unhealthy',
      detail: lastProbe?.output
        ? `Healthcheck failing: ${lastProbe.output}`
        : 'The container healthcheck is failing.',
    });
  }

  if (c.state === 'restarting') {
    issues.push({ severity: 'crit', label: 'Restarting', detail: 'Container is restarting now.' });
  }

  if (c.state === 'dead') {
    issues.push({ severity: 'crit', label: 'Dead', detail: 'Container is in a dead state.' });
  }

  // A restart-looping container reports "running" between restarts, which is
  // why this has to be derived from the count rather than the state.
  if ((c.restartCount ?? 0) >= RESTART_LOOP_THRESHOLD) {
    issues.push({
      severity: c.state === 'running' ? 'warn' : 'crit',
      label: `${c.restartCount} restarts`,
      detail: `Restarted ${c.restartCount} times. A container that keeps restarting still reports "running" in between.`,
    });
  }

  if (c.state === 'exited' && (c.exitCode ?? 0) !== 0) {
    issues.push({
      severity: 'warn',
      label: `Exit ${c.exitCode}`,
      detail: c.stateError || `Container exited with code ${c.exitCode}.`,
    });
  }

  /*
   * Only meaningful against a limit the operator actually set. For an
   * unconstrained container the cgroup reports total host RAM as the "limit",
   * which turned this into "% of host RAM" and warned about containers that
   * were behaving perfectly well.
   */
  if (c.memoryLimitIsExplicit && c.memoryLimitBytes && c.memoryBytes && c.memoryLimitBytes > 0) {
    const share = (c.memoryBytes / c.memoryLimitBytes) * 100;
    if (share >= 90) {
      issues.push({
        severity: 'warn',
        label: `${share.toFixed(0)}% of limit`,
        detail: `Using ${share.toFixed(0)}% of its memory limit — the next spike may trigger an OOM kill.`,
      });
    }
  }

  /*
   * Being throttled is not the same as being busy. A container pinned against
   * its own quota is slow for a reason you can fix by raising the cap, which is
   * invisible if all you see is a CPU percentage measured against the host.
   */
  if (c.cpuThrottlingNow) {
    issues.push({
      severity: 'warn',
      label: 'CPU throttled',
      detail: c.cpuLimitCores
        ? `Held at its ${c.cpuLimitCores} CPU limit by the kernel. Raise the cap or reduce its work.`
        : 'The kernel is throttling this container against its CPU quota.',
    });
  } else if ((c.cpuPercentOfLimit ?? 0) >= 90) {
    issues.push({
      severity: 'warn',
      label: `${(c.cpuPercentOfLimit ?? 0).toFixed(0)}% of CPU cap`,
      detail: `Using ${(c.cpuPercentOfLimit ?? 0).toFixed(0)}% of its ${c.cpuLimitCores} CPU allowance — close to being throttled.`,
    });
  }

  return issues;
}

const SEVERITY_RANK: Record<Severity, number> = { crit: 0, warn: 1, ok: 2 };

/** Worst severity in a list of issues, or `ok` when there is nothing to report. */
export function worstSeverity(issues: ContainerIssue[]): Severity {
  return issues.reduce<Severity>(
    (worst, issue) => (SEVERITY_RANK[issue.severity] < SEVERITY_RANK[worst] ? issue.severity : worst),
    'ok'
  );
}

/** Worst issue severity, or `ok` when there is nothing to report. */
export function containerSeverity(c: ContainerItem): Severity {
  return worstSeverity(containerIssues(c));
}

export function severityRank(severity: Severity): number {
  return SEVERITY_RANK[severity];
}
