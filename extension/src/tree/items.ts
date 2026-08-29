import * as path from 'path';
import * as vscode from 'vscode';
import {
  candidateState,
  danglingBlockers,
  frontier,
  isCandidateFinished,
  isRunnable,
  isTicketable,
  issueUrl,
  planProgress,
  planState,
  ticketsWritten,
  tierBadge,
  ticketState,
  unmetBlockers,
  type CandidateState,
  type IssueRef,
  type Plan,
  type PlanState,
  type Ticket,
  type TicketState,
} from '../model';
import type { Node } from './nodes';


const TICKET_ICON: Record<TicketState, { icon: string; color?: string }> = {
  complete: { icon: 'pass-filled', color: 'charts.green' },
  'in-progress': { icon: 'sync~spin', color: 'charts.blue' },
  failed: { icon: 'error', color: 'charts.red' },
  frontier: { icon: 'play', color: 'charts.yellow' },
  blocked: { icon: 'lock', color: 'disabledForeground' },
  pending: { icon: 'circle-outline', color: 'disabledForeground' },
  unwritten: { icon: 'ellipsis', color: 'disabledForeground' },
  unknown: { icon: 'question', color: 'disabledForeground' },
};

const PLAN_ICON: Record<PlanState, { icon: string; color?: string }> = {
  complete: { icon: 'pass-filled', color: 'charts.green' },
  'in-progress': { icon: 'sync~spin', color: 'charts.blue' },
  failed: { icon: 'error', color: 'charts.red' },
  ready: { icon: 'circle-large-outline', color: 'charts.yellow' },
  drafting: { icon: 'loading~spin', color: 'charts.purple' },
  unticketed: { icon: 'note', color: 'charts.purple' },
  unknown: { icon: 'question', color: 'disabledForeground' },
};

export function toTreeItem(node: Node): vscode.TreeItem {
  switch (node.kind) {
    case 'workspace':
      return collapsible(path.basename(node.workspace.root), node.id, true, {
        icon: 'root-folder',
        context: 'workspaceFolder',
      });

    case 'section':
      return collapsible(
        node.section === 'plans' ? 'Plans' : 'Backlog',
        node.id,
        true,
        { icon: node.section === 'plans' ? 'checklist' : 'lightbulb', context: 'section' },
      );

    case 'group': {
      const item = collapsible(node.label, node.id, false, {
        icon: 'archive',
        color: 'disabledForeground',
        context: 'group',
      });
      item.tooltip = 'Finished work, kept out of the way. Expand to reach any of it.';
      return item;
    }

    case 'plan':
      return planItem(node.plan, node.id);

    case 'ticket':
      return ticketItem(node.plan, node.ticket, node.id);

    case 'criterion': {
      const item = new vscode.TreeItem(
        node.criterion.text,
        vscode.TreeItemCollapsibleState.None,
      );
      item.id = node.id;
      item.iconPath = new vscode.ThemeIcon(
        node.criterion.checked ? 'check' : 'circle-large-outline',
        new vscode.ThemeColor(
          node.criterion.checked ? 'charts.green' : 'disabledForeground',
        ),
      );
      item.contextValue = 'criterion';
      item.tooltip = node.criterion.text;
      if (node.ticket.file) item.command = openCommand(node.ticket.file);
      return item;
    }

    case 'problems': {
      const item = collapsible(
        `${node.plan.problems.length} inconsistenc${node.plan.problems.length === 1 ? 'y' : 'ies'}`,
        node.id,
        false,
        { icon: 'warning', color: 'charts.orange', context: 'problems' },
      );
      return item;
    }

    case 'problem': {
      const item = new vscode.TreeItem(node.message, vscode.TreeItemCollapsibleState.None);
      item.id = node.id;
      item.tooltip = node.message;
      item.contextValue = 'problem';
      return item;
    }

    case 'backlog': {
      const total = node.backlog.candidates.length;
      const open = node.backlog.candidates.filter((c) => c.status?.kind === 'open').length;
      // "Live" is what decides whether this module is worth expanding: a candidate whose plan
      // is still running is not open, but it is not finished either.
      const live = node.backlog.candidates.filter(
        (c) =>
          !isCandidateFinished(candidateState(c, node.plans?.get(c.planLink ?? ''), node.site)),
      ).length;

      const item = collapsible(node.backlog.module, node.id, live > 0, {
        icon: 'package',
        context: 'backlogModule',
      });
      item.description = live === 0 ? `all ${total} done` : `${open} open · ${total} total`;
      item.tooltip = new vscode.MarkdownString(
        `**${node.backlog.module}** — improvement backlog\n\n` +
          (live === 0
            ? `All ${total} candidates are shipped or settled.\n\n`
            : `${open} of ${total} candidates still open, ${live} not yet finished.\n\n`) +
          `\`${vscode.workspace.asRelativePath(node.backlog.file)}\``,
      );
      item.command = openCommand(node.backlog.file);
      return item;
    }

    case 'candidate': {
      const c = node.candidate;
      const kind = c.status?.kind ?? 'unknown';
      const state = candidateState(c, node.plan, node.site);
      const item = new vscode.TreeItem(
        `#${c.ordinal}  ${c.title}`,
        vscode.TreeItemCollapsibleState.None,
      );
      item.id = node.id;
      item.description = withIssue(candidateDescription(c, state), c.issue);
      item.iconPath = candidateIcon(state, c.strength);
      // The status keeps driving the menus — the actions follow what the file says, while the
      // icon and the grouping follow what the plan makes of it.
      item.contextValue = ['candidate', kind, state, c.issue ? 'issue' : undefined]
        .filter(Boolean)
        .join(' ');
      item.tooltip = candidateTooltip(node.backlog.module, c, state, node.plan);
      item.command = openCommand(node.backlog.file, c.line);
      return item;
    }
  }
}

