/**
 * Shared readers for the pipeline's markdown shape.
 *
 * Nothing the pipeline writes has frontmatter or a schema. Metadata is a run of
 * `**Key:** value` lines directly under a heading, terminated by a blank line, and a value
 * may wrap onto following lines. Prose further down the file uses the same bold-key styling
 * for emphasis (`**Deliberately not tested:** …`, `**Context.**`), so a reader that greps the
 * whole file for `**Key:**` picks up prose as metadata. Every reader here is therefore
 * anchored to a heading and stops at the first blank line.
 */

export interface MetaBlock {
  /** Keys lowercased with spaces collapsed, e.g. `blocked by`. Values keep their case. */
  get(key: string): string | undefined;
  has(key: string): boolean;
  keys(): string[];
}

const KEY_LINE = /^\*\*([^*:]+):\*\*[ \t]?(.*)$/;

class Meta implements MetaBlock {
  constructor(private readonly entries: Map<string, string>) {}
  get(key: string) {
    return this.entries.get(normalizeKey(key));
  }
  has(key: string) {
    return this.entries.has(normalizeKey(key));
  }
  keys() {
    return [...this.entries.keys()];
  }
}

export function normalizeKey(key: string): string {
  return key.trim().toLowerCase().replace(/\s+/g, ' ');
}

/**
 * Read the metadata block that begins at or after `start`.
 *
 * Leading blank lines are skipped. Reading stops at the first blank line or heading, so the
 * block is only ever the contiguous run immediately under a heading — never prose below it.
 * A line that does not open a new key is folded into the current key's value, which is how
 * wrapped values like the backlog's multi-line `Status:` survive intact.
 */
export function readMetaBlock(lines: string[], start = 0): MetaBlock {
  const entries = new Map<string, string>();
  let i = start;
  while (i < lines.length && lines[i].trim() === '') i++;

  let current: string | undefined;
  for (; i < lines.length; i++) {
    const line = lines[i];
    if (line.trim() === '' || line.startsWith('#')) break;

    const match = KEY_LINE.exec(line);
    if (match) {
      current = normalizeKey(match[1]);
      entries.set(current, match[2].trim());
      continue;
    }
    // A continuation of the value above. Anything before the first key is preamble prose.
    if (current) {
      const existing = entries.get(current) ?? '';
      entries.set(current, existing === '' ? line.trim() : `${existing} ${line.trim()}`);
    }
  }
  return new Meta(entries);
}

