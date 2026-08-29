/**
 * Print the tree as text, for a workspace path given on the command line.
 *
 * A development tool, not part of the extension's runtime — it imports only the model and the
 * scanner, never `vscode`, so the derived states can be checked against real plans without
 * launching an extension host:
 *
 *     node out/preview.js ~/Sites/augustAsh/wps
 */
import * as path from 'path';
import {
  candidateState,
  danglingBlockers,
  frontier,
  isCandidateFinished,
  isPlanFinished,
  isRunnable,
  isTicketable,
  planProgress,
  planState,
  ticketState,
  ticketsWritten,
  tierBadge,
  unmetBlockers,
} from './model';
import { scanWorkspace } from './scan';

async function main(): Promise<void> {
  const root = path.resolve(process.argv[2] ?? process.cwd());
  const workspace = await scanWorkspace(root);

  console.log(root);
  if (workspace.plans.length === 0 && workspace.backlogs.length === 0) {
    console.log('  (no plans or backlogs)');
    return;
  }

  const plansByName = new Map(workspace.plans.map((p) => [p.name, p]));

  if (workspace.plans.length > 0) {
    const done = workspace.plans.filter(isPlanFinished);
    console.log('\nPLANS');
    for (const plan of workspace.plans.filter((p) => !isPlanFinished(p))) {
      const state = planState(plan);
      const progress = planProgress(plan);
      const next = frontier(plan);
      const actions = [
        isRunnable(plan) ? '/drupal-run' : undefined,
        isTicketable(plan) ? '/drupal-tickets' : undefined,
      ].filter(Boolean);

      const written = ticketsWritten(plan);
      const summary =
        state === 'drafting'
          ? `writing tickets · ${written.written}/${written.total}`
          : plan.tickets.length === 0
            ? 'spec only — no tickets'
            : `${progress.complete}/${progress.total}` +
              (next.length > 0 && state !== 'complete'
                ? ` · next: ${next.map((t) => pad(t.number)).join(', ')}`
                : '');
      console.log(
        `  ${glyph(state)} ${plan.name}  [${state}] ${summary}` +
          (plan.issue ? `  #${plan.issue.number}` : '') +
          (actions.length > 0 ? `  → ${actions.join(', ')}` : ''),
      );

      for (const ticket of plan.tickets) {
        const tState = ticketState(ticket, plan);
        const bits: string[] = [];
        if (tState === 'unwritten') {
          bits.push('not written yet');
        } else if (tState === 'blocked') {
          bits.push(`blocked by ${unmetBlockers(ticket, plan).map((b) => pad(b.number)).join(', ')}`);
        } else if (tState === 'frontier') {
          bits.push('READY');
        }
        const tier = tierBadge(ticket.tier);
        if (tier) bits.push(tier);
        if (ticket.criteria.length > 0) {
          bits.push(`${ticket.criteria.filter((c) => c.checked).length}/${ticket.criteria.length}`);
        }
        if (ticket.statusSource === 'table') bits.push('status from table');
        if (ticket.isolated) bits.push('isolated');
        console.log(`      ${glyph(tState)} ${pad(ticket.number)}  ${elide(ticket.title, 58)}  ${bits.join(' · ')}`);
      }

      const dangling = danglingBlockers(plan);
      if (dangling.length > 0) {
        console.log(`      ! blockers with no ticket: ${dangling.map(pad).join(', ')}`);
      }
      for (const problem of plan.problems) console.log(`      ! ${problem}`);
    }
    if (done.length > 0) {
      console.log(`  ▸ Done (${done.length})   ${done.map((p) => p.name).join(', ')}`);
    }
  }

  if (workspace.backlogs.length > 0) {
    console.log('\nBACKLOG');
    for (const backlog of workspace.backlogs) {
      const stateOf = (c: (typeof backlog.candidates)[number]) =>
        candidateState(c, c.planLink ? plansByName.get(c.planLink) : undefined, workspace.site);
      // `elsewhere` is the one state whose useful detail is not the state name.
      const describe = (c: (typeof backlog.candidates)[number]) => {
        const state = stateOf(c);
        const label =
          state === 'elsewhere'
            ? c.planSite === 'elsewhere'
              ? 'planned elsewhere'
              : `planned on ${c.planSite}`
            : state;
        return c.issue ? `${label} #${c.issue.number}` : label;
      };
      const total = backlog.candidates.length;
      const live = backlog.candidates.filter((c) => !isCandidateFinished(stateOf(c)));
      const done = backlog.candidates.filter((c) => isCandidateFinished(stateOf(c)));
      const open = backlog.candidates.filter((c) => stateOf(c) === 'open').length;

      console.log(
        `  ${backlog.module}  ${live.length === 0 ? `all ${total} done` : `${open} open · ${total} total`}`,
      );
      for (const candidate of live) {
        const state = stateOf(candidate);
        const action =
          state === 'open'
            ? `  → /drupal-spec ${backlog.module} ${candidate.ordinal}`
            : candidate.planLink
              ? `  → ${candidate.planLink}`
              : '';
        console.log(
          `      #${candidate.ordinal}  ${elide(candidate.title, 56)}  [${describe(candidate)}] ${candidate.strength ?? ''}${action}`,
        );
      }
      if (done.length > 0) {
        console.log(
          `      ▸ Done (${done.length})   ${done.map((c) => `#${c.ordinal} ${describe(c)}`).join(', ')}`,
        );
      }
    }
  }
}

function glyph(state: string): string {
  switch (state) {
    case 'complete':
      return '✓';
    case 'in-progress':
      return '⟳';
    case 'failed':
      return '✗';
    case 'frontier':
      return '▶';
    case 'blocked':
      return '·';
    case 'ready':
      return '○';
    case 'drafting':
      return '✎';
    case 'unwritten':
      return '…';
    case 'unticketed':
      return '◇';
    default:
      return '?';
  }
}

function elide(value: string, budget: number): string {
  const clean = value.replace(/\s+/g, ' ').trim();
  return clean.length <= budget ? clean : `${clean.slice(0, budget - 1)}…`;
}

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