function planItem(plan: Plan, id: string): vscode.TreeItem {
  const state = planState(plan);
  const progress = planProgress(plan);
  const next = frontier(plan);

  const item = new vscode.TreeItem(
    plan.name,
    plan.tickets.length > 0
      ? state === 'complete'
        ? vscode.TreeItemCollapsibleState.Collapsed
        : vscode.TreeItemCollapsibleState.Expanded
      : vscode.TreeItemCollapsibleState.None,
  );
  item.id = id;

  const bits: string[] = [];
  if (state === 'drafting') {
    // While the tickets are being written, the useful number is how many exist, not how many
    // are done — they are all `pending` by definition.
    const { written, total } = ticketsWritten(plan);
    bits.push('writing tickets', `${written}/${total}`);
  } else if (state === 'unticketed') {
    bits.push('spec only — no tickets');
  } else {
    bits.push(`${progress.complete}/${progress.total}`);
    if (state === 'failed') bits.push('halted');
    else if (next.length > 0 && state !== 'complete') {
      bits.push(`next: ${next.map((t) => pad(t.number)).join(', ')}`);
    }
  }
  item.description = withIssue(bits.join(' · '), plan.issue);

  const { icon, color } = PLAN_ICON[state];
  item.iconPath = themeIcon(icon, color);
  item.contextValue = [
    'plan',
    state,
    isRunnable(plan) ? 'runnable' : undefined,
    isTicketable(plan) ? 'ticketable' : undefined,
    plan.issue ? 'issue' : undefined,
  ]
    .filter(Boolean)
    .join(' ');
  item.tooltip = planTooltip(plan, state, progress, next);
  item.command = openCommand(plan.planFile ?? plan.specFile ?? plan.dir);
  return item;
}

function ticketItem(plan: Plan, ticket: Ticket, id: string): vscode.TreeItem {
  const state = ticketState(ticket, plan);
  const item = new vscode.TreeItem(
    `${pad(ticket.number)}  ${ticket.title}`,
    ticket.criteria.length > 0
      ? vscode.TreeItemCollapsibleState.Collapsed
      : vscode.TreeItemCollapsibleState.None,
  );
  item.id = id;

  const bits: string[] = [];
  if (state === 'unwritten') {
    bits.push('not written yet');
  } else if (state === 'blocked') {
    bits.push(`blocked by ${unmetBlockers(ticket, plan).map((b) => pad(b.number)).join(', ')}`);
  } else if (state === 'frontier') {
    bits.push('ready');
  }
  const tier = tierBadge(ticket.tier);
  if (tier) bits.push(tier);
  if (ticket.criteria.length > 0) {
    const done = ticket.criteria.filter((c) => c.checked).length;
    if (done < ticket.criteria.length) bits.push(`${done}/${ticket.criteria.length}`);
  }
  if (ticket.isolated) bits.push('isolated');
  item.description = bits.join(' · ');

  const { icon, color } = TICKET_ICON[state];
  item.iconPath = themeIcon(icon, color);
  item.contextValue = ['ticket', state, ticket.isolated ? 'isolated' : undefined]
    .filter(Boolean)
    .join(' ');
  item.tooltip = ticketTooltip(plan, ticket, state);
  if (ticket.file) item.command = openCommand(ticket.file);
  return item;
}