/** Index of the first line matching `# `, or -1. */
export function findTitleLine(lines: string[]): number {
  return lines.findIndex((l) => /^#\s+\S/.test(l));
}

/** The text of the first `# ` heading, without the marker. */
export function readTitle(lines: string[]): string | undefined {
  const i = findTitleLine(lines);
  return i === -1 ? undefined : lines[i].replace(/^#\s+/, '').trim();
}

export interface Section {
  /** Heading text without the `#` markers. */
  title: string;
  level: number;
  /** Line index of the heading itself. */
  headingLine: number;
  /** Body lines, excluding the heading. */
  body: string[];
  /** Line index the body starts at, so callers can report absolute positions. */
  bodyStart: number;
}

/**
 * Split a document into its headed sections. Fenced code blocks are skipped, so a `#` comment
 * inside a rollback snippet is not mistaken for a heading — plan.md run records contain
 * exactly that (`# config leg`).
 */
export function readSections(lines: string[]): Section[] {
  const sections: Section[] = [];
  let fence: string | undefined;
  let current: Section | undefined;

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const fenceMatch = /^\s*(```+|~~~+)/.exec(line);
    if (fenceMatch) {
      if (fence === undefined) fence = fenceMatch[1][0];
      else if (fenceMatch[1][0] === fence) fence = undefined;
      if (current) current.body.push(line);
      continue;
    }
    if (fence !== undefined) {
      if (current) current.body.push(line);
      continue;
    }

    const heading = /^(#{1,6})\s+(.*)$/.exec(line);
    if (heading) {
      current = {
        title: heading[2].trim(),
        level: heading[1].length,
        headingLine: i,
        body: [],
        bodyStart: i + 1,
      };
      sections.push(current);
      continue;
    }
    if (current) current.body.push(line);
  }
  return sections;
}

/** The first section whose title matches, case-insensitively. */
export function findSection(sections: Section[], title: string): Section | undefined {
  const wanted = title.trim().toLowerCase();
  return sections.find((s) => s.title.trim().toLowerCase() === wanted);
}

export interface TableRow {
  /** Cell values keyed by their normalized column header. */
  cells: Map<string, string>;
}

/**
 * Read the first GitHub-flavoured table out of `lines`, keyed by column header.
 *
 * Callers must look cells up **by header name**, never by index: `aro`'s own plan.md carries a
 * `Verification` column where generated plans carry `Tier`, and the columns are not in the
 * same order in both.
 */
export function readTable(lines: string[]): TableRow[] {
  let headerIndex = -1;
  for (let i = 0; i < lines.length - 1; i++) {
    if (!isTableLine(lines[i])) continue;
    if (isDelimiterRow(lines[i + 1])) {
      headerIndex = i;
      break;
    }
  }
  if (headerIndex === -1) return [];

  const headers = splitRow(lines[headerIndex]).map(normalizeKey);
  const rows: TableRow[] = [];
  for (let i = headerIndex + 2; i < lines.length; i++) {
    if (!isTableLine(lines[i])) break;
    const values = splitRow(lines[i]);
    const cells = new Map<string, string>();
    headers.forEach((header, index) => cells.set(header, (values[index] ?? '').trim()));
    rows.push({ cells });
  }
  return rows;
}

function isTableLine(line: string): boolean {
  return line.trimStart().startsWith('|');
}

function isDelimiterRow(line: string): boolean {
  return isTableLine(line) && /^\s*\|[\s:|-]+\|\s*$/.test(line) && line.includes('-');
}

function splitRow(line: string): string[] {
  const trimmed = line.trim().replace(/^\|/, '').replace(/\|$/, '');
  const cells: string[] = [];
  let cell = '';
  let inCode = false;
  for (let i = 0; i < trimmed.length; i++) {
    const ch = trimmed[i];
    if (ch === '`') inCode = !inCode;
    if (ch === '\\' && trimmed[i + 1] === '|') {
      cell += '|';
      i++;
      continue;
    }
    // A pipe inside `code` is content — ticket titles carry them.
    if (ch === '|' && !inCode) {
      cells.push(cell.trim());
      cell = '';
      continue;
    }
    cell += ch;
  }
  cells.push(cell.trim());
  return cells;
}

export interface Criterion {
  text: string;
  checked: boolean;
}

/** Read `- [ ]` / `- [x]` items. Used for acceptance criteria, the run's second progress axis. */
export function readCheckboxes(lines: string[]): Criterion[] {
  const items: Criterion[] = [];
  let fence: string | undefined;
  for (const line of lines) {
    const fenceMatch = /^\s*(```+|~~~+)/.exec(line);
    if (fenceMatch) {
      if (fence === undefined) fence = fenceMatch[1][0];
      else if (fenceMatch[1][0] === fence) fence = undefined;
      continue;
    }
    if (fence !== undefined) continue;

    const match = /^\s*[-*+]\s+\[([ xX])\]\s+(.*)$/.exec(line);
    if (match) items.push({ text: match[2].trim(), checked: match[1].toLowerCase() === 'x' });
  }
  return items;
}

/** Strip markdown link syntax, inline code ticks and bold, for display in a tree label. */
export function plainText(value: string): string {
  return value
    .replace(/\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/`([^`]*)`/g, '$1')
    .replace(/\*\*([^*]*)\*\*/g, '$1')
    .replace(/\*([^*]*)\*/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
}
