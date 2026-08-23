import * as path from 'path';
import type { Backlog, Candidate } from '../model';
import { plainText, readMetaBlock, readSections } from './meta';
import { parsePlanLink, parseStatus } from './normalize';

/**
 * Parse `docs/improvements/<module>.md`.
 *
 * Candidates have no ID field — `/drupal-spec <module> 3` means "the third `###` heading", so
 * the ordinal is positional and shifts if a candidate is inserted. That is the format's
 * behaviour, not a bug to route around here: the number this returns is the number that skill
 * will resolve.
 */
export function parseBacklog(file: string, content: string): Backlog {
  const lines = content.split(/\r?\n/);
  const candidates: Candidate[] = [];

  for (const section of readSections(lines)) {
    if (section.level !== 3) continue;
    // A candidate is entirely metadata: its `**Friction:**` and `**Change:**` values run for
    // paragraphs and may carry a fenced code block, so the block runs to the next heading
    // rather than stopping at the first blank line.
    const meta = readMetaBlock(section.body, 0, { toSectionEnd: true });
    const statusValue = meta.get('status');
    const status = parseStatus(statusValue);

    candidates.push({
      ordinal: candidates.length + 1,
      title: plainText(section.title),
      strength: meta.get('strength'),
      status,
      planLink: parsePlanLink(statusValue),
      where: meta.get('where'),
      friction: meta.get('friction'),
      change: meta.get('change'),
      blastRadius: meta.get('blast radius'),
      verifiedBy: meta.get('verified by'),
      line: section.headingLine,
    });
  }

  return { module: path.basename(file, '.md'), file, candidates };
}