function planTooltip(
  plan: Plan,
  state: PlanState,
  progress: ReturnType<typeof planProgress>,
  next: Ticket[],
): vscode.MarkdownString {
  const md = new vscode.MarkdownString();
  md.appendMarkdown(`**${plan.name}** — ${state}\n\n`);
  if (plan.objective) md.appendMarkdown(`${plan.objective}\n\n`);

  if (state === 'drafting') {
    const { written, total } = ticketsWritten(plan);
    md.appendMarkdown(
      `\`/drupal-tickets\` is writing this plan — ${written} of ${total} ticket files exist.\n\n` +
        'The table below was approved before writing started; rows without a file yet are ' +
        'expected. It becomes runnable when the last ticket lands and the status flips to ' +
        '`ready`.\n\n',
    );
  } else if (plan.tickets.length === 0) {
    md.appendMarkdown('A spec with no tickets yet.\n\n');
  } else {
    md.appendMarkdown(
      `${progress.complete} of ${progress.total} tickets complete` +
        (progress.inProgress ? `, ${progress.inProgress} in flight` : '') +
        (progress.failed ? `, ${progress.failed} failed` : '') +
        '.\n\n',
    );
    if (next.length > 0) {
      md.appendMarkdown(
        `**Ready to start:** ${next.map((t) => `${pad(t.number)} ${t.title}`).join('; ')}\n\n`,
      );
    }
  }
  if (plan.declaredStatus) {
    md.appendMarkdown(`plan.md declares \`${plan.declaredStatus.raw}\`.\n\n`);
  }
  if (plan.issue) md.appendMarkdown(`${issueLine(plan.issue)}\n\n`);
  const dangling = danglingBlockers(plan);
  if (dangling.length > 0) {
    md.appendMarkdown(
      `⚠ Blockers with no ticket: ${dangling.map(pad).join(', ')}.\n\n`,
    );
  }
  return md;
}

function ticketTooltip(plan: Plan, ticket: Ticket, state: TicketState): vscode.MarkdownString {
  const md = new vscode.MarkdownString();
  md.appendMarkdown(`**${pad(ticket.number)} — ${ticket.title}**\n\n`);
  md.appendMarkdown(`Status: \`${ticket.status?.raw ?? 'not declared'}\``);
  if (state === 'frontier') md.appendMarkdown(' — every blocker is complete, this is next.');
  md.appendMarkdown('\n\n');

  if (ticket.statusSource === 'table') {
    md.appendMarkdown('_Status read from the plan table; the ticket file declares none._\n\n');
  }
  if (ticket.tier) md.appendMarkdown(`Verified by: ${ticket.tier}\n\n`);
  if (ticket.targets.length > 0) md.appendMarkdown(`Target: ${ticket.targets.join(', ')}\n\n`);

  const unmet = unmetBlockers(ticket, plan);
  if (unmet.length > 0) {
    md.appendMarkdown('**Waiting on**\n\n');
    for (const blocker of unmet) {
      md.appendMarkdown(
        blocker.ticket
          ? `- ${pad(blocker.number)} ${blocker.ticket.title} (${blocker.ticket.status?.raw ?? 'no status'})\n`
          : `- ${pad(blocker.number)} — ⚠ no ticket with this number\n`,
      );
    }
    md.appendMarkdown('\n');
  }
  if (ticket.isolated) {
    md.appendMarkdown('_Isolated — the run may fan this out in parallel._\n\n');
  }
  if (!ticket.file) md.appendMarkdown('_In the plan table, but has no file._\n\n');
  return md;
}

function candidateTooltip(
  module: string,
  candidate: import('../model').Candidate,
  state: CandidateState,
  plan: Plan | undefined,
): vscode.MarkdownString {
  const md = new vscode.MarkdownString();
  md.appendMarkdown(`**#${candidate.ordinal} — ${candidate.title}**\n\n`);
  if (candidate.strength) md.appendMarkdown(`Strength: ${candidate.strength}\n\n`);

  // The backlog never records that a candidate shipped; the plan it names does. Say which
  // record each half of this came from, so the derivation is not mistaken for a stored field.
  if (state === 'shipped' && plan) {
    md.appendMarkdown(
      `**Shipped.** The backlog records it as planned; \`${plan.name}\` is complete.\n\n`,
    );
  } else if (state === 'in-flight' && plan) {
    md.appendMarkdown(`**In flight** as \`${plan.name}\` (${planState(plan)}).\n\n`);
  } else if (state === 'elsewhere') {
    // The plan is in another site's uncommitted docs/plans/, which this workspace cannot see.
    // Whether it shipped is on the package's issue; the extension links there and reads nothing.
    const where =
      candidate.planSite === 'elsewhere' ? '**Planned elsewhere**' : `**Planned on \`${candidate.planSite}\`**`;
    md.appendMarkdown(
      `${where} as \`${candidate.planLink}\`. Another site holds the ` +
        'plan; whether it shipped is recorded on the package issue, not here.\n\n',
    );
  } else if (state === 'orphaned') {
    md.appendMarkdown(
      `⚠ Points at \`docs/plans/${candidate.planLink}/\`, which is not in this workspace — ` +
        'it may never have been written.\n\n',
    );
  }

  if (candidate.status) {
    md.appendMarkdown(`Status: \`${candidate.status.raw}\``);
    if (candidate.status.detail) md.appendMarkdown(` — ${candidate.status.detail}`);
    md.appendMarkdown('\n\n');
  }
  if (candidate.issue) md.appendMarkdown(`${issueLine(candidate.issue)}\n\n`);
  if (candidate.friction) md.appendMarkdown(`**Friction.** ${candidate.friction}\n\n`);
  if (candidate.change) md.appendMarkdown(`**Change.** ${candidate.change}\n\n`);
  if (candidate.blastRadius) md.appendMarkdown(`**Blast radius.** ${candidate.blastRadius}\n\n`);
  if (candidate.status?.kind === 'open') {
    md.appendMarkdown(`Take it into a spec with \`/drupal-spec ${module} ${candidate.ordinal}\`.\n`);
  }
  return md;
}

