import * as path from 'path';
import type { Ticket } from '../model';
import {
  findSection,
  findTitleLine,
  readCheckboxes,
  readMetaBlock,
  readSections,
  readTitle,
} from './meta';
import {
  parseBlockedBy,
  parseIsolated,
  parseStatus,
  parseTargets,
  parseTicketNumber,
} from './normalize';

/**
 * Parse one `tickets/NN-slug.md`.
 *
 * Generated tickets declare `**Tier:**` and `**Status:**`; this repo's own tickets declare
 * `**Verification:**` and **no status at all** — their status lives only in plan.md's table.
 * A ticket parsed without a status is not an error, and the caller fills it from the table.
 */
export function parseTicket(file: string, content: string): Ticket {
  const lines = content.split(/\r?\n/);
  const titleLine = findTitleLine(lines);
  const heading = readTitle(lines) ?? path.basename(file, '.md');
  const meta = readMetaBlock(lines, titleLine === -1 ? 0 : titleLine + 1);

  // The filename is the authoritative ordinal — the run globs the directory, and a heading can
  // disagree with the file it sits in. Fall back to the heading only when the name has none.
  const number =
    parseTicketNumber(path.basename(file)) ?? parseTicketNumber(heading) ?? 0;

  const sections = readSections(lines);
  const criteriaSection = findSection(sections, 'Acceptance criteria');
  const criteria = readCheckboxes(criteriaSection ? criteriaSection.body : lines);

  const status = parseStatus(meta.get('status'));

  return {
    number,
    title: stripLeadingNumber(heading),
    file,
    blockedBy: parseBlockedBy(meta.get('blocked by')),
    targets: parseTargets(meta.get('target')),
    tier: meta.get('tier') ?? meta.get('verification'),
    isolated: parseIsolated(meta.get('isolated')),
    status,
    statusSource: status ? 'ticket' : 'none',
    criteria,
  };
}

/** `10 — End-to-end trial` → `End-to-end trial`. The number is shown separately. */
function stripLeadingNumber(heading: string): string {
  return heading.replace(/^\s*\d+\s*[—–\-:.]\s*/, '').trim();
}
