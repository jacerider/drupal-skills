/**
 * Status vocabularies, and the tolerances a schemaless format demands.
 *
 * Three item types use three vocabularies, and they do not agree on a separator: a plan says
 * `in_progress`, a ticket says `in-progress`. Everything here normalizes for comparison while
 * keeping the raw string for display, and passes unrecognized values through untouched — a
 * status the pipeline grows tomorrow must render as itself rather than be coerced or dropped.
 */

export type StatusKind =
  | 'pending'
  | 'in-progress'
  | 'complete'
  | 'failed'
  | 'ready'
  | 'drafting'
  | 'open'
  | 'planned'
  | 'rejected'
  | 'unknown';

const KNOWN: ReadonlySet<string> = new Set([
  'pending',
  'in-progress',
  'complete',
  'failed',
  'ready',
  // A plan whose ticket files are being written right now: `/drupal-tickets` writes plan.md
  // first with this status and flips it to `ready` once every ticket exists.
  'drafting',
  'open',
  'planned',
  'rejected',
]);

export interface Status {
  /** Comparable form: lowercased, `_` folded to `-`. `unknown` when unrecognized. */
  kind: StatusKind;
  /** Exactly what the file said, for display. */
  raw: string;
  /** Free text after the status token — the backlog's `planned → …` / `rejected — …` tails. */
  detail?: string;
}

/**
 * Parse a `**Status:**` value.
 *
 * Backlog values carry a free-text tail after an arrow or dash, sometimes wrapped over several
 * lines. The leading token is the status; everything after it is detail worth keeping but not
 * worth interpreting.
 */
export function parseStatus(value: string | undefined): Status | undefined {
  const raw = value?.trim();
  if (!raw) return undefined;

  // The status token is sometimes written with emphasis (`**rejected** — …`). Unwrap a
  // *matched* pair at the very start and nothing else: emphasis inside the tail carries
  // meaning the author put there (`planned → … — **the reporting half only.**`).
  //
  // This is a separate step rather than optional markers in the regex below, because `\w`
  // includes `_` — and it has to, since a plan writes `in_progress`. Folded into one pattern,
  // `__planned__` captures `planned__` and fails to match any known status.
  const unwrapped = raw.replace(/^([*_]{1,3})(.+?)\1/s, '$2').trim();

  const match = /^([A-Za-z][\w-]*)\s*(?:[—–\-→>:]+\s*(.*))?$/s.exec(unwrapped);
  if (!match) return { kind: 'unknown', raw };

  const token = match[1].toLowerCase().replace(/_/g, '-');
  const detail = match[2]?.trim() || undefined;
  return {
    kind: KNOWN.has(token) ? (token as StatusKind) : 'unknown',
    raw: detail ? match[1] : raw,
    detail,
  };
}

/** Fold a status token for comparison without building a full Status. */
export function statusKind(value: string | undefined): StatusKind {
  return parseStatus(value)?.kind ?? 'unknown';
}

/**
 * How far through a ticket a status is, for comparing two records of the same ticket.
 *
 * `/drupal-run` writes the ticket file at every transition but only rewrites `plan.md`'s row
 * on success (SKILL.md steps 3, 5 and 6). The table is a completion log, so a ticket file
 * that is *ahead* of the table is the normal state of every ticket in flight and of every
 * failed one — not a disagreement. Only the table running ahead of the file means something
 * went wrong. `undefined` for statuses that carry no progress, which never compare.
 */
export function progressRank(kind: StatusKind): number | undefined {
  switch (kind) {
    case 'pending':
      return 0;
    case 'in-progress':
    case 'failed':
      return 1;
    case 'complete':
      return 2;
    default:
      return undefined;
  }
}

/**
 * Parse a `**Blocked by:**` value into ticket numbers.
 *
 * Values name each blocker as `NN (title)`, and titles contain commas, colons and digits of
 * their own — `03 (The dev path: a signal exit is not a failure, a failed dev server is), 04
 * (…)`. Splitting on commas mis-parses those, so parenthesised titles are removed first and
 * the numbers read from what is left. `None — can start immediately.` and the table's `—`
 * both yield no numbers, which is the correct answer for both.
 */
export function parseBlockedBy(value: string | undefined): number[] {
  if (!value) return [];
  const trimmed = value.trim();
  if (trimmed === '' || /^(none|—|–|-|n\/a)\b/i.test(trimmed)) return [];

  let stripped = trimmed;
  let previous: string;
  do {
    previous = stripped;
    stripped = stripped.replace(/\([^()]*\)/g, ' ');
  } while (stripped !== previous);

  const numbers = stripped.match(/\d+/g);
  if (!numbers) return [];
  return [...new Set(numbers.map((n) => parseInt(n, 10)))].sort((a, b) => a - b);
}

/** Split a `**Target:**` value into repository names. */
export function parseTargets(value: string | undefined): string[] {
  if (!value) return [];
  return value
    .split(/,(?![^(]*\))/)
    .map((t) => t.replace(/`/g, '').trim())
    .filter((t) => t !== '' && t !== '—' && t !== '-');
}

/** `**Isolated:** yes` — the only tag `/drupal-run` may fan out in parallel. */
export function parseIsolated(value: string | undefined): boolean {
  return /^(yes|true)\b/i.test(value?.trim() ?? '');
}

/** Pull `<name>` out of a `docs/plans/<name>/` reference, for backlog `planned → …` links. */
export function parsePlanLink(value: string | undefined): string | undefined {
  if (!value) return undefined;
  return /docs\/plans\/([A-Za-z0-9._-]+)/.exec(value)?.[1];
}

/**
 * The site a `planned → docs/plans/<name>/ on <site>` status was planned on, or the literal
 * `elsewhere` for `planned → docs/plans/<name>/ elsewhere`.
 *
 * A plan lives in one site's uncommitted `docs/plans/`, but the backlog that names it can be
 * read from any site that installs the package. A site's own `/drupal-spec` records *which*
 * site on the status tail, as the DDEV project name; an entry pulled in from the package's
 * GitHub issue reads `elsewhere` instead, because the issues never name a site (the package
 * repositories are public). The token has to follow the plan link directly: `on` is an
 * ordinary word further down the free-text tail (`… was blocked on docs/plans/…`), and reading
 * it from anywhere in the tail would invent a site out of prose.
 */
export function parsePlanSite(value: string | undefined): string | undefined {
  if (!value) return undefined;
  const match = /docs\/plans\/[A-Za-z0-9._-]+\/?`?\s+(?:on\s+([A-Za-z0-9_-]+)|(elsewhere)\b)/.exec(value);
  return match?.[1] ?? match?.[2];
}

/** `owner/name#N` — the GitHub issue on the package repo, as an `**Issue:**` line records it. */
export function parseIssueRef(value: string | undefined): { slug: string; number: number } | undefined {
  const match = /^\s*`?\s*([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)#(\d+)\s*`?\s*$/.exec(value ?? '');
  if (!match) return undefined;
  return { slug: match[1], number: parseInt(match[2], 10) };
}

/** `01-site-contract.md` / `# 01 — Title` → 1. */
export function parseTicketNumber(value: string): number | undefined {
  const match = /^\s*#*\s*(\d+)/.exec(value);
  return match ? parseInt(match[1], 10) : undefined;
}