/**
 * What a candidate's row says after its title.
 *
 * A candidate that produced a plan is best identified by *which* plan — that is the link the
 * backlog records and the one thing the row is asked for. Strength is the triage signal for
 * candidates still open and carries no information once one has been planned, so it gives up
 * the space.
 */
function candidateDescription(
  candidate: import('../model').Candidate,
  state: CandidateState,
): string {
  const plan = candidate.planLink;
  switch (state) {
    case 'shipped':
      return plan ? `shipped → ${plan}` : 'shipped';
    case 'in-flight':
      return plan ? `planned → ${plan}` : 'planned';
    case 'elsewhere':
      // The site is the useful fact: the plan name is unreachable from here anyway. An entry
      // pulled in from the package's issue only knows it was elsewhere.
      return candidate.planSite === 'elsewhere' ? 'planned elsewhere' : `planned on ${candidate.planSite}`;
    case 'orphaned':
      return `planned → ${plan} (not in this workspace)`;
    case 'settled':
      return candidate.status?.detail
        ? `rejected — ${elide(candidate.status.detail, 48)}`
        : 'rejected';
    case 'open':
      return ['open', candidate.strength].filter(Boolean).join(' · ');
    default:
      return [candidate.status?.raw, candidate.strength].filter(Boolean).join(' · ');
  }
}

function candidateIcon(state: CandidateState, strength: string | undefined): vscode.ThemeIcon {
  if (state === 'shipped') return themeIcon('pass-filled', 'charts.green');
  if (state === 'in-flight') return themeIcon('arrow-right', 'charts.blue');
  if (state === 'elsewhere') return themeIcon('link-external', 'disabledForeground');
  if (state === 'orphaned') return themeIcon('warning', 'charts.orange');
  if (state === 'settled') return themeIcon('circle-slash', 'disabledForeground');
  if (state !== 'open') return themeIcon('question', 'disabledForeground');

  // Open candidates are colored by how strongly the scan graded them.
  switch (strength?.trim().toLowerCase()) {
    case 'strong':
      return themeIcon('lightbulb-autofix', 'charts.yellow');
    case 'moderate':
    case 'worth exploring':
      return themeIcon('lightbulb', 'charts.foreground');
    default:
      return themeIcon('lightbulb', 'disabledForeground');
  }
}

function collapsible(
  label: string,
  id: string,
  expanded: boolean,
  opts: { icon: string; color?: string; context: string },
): vscode.TreeItem {
  const item = new vscode.TreeItem(
    label,
    expanded
      ? vscode.TreeItemCollapsibleState.Expanded
      : vscode.TreeItemCollapsibleState.Collapsed,
  );
  item.id = id;
  item.iconPath = themeIcon(opts.icon, opts.color);
  item.contextValue = opts.context;
  return item;
}

function themeIcon(icon: string, color?: string): vscode.ThemeIcon {
  return new vscode.ThemeIcon(icon, color ? new vscode.ThemeColor(color) : undefined);
}

/** `#N` on the end of a row's description, after whatever it already says. */
function withIssue(description: string, issue: IssueRef | undefined): string {
  if (!issue) return description;
  return [description, `#${issue.number}`].filter(Boolean).join(' · ');
}

function issueLine(issue: IssueRef): string {
  const url = issueUrl(issue);
  return `Issue: [${issue.slug}#${issue.number}](${url})`;
}

function openCommand(file: string, line?: number): vscode.Command {
  return {
    command: 'drupalPipeline.open',
    title: 'Open',
    arguments: [file, line],
  };
}

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

function elide(value: string, budget: number): string {
  const clean = value.replace(/\s+/g, ' ').trim();
  return clean.length <= budget ? clean : `${clean.slice(0, budget - 1)}…`;
}
