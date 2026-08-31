/**
 * The pipeline's items, and the two facts nothing writes down.
 *
 * `/drupal-run` recomputes the frontier on every loop of its walk and then discards it, so
 * "what starts next" and "blocked vs. merely pending" exist nowhere on disk. They are derived
 * here, from the same rule the run uses: ready = `pending` with every blocker `complete`.
 */

import type { Criterion } from './parse/meta';
import type { Status } from './parse/normalize';

/**
 * A GitHub issue on the package repository, from an `**Issue:** owner/name#N` line.
 *
 * The issue is the cross-site record of a unit of work: a plan lives in one site's uncommitted
 * `docs/plans/`, and the issue is where a site that does not have that plan learns what became
 * of it. The extension only ever *links* to it — the local files stay the source of truth here,
 * and nothing is read from GitHub.
 */
export interface IssueRef {
  /** `owner/name`. */
  slug: string;
  number: number;
}

export function issueUrl(ref: IssueRef): string {
  return `https://github.com/${ref.slug}/issues/${ref.number}`;
}

export interface Ticket {
  /** Zero-padded ordinal from the filename, e.g. 6 for `06-preparer-service.md`. */
  number: number;
  title: string;
  /** Absolute path, or undefined when the plan table names a ticket that has no file. */
  file?: string;
  blockedBy: number[];
  targets: string[];
  /** `**Tier:**` in generated plans, `**Verification:**` in this repo's own. */
  tier?: string;
  isolated: boolean;
  /** From the ticket file when it declares one, otherwise from the plan table. */
  status?: Status;
  /** Where `status` came from — the ticket files win, but aro's tickets declare none. */
  statusSource: 'ticket' | 'table' | 'none';
  criteria: Criterion[];
}

export interface Plan {
  name: string;
  /** Absolute path to the plan directory. */
  dir: string;
  /** Absolute path to plan.md, absent for a specced-but-unticketed plan. */
  planFile?: string;
  specFile?: string;
  /** `**Status:**` as declared by plan.md — what `/drupal-run` tests for runnability. */
  declaredStatus?: Status;
  objective?: string;
  /** `**Issue:**` in plan.md's metadata block. */
  issue?: IssueRef;
  tickets: Ticket[];
  /** Parse problems worth showing rather than swallowing. */
  problems: string[];
}

export interface Candidate {
  /** 1-based position of its `###` heading — how `/drupal-spec <module> <n>` addresses it. */
  ordinal: number;
  title: string;
  strength?: string;
  status?: Status;
  /** Plan name pulled out of a `planned → docs/plans/<name>/` status. */
  planLink?: string;
  /** DDEV project name from a `planned → … on <site>` status — where that plan lives. */
  planSite?: string;
  /** `**Issue:**` in the candidate's metadata block. */
  issue?: IssueRef;
  where?: string;
  friction?: string;
  change?: string;
  blastRadius?: string;
  verifiedBy?: string;
  /** Line the `###` heading sits on, so the editor can open at the candidate. */
  line: number;
}

export interface Backlog {
  /** Module name from the filename: `neo_build.md` → `neo_build`. */
  module: string;
  file: string;
  candidates: Candidate[];
}

export interface Workspace {
  /** Absolute path of the workspace folder these were found in. */
  root: string;
  /**
   * This site's DDEV project name, from `.claude/drupal.md` — the token a backlog's
   * `planned → … on <site>` compares against. Absent when there is no site contract.
   */
  site?: string;
  plans: Plan[];
  backlogs: Backlog[];
}

/** What the tree shows for a ticket, including the two states no file declares. */
export type TicketState =
  | 'complete'
  | 'in-progress'
  | 'failed'
  | 'frontier'
  | 'blocked'
  | 'pending'
  | 'unwritten'
  | 'unknown';

