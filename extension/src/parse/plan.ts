import * as path from 'path';
import type { Plan, Ticket } from '../model';
import { findSection, findTitleLine, plainText, readMetaBlock, readSections, readTable, readTitle } from './meta';
import {
  parseBlockedBy,
  parseIssueRef,
  parseStatus,
  parseTargets,
  parseTicketNumber,
  progressRank,
} from './normalize';
import { parseTicket } from './ticket';

export interface PlanInput {
  /** Absolute path to the plan directory. Its basename is the plan name the skills take. */
  dir: string;
  planFile?: string;
  planContent?: string;
  specFile?: string;
  specContent?: string;
  tickets: { file: string; content: string }[];
}

/**
 * Assemble a plan from its directory's files.
 *
 * The ticket files are the ledger. `/drupal-run` writes them at every transition but rewrites
 * plan.md's row only when a ticket succeeds, so the table is a completion log that trails the
 * files by design — a running ticket reads `in-progress` in its file and `pending` in the
 * table, and a failed one never reaches the table at all. Where both declare a status the
 * file wins, silently; only the table running *ahead* of a file is reported. Where only the
 * table has one, as in this repo's own plan, the table supplies it.
 */
export function parsePlan(input: PlanInput): Plan {
  const problems: string[] = [];
  const name = path.basename(input.dir);

  const fromFiles = new Map<number, Ticket>();
  for (const { file, content } of input.tickets) {
    const ticket = parseTicket(file, content);
    if (fromFiles.has(ticket.number)) {
      problems.push(`Two ticket files claim number ${pad(ticket.number)}.`);
      continue;
    }
    fromFiles.set(ticket.number, ticket);
  }

  const planLines = input.planContent?.split(/\r?\n/) ?? [];
  const sections = readSections(planLines);
  const titleLine = findTitleLine(planLines);
  const meta = input.planContent ? readMetaBlock(planLines, titleLine + 1) : undefined;

  const fromTable = new Map<number, TableTicket>();
  const ticketsSection = findSection(sections, 'Tickets');
  if (ticketsSection) {
    for (const row of readTable(ticketsSection.body)) {
      const raw = row.cells.get('#') ?? '';
      const number = parseTicketNumber(raw);
      if (number === undefined) continue;
      fromTable.set(number, {
        number,
        title: plainText(row.cells.get('ticket') ?? ''),
        blockedBy: parseBlockedBy(row.cells.get('blocked by')),
        targets: parseTargets(row.cells.get('target')),
        // Generated plans carry `Tier`; this repo's own carries `Verification`.
        tier: row.cells.get('tier') || row.cells.get('verification') || undefined,
        status: row.cells.get('status'),
      });
    }
  }

  const declaredStatus = parseStatus(meta?.get('status')) ?? parseSpecStatus(input.specContent);
  const drafting = declaredStatus?.kind === 'drafting';

  const numbers = [...new Set([...fromFiles.keys(), ...fromTable.keys()])].sort((a, b) => a - b);
  const tickets: Ticket[] = numbers.map((number) => {
    const file = fromFiles.get(number);
    const row = fromTable.get(number);

    if (!file && row) {
      // While `/drupal-tickets` is writing, plan.md's table is complete and the ticket files
      // are still arriving. Rows without files are the expected state, not a defect.
      if (!drafting) {
        problems.push(`Ticket ${pad(number)} is in the plan table but has no file.`);
      }
      return {
        number,
        title: row.title,
        blockedBy: row.blockedBy,
        targets: row.targets,
        tier: row.tier,
        isolated: false,
        status: parseStatus(row.status),
        statusSource: row.status ? 'table' : 'none',
        criteria: [],
      };
    }
    if (file && !row) {
      if (input.planContent) {
        problems.push(`Ticket ${pad(number)} has a file but is not in the plan table.`);
      }
      return file;
    }

    const merged = { ...file! };
    if (!merged.status && row!.status) {
      merged.status = parseStatus(row!.status);
      merged.statusSource = 'table';
    } else if (merged.status && row!.status) {
      // The run rewrites plan.md's row only when a ticket succeeds, so the table trailing the
      // file is how a ticket in flight — or a failed one — is supposed to look. Only the
      // table claiming progress the ticket file does not have is worth reporting.
      const tableStatus = parseStatus(row!.status);
      const tableRank = tableStatus ? progressRank(tableStatus.kind) : undefined;
      const fileRank = progressRank(merged.status.kind);
      if (tableRank !== undefined && fileRank !== undefined && tableRank > fileRank) {
        problems.push(
          `Ticket ${pad(number)}: the plan table says ${tableStatus!.kind}, but the ticket file says ${merged.status.kind}. ` +
            `The table only advances when a ticket succeeds, so it should never be ahead — the file wins.`,
        );
      }
    }
    if (merged.blockedBy.length === 0 && row!.blockedBy.length > 0) merged.blockedBy = row!.blockedBy;
    if (merged.targets.length === 0) merged.targets = row!.targets;
    if (!merged.tier) merged.tier = row!.tier;
    if (!merged.title) merged.title = row!.title;
    return merged;
  });

  for (const ticket of tickets) {
    if (ticket.status?.kind === 'unknown') {
      problems.push(
        `Ticket ${pad(ticket.number)}: status "${ticket.status.raw}" is not a run status ` +
          `(pending | in-progress | complete | failed), so its progress cannot be counted.`,
      );
    }
  }

  return {
    name,
    dir: input.dir,
    planFile: input.planFile,
    specFile: input.specFile,
    declaredStatus,
    objective: readObjective(meta?.get('objective'), sections, input.specContent),
    issue: parseIssueRef(meta?.get('issue')),
    tickets,
    problems,
  };
}

interface TableTicket {
  number: number;
  title: string;
  blockedBy: number[];
  targets: string[];
  tier?: string;
  status?: string;
}

/** A specced-but-unticketed plan has no plan.md; spec.md's own status stands in. */
function parseSpecStatus(specContent: string | undefined) {
  if (!specContent) return undefined;
  const lines = specContent.split(/\r?\n/);
  return parseStatus(readMetaBlock(lines, findTitleLine(lines) + 1).get('status'));
}

/**
 * The objective, wherever this plan keeps it: a `**Objective:**` metadata line (this repo's
 * own plan), an `## Objective` section (generated plans), or the spec's title when neither
 * exists yet.
 */
function readObjective(
  metaValue: string | undefined,
  sections: ReturnType<typeof readSections>,
  specContent: string | undefined,
): string | undefined {
  if (metaValue) return plainText(metaValue);

  const section = findSection(sections, 'Objective');
  if (section) {
    const text = section.body.join('\n').trim();
    if (text) return plainText(text);
  }
  if (specContent) {
    const title = readTitle(specContent.split(/\r?\n/));
    if (title) return plainText(title.replace(/^Spec:\s*/i, ''));
  }
  return undefined;
}

function pad(n: number): string {
  return String(n).padStart(2, '0');
}