export function ticketState(ticket: Ticket, plan: Plan): TicketState {
  // A row the approved table declares but `/drupal-tickets` has not written yet. Calling it
  // ready to start would be wrong twice over: there is no file to work from, and the run
  // cannot pick the plan up at all while it is drafting.
  if (ticket.file === undefined && plan.declaredStatus?.kind === 'drafting') return 'unwritten';

  const kind = ticket.status?.kind;
  if (kind === 'complete' || kind === 'in-progress' || kind === 'failed') return kind;
  // `pending`, or no status anywhere: the DAG decides which of the two states the files
  // never record this actually is. An unrecognized status stays unknown rather than being
  // guessed at.
  if (kind === 'pending' || kind === undefined) {
    return unmetBlockers(ticket, plan).length > 0 ? 'blocked' : 'frontier';
  }
  return 'unknown';
}

export interface UnmetBlocker {
  number: number;
  /** Absent when the plan names a blocker it has no ticket for. */
  ticket?: Ticket;
}

/**
 * Blockers that are not yet complete — the reason a ticket is blocked rather than ready.
 *
 * A blocker the plan has no ticket for counts as unmet. It can never reach `complete`, so
 * treating it as satisfied would advertise the ticket as ready to start when the run would
 * refuse it.
 */
export function unmetBlockers(ticket: Ticket, plan: Plan): UnmetBlocker[] {
  const byNumber = new Map(plan.tickets.map((t) => [t.number, t]));
  return ticket.blockedBy
    .map((number) => ({ number, ticket: byNumber.get(number) }))
    .filter((b) => b.ticket === undefined || b.ticket.status?.kind !== 'complete');
}

/** Blocker numbers a plan names but has no ticket for — a real defect in the DAG. */
export function danglingBlockers(plan: Plan): number[] {
  const known = new Set(plan.tickets.map((t) => t.number));
  const missing = new Set<number>();
  for (const ticket of plan.tickets) {
    for (const n of ticket.blockedBy) if (!known.has(n)) missing.add(n);
  }
  return [...missing].sort((a, b) => a - b);
}

/**
 * The tickets `/drupal-run` would pick up next: `pending` with every blocker `complete`.
 * Lowest number first, which is the order the run itself takes them in.
 */
export function frontier(plan: Plan): Ticket[] {
  return plan.tickets
    .filter((t) => ticketState(t, plan) === 'frontier')
    .sort((a, b) => a.number - b.number);
}

export interface PlanProgress {
  complete: number;
  total: number;
  inProgress: number;
  failed: number;
}

export function planProgress(plan: Plan): PlanProgress {
  let complete = 0;
  let inProgress = 0;
  let failed = 0;
  for (const ticket of plan.tickets) {
    switch (ticket.status?.kind) {
      case 'complete':
        complete++;
        break;
      case 'in-progress':
        inProgress++;
        break;
      case 'failed':
        failed++;
        break;
      default:
        break;
    }
  }
  return { complete, total: plan.tickets.length, inProgress, failed };
}

/** Rolled-up plan state for the tree row and the status bar. */
export type PlanState =
  | 'complete'
  | 'in-progress'
  | 'failed'
  | 'ready'
  | 'drafting'
  | 'unticketed'
  | 'unknown';

/** How many of the plan table's tickets have a file yet — the drafting progress axis. */
export function ticketsWritten(plan: Plan): { written: number; total: number } {
  return {
    written: plan.tickets.filter((t) => t.file !== undefined).length,
    total: plan.tickets.length,
  };
}

export function planState(plan: Plan): PlanState {
  // `/drupal-tickets` writes plan.md first and flips it to `ready` once every ticket file
  // exists, so this is the one state that is true while another skill is mid-write.
  if (plan.declaredStatus?.kind === 'drafting') return 'drafting';
  if (!plan.planFile || plan.tickets.length === 0) return 'unticketed';

  const progress = planProgress(plan);
  if (progress.failed > 0) return 'failed';
  if (progress.inProgress > 0) return 'in-progress';
  if (progress.complete === progress.total) return 'complete';
  // A status outside the vocabulary ("done", "implemented") counts toward no bucket, so the
  // roll-up cannot tell finished from stalled. Guessing in-progress left a finished plan
  // spinning in the tree; say unknown, and the parser's problem row names the stray value.
  if (plan.tickets.some((t) => t.status?.kind === 'unknown')) return 'unknown';
  // Some complete, none in flight: a run that stalled between tickets.
  if (progress.complete > 0) return 'in-progress';

  // Nothing started. Only plan.md can distinguish "never run" from anything else.
  const declared = plan.declaredStatus?.kind;
  if (declared === 'in-progress') return 'in-progress';
  if (declared === 'ready' || declared === 'complete') return 'ready';
  return 'unknown';
}

/**
 * The four verification tiers a Drupal plan assigns. This repo's own plan puts a whole
 * sentence of prose in the same slot (`**Verification:**`), which crowds a tree row out for no
 * gain — so only a real tier is worth showing as a badge, and the prose belongs in a tooltip.
 */
/**
 * What a backlog candidate actually is right now.
 *
 * The backlog alone cannot say. `/drupal-improve` maintains three statuses forever — `open`,
 * `planned → docs/plans/{plan}/`, `rejected — {reason}` — and `planned` is terminal: a
 * candidate whose plan shipped months ago reads exactly like one whose plan starts tomorrow.
 * The missing fact is already on disk, in the plan the status points at, so it is derived here
 * rather than copied into the backlog where the two records would drift.
 */
export type CandidateState =
  | 'open' // needs a spec — the actionable state
  | 'in-flight' // planned, and that plan is still being written or run
  | 'shipped' // planned, and that plan is complete
  | 'elsewhere' // planned on another site, whose docs/plans/ this workspace cannot see
  | 'orphaned' // planned, but that plan is not in this workspace
  | 'settled' // rejected: decided against, never re-proposed
  | 'unknown';

/**
 * `site` is this workspace's DDEV project name. A `planned → … on <site>` status names the
 * site whose `docs/plans/` holds the plan; when that is some other site, the plan being absent
 * here is the expected state rather than a lost plan.
 */
export function candidateState(
  candidate: Candidate,
  plan: Plan | undefined,
  site?: string,
): CandidateState {
  switch (candidate.status?.kind) {
    case 'open':
      return 'open';
    case 'rejected':
      return 'settled';
    case 'planned':
      if (plan) return planState(plan) === 'complete' ? 'shipped' : 'in-flight';
      // Planned on a different site: the plan is where the status says it is, and whether it
      // shipped is on the package's issue, not anywhere this workspace can read. Nothing here
      // is waiting on it.
      if (candidate.planSite === 'elsewhere') return 'elsewhere';
      if (candidate.planSite && site && candidate.planSite !== site) return 'elsewhere';
      // A link to a plan that is not here — with no site token, or naming this very site — may
      // mean the plan was never written. Filing that under Done is exactly how it would stay
      // lost, so it stays in the live list. A workspace with no site contract cannot tell the
      // two apart, and keeps the warning.
      return 'orphaned';
    default:
      return 'unknown';
  }
}

/** Finished: no longer part of what still needs doing — here. */
export function isCandidateFinished(state: CandidateState): boolean {
  return state === 'shipped' || state === 'settled' || state === 'elsewhere';
}

/** Finished: a complete plan is history; everything else is live work. */
export function isPlanFinished(plan: Plan): boolean {
  return planState(plan) === 'complete';
}

const TIERS: ReadonlySet<string> = new Set(['lint', 'unit', 'config', 'visual']);

export function tierBadge(tier: string | undefined): string | undefined {
  const token = tier?.trim().toLowerCase();
  return token !== undefined && TIERS.has(token) ? token : undefined;
}

/**
 * `/drupal-run` accepts a plan whose status is `ready` or `in_progress`.
 *
 * A `drafting` plan is deliberately excluded: its ticket files are still being written, and
 * the run must not pick up a half-written plan.
 */
export function isRunnable(plan: Plan): boolean {
  if (!plan.planFile || plan.tickets.length === 0) return false;
  const state = planState(plan);
  return state === 'ready' || state === 'in-progress' || state === 'failed';
}

/**
 * `/drupal-tickets` accepts a spec whose `tickets/` is missing or empty — and also a plan left
 * `drafting` by an interrupted run of it, which is resumed rather than re-interviewed.
 */
export function isTicketable(plan: Plan): boolean {
  if (plan.specFile === undefined) return false;
  if (planState(plan) === 'drafting') return true;
  return plan.tickets.length === 0;
}
