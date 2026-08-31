import * as assert from 'assert/strict';
import * as path from 'path';
import { test } from 'node:test';
import {
  candidateState,
  danglingBlockers,
  frontier,
  isCandidateFinished,
  issueUrl,
  planProgress,
  planState,
  isRunnable,
  isTicketable,
  ticketState,
  ticketsWritten,
  type Plan,
} from '../model';
import { readCheckboxes, readMetaBlock, readTable } from '../parse/meta';
import {
  parseBlockedBy,
  parseIssueRef,
  parsePlanSite,
  parseStatus,
  parseTargets,
  parseTicketNumber,
} from '../parse/normalize';
import { parseDdevProject, scanBacklogs, scanPlan, scanPlans, scanSite, scanWorkspace } from '../scan';

const FIXTURES = path.resolve(__dirname, '../../test-fixtures');
const ARO = path.join(FIXTURES, 'aro');
const WPS = path.join(FIXTURES, 'wps');
const SYNTHETIC = path.join(FIXTURES, 'synthetic');

const plan = (root: string, name: string) =>
  scanPlan(path.join(root, 'docs', 'plans', name)).then((p) => {
    assert.ok(p, `expected to parse ${name}`);
    return p;
  });

const byNumber = (p: Plan, n: number) => {
  const ticket = p.tickets.find((t) => t.number === n);
  assert.ok(ticket, `expected ticket ${n} in ${p.name}`);
  return ticket;
};

// ---------------------------------------------------------------- normalize

test('parseBlockedBy: "None — can start immediately." is no blockers, not a failure', () => {
  assert.deepEqual(parseBlockedBy('None — can start immediately.'), []);
  assert.deepEqual(parseBlockedBy('—'), []);
  assert.deepEqual(parseBlockedBy(''), []);
  assert.deepEqual(parseBlockedBy(undefined), []);
});

test('parseBlockedBy: commas inside blocker titles do not split the list', () => {
  // Real value from neo-build-exit-codes ticket 06.
  const value =
    '03 (The dev path: a signal exit is not a failure, a failed dev server is), ' +
    '04 (The compiled-versions stamp only on success; the unlock always), ' +
    '05 (The browser-test guard refuses an unreadable status)';
  assert.deepEqual(parseBlockedBy(value), [3, 4, 5]);
});

test('parseBlockedBy: digits inside a blocker title are not read as blockers', () => {
  assert.deepEqual(parseBlockedBy('01 (Ticket 07 is not a blocker here)'), [1]);
});

test('parseStatus: the two separators fold together, the raw string survives', () => {
  assert.equal(parseStatus('in_progress')?.kind, 'in-progress');
  assert.equal(parseStatus('in-progress')?.kind, 'in-progress');
  assert.equal(parseStatus('in_progress')?.raw, 'in_progress');
});

test('parseStatus: an unknown status round-trips instead of being coerced', () => {
  const status = parseStatus('marinating');
  assert.equal(status?.kind, 'unknown');
  assert.equal(status?.raw, 'marinating');
});

test('parseStatus: a backlog tail is split off but kept', () => {
  const status = parseStatus('planned → docs/plans/neo-build-preparer/ (spec 2026-08-22)');
  assert.equal(status?.kind, 'planned');
  assert.equal(status?.raw, 'planned');
  assert.match(status?.detail ?? '', /^docs\/plans\/neo-build-preparer\//);

  const rejected = parseStatus('rejected — the interview killed it');
  assert.equal(rejected?.kind, 'rejected');
  assert.equal(rejected?.detail, 'the interview killed it');
});

test('parseTargets and parseTicketNumber', () => {
  assert.deepEqual(parseTargets('neo_build, wps'), ['neo_build', 'wps']);
  assert.deepEqual(parseTargets('aro (this repo) and `~/.claude/skills/`'), [
    'aro (this repo) and ~/.claude/skills/',
  ]);
  assert.equal(parseTicketNumber('06-preparer-service.md'), 6);
  assert.equal(parseTicketNumber('# 10 — End-to-end trial'), 10);
});

test('parseIssueRef: owner/name#N, with or without the backticks the skills sometimes add', () => {
  assert.deepEqual(parseIssueRef('jacerider/neo_image#12'), { slug: 'jacerider/neo_image', number: 12 });
  assert.deepEqual(parseIssueRef('  `jacerider/neo_image#7`  '), { slug: 'jacerider/neo_image', number: 7 });
  // Half a reference is no reference: a bare number cannot name a repository, and a repository
  // with no number is not an issue.
  assert.equal(parseIssueRef('#12'), undefined);
  assert.equal(parseIssueRef('jacerider/neo_image'), undefined);
  assert.equal(parseIssueRef('neo_image#12'), undefined);
  assert.equal(parseIssueRef(''), undefined);
  assert.equal(parseIssueRef(undefined), undefined);
});

test('parsePlanSite: the word after `on` directly behind the plan link, and nothing else', () => {
  assert.equal(parsePlanSite('planned → docs/plans/neo-image-alt-text/ on wps'), 'wps');
  assert.equal(parsePlanSite('planned → `docs/plans/neo-image-alt-text/` on wps — note'), 'wps');
  assert.equal(parsePlanSite('planned → docs/plans/neo-image-alt-text on wps (#12)'), 'wps');
  assert.equal(parsePlanSite('docs/plans/x/ on my-site_2'), 'my-site_2');
  assert.equal(parsePlanSite('planned → docs/plans/neo-image-alt-text/ elsewhere (#12)'), 'elsewhere');
  assert.equal(parsePlanSite('planned → docs/plans/a/ (elsewhere in the tail)'), undefined);

  // No token, no site — including the real wps value, which says `on` further down the tail
  // (`was blocked on docs/plans/…`). That is prose, not a site.
  assert.equal(parsePlanSite('planned → docs/plans/neo-image-alt-text/ (spec 2026-08-22)'), undefined);
  assert.equal(
    parsePlanSite('planned → docs/plans/a/ (spec 2026-08-22; was blocked on docs/plans/b/, which completed)'),
    undefined,
  );
  assert.equal(parsePlanSite('planned → docs/plans/a/ (spec 2026-08-22) on wps'), undefined);
  assert.equal(parsePlanSite('open'), undefined);
  assert.equal(parsePlanSite(undefined), undefined);
});

test('issueUrl points at the issue on github.com', () => {
  assert.equal(
    issueUrl({ slug: 'jacerider/neo_image', number: 12 }),
    'https://github.com/jacerider/neo_image/issues/12',
  );
});

// --------------------------------------------------------------------- meta

test('readMetaBlock stops at the blank line, so prose bold is not read as metadata', () => {
  const lines = [
    '# 01 — Title',
    '',
    '**Blocked by:** None — can start immediately.',
    '**Status:** complete',
    '',
    '## What to build',
    '',
    '**Deliberately not tested:** that the two paths now 404.',
  ];
  const meta = readMetaBlock(lines, 1);
  assert.deepEqual(meta.keys(), ['blocked by', 'status']);
  assert.equal(meta.has('deliberately not tested'), false);
});

test('readMetaBlock: the strict mode still stops before prose styled like metadata', () => {
  // A ticket puts a short block under its `#`, then `##` sections of prose that use the same
  // bold-key styling for emphasis. Reading to the section end here would swallow it.
  const lines = [
    '**Status:** complete',
    '',
    'Loose prose that is not metadata.',
    '',
    '**Deliberately not tested:** that the two paths now 404.',
  ];
  assert.deepEqual(readMetaBlock(lines, 0).keys(), ['status']);
  // The lenient mode is opt-in, and reads the lot — which is why only backlogs use it.
  assert.deepEqual(readMetaBlock(lines, 0, { toSectionEnd: true }).keys(), [
    'status',
    'deliberately not tested',
  ]);
});

test('readMetaBlock: a fence protects blank lines and #-comments inside a value', () => {
  const lines = [
    '**Friction:** the loop dispatches by name:',
    '',
    '```php',
    '',
    '# not a heading',
    'foreach ($x as $k) {}',
    '```',
    '',
    'and the key is dropped silently.',
    '**Status:** open',
  ];
  const meta = readMetaBlock(lines, 0, { toSectionEnd: true });
  assert.equal(meta.get('status'), 'open');
  assert.match(meta.get('friction') ?? '', /foreach/);
  assert.match(meta.get('friction') ?? '', /dropped silently/);
});

test('readMetaBlock: the rule between candidates is not folded into the last value', () => {
  // A candidate is read to its section end, and the `---` separating it from the next one is
  // the last line of that section. With `Status:` last its free-text tail hid the fold; an
  // `Issue:` line last has an exact shape, and `owner/name#12 ---` is not it.
  const lines = [
    '**Status:** planned → docs/plans/x/ on wps',
    '**Issue:** jacerider/neo_image#12',
    '',
    '---',
  ];
  const meta = readMetaBlock(lines, 0, { toSectionEnd: true });
  assert.equal(meta.get('issue'), 'jacerider/neo_image#12');
  assert.equal(meta.get('status'), 'planned → docs/plans/x/ on wps');
});

test('readMetaBlock folds a wrapped value into one string', () => {
  const lines = [
    '**Status:** planned → docs/plans/neo-build-tailwind-stylesheet/ (spec 2026-08-22; was blocked on',
    'docs/plans/neo-build-preparer/, which completed the same day — ticket-writing can start).',
  ];
  const meta = readMetaBlock(lines, 0);
  assert.match(meta.get('status') ?? '', /was blocked on docs\/plans\/neo-build-preparer\//);
});

test('readTable keys by header, so both column shapes read the same way', () => {
  const tier = readTable([
    '| # | Ticket | Blocked by | Target | Tier | Status |',
    '|---|---|---|---|---|---|',
    '| 01 | A | — | pkg | unit | complete |',
  ]);
  const verification = readTable([
    '| # | Ticket | Blocked by | Target | Verification | Status |',
    '|---|--------|-----------|--------|--------------|--------|',
    '| 01 | A | — | aro | Fixture shell tests | complete |',
  ]);
  assert.equal(tier[0].cells.get('tier'), 'unit');
  assert.equal(verification[0].cells.get('verification'), 'Fixture shell tests');
  assert.equal(tier[0].cells.get('status'), verification[0].cells.get('status'));
});

test('readTable keeps a pipe that lives inside inline code', () => {
  const rows = readTable([
    '| # | Ticket | Status |',
    '|---|---|---|',
    '| 01 | Handle `a | b` unions | pending |',
  ]);
  assert.equal(rows[0].cells.get('ticket'), 'Handle `a | b` unions');
});

test('readCheckboxes ignores checkboxes inside a fenced block', () => {
  const items = readCheckboxes([
    '- [x] real',
    '```',
    '- [ ] example in a code sample',
    '```',
    '- [ ] also real',
  ]);
  assert.deepEqual(
    items.map((i) => [i.text, i.checked]),
    [
      ['real', true],
      ['also real', false],
    ],
  );
});

// ------------------------------------------------- the two real table shapes

test('aro: the Verification-column plan parses, and its tickets declare no status', async () => {
  const p = await plan(ARO, 'drupal-pipeline');
  assert.equal(p.name, 'drupal-pipeline');
  assert.equal(p.tickets.length, 15);
  assert.deepEqual(p.problems, []);

  // Every ticket file here omits `**Status:**`; the plan table is the only ledger.
  assert.equal(byNumber(p, 10).statusSource, 'table');
  assert.equal(byNumber(p, 10).status?.kind, 'pending');
  // `Verification` stands in for `Tier` in this repo's own plan. Both the file and the table
  // carry one and they differ; the file wins, as it does for every other field.
  assert.equal(
    byNumber(p, 2).tier,
    'A fixture suite of frontmatter files covering valid, invalid, and malformed cases, run as a shell test.',
  );
  // Status is the field that genuinely falls back here: no ticket file declares one, so
  // every ticket takes it from the table.
  assert.ok(p.tickets.every((t) => t.statusSource === 'table'));
  assert.ok(p.tickets.every((t) => t.tier !== undefined));
});

test('aro: the frontier is ticket 10 alone, as plan.md says in prose', async () => {
  const p = await plan(ARO, 'drupal-pipeline');
  assert.deepEqual(
    frontier(p).map((t) => t.number),
    [10],
  );
  // 12, 13 and 14 are pending but blocked behind the trial.
  for (const n of [12, 13, 14]) {
    assert.equal(ticketState(byNumber(p, n), p), 'blocked', `ticket ${n}`);
  }
});

test('wps: the Tier-column plan parses, and its tickets carry their own status', async () => {
  const p = await plan(WPS, 'neo-build-preparer');
  assert.equal(p.tickets.length, 8);
  assert.deepEqual(p.problems, []);
  assert.equal(byNumber(p, 6).statusSource, 'ticket');
  assert.equal(byNumber(p, 6).tier, 'unit');
  assert.deepEqual(byNumber(p, 6).blockedBy, [4, 5]);
  assert.deepEqual(byNumber(p, 1).targets, ['neo_build', 'wps']);

  assert.equal(planState(p), 'complete');
  assert.deepEqual(planProgress(p), { complete: 8, total: 8, inProgress: 0, failed: 0 });
  assert.deepEqual(frontier(p), []);
});

test('wps: an in-flight plan reports its running ticket and its next ones', async () => {
  const p = await plan(WPS, 'neo-build-exit-codes');
  assert.equal(planState(p), 'in-progress');
  assert.equal(ticketState(byNumber(p, 2), p), 'in-progress');
  // 03, 04 and 05 all wait on 02; 06 waits on all three.
  assert.deepEqual(frontier(p), []);
  for (const n of [3, 4, 5, 6]) {
    assert.equal(ticketState(byNumber(p, n), p), 'blocked', `ticket ${n}`);
  }
  assert.ok(isRunnable(p));
});

test('acceptance criteria are read as the second progress axis', async () => {
  const p = await plan(WPS, 'neo-build-preparer');
  const ticket = byNumber(p, 6);
  assert.ok(ticket.criteria.length > 0);
  assert.ok(ticket.criteria.every((c) => c.checked));
});

// ------------------------------------------------------- states off the disk

test('a spec with no tickets is ticketable, not runnable', async () => {
  const p = await plan(WPS, 'neo-build-hidden-state');
  assert.equal(p.planFile, undefined);
  assert.equal(p.tickets.length, 0);
  assert.equal(planState(p), 'unticketed');
  assert.ok(isTicketable(p));
  assert.equal(isRunnable(p), false);
  // spec.md's own status stands in when there is no plan.md.
  assert.equal(p.declaredStatus?.kind, 'ready');
  assert.match(p.objective ?? '', /render path an owner/);
});

test('a halted run: the ticket file beats the plan table', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(byNumber(p, 2).status?.kind, 'failed');
  assert.equal(planState(p), 'failed');
  assert.ok(isRunnable(p));
});

test('the table trailing the file is the run working normally, not a problem', async () => {
  // /drupal-run marks a ticket in-progress and failed in its file only; plan.md's row moves
  // when a ticket *succeeds*. So the table trailing is how every ticket in flight looks.
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(byNumber(p, 2).status?.kind, 'failed'); // table still says in-progress
  assert.equal(
    p.problems.some((m) => /Ticket 02/.test(m)),
    false,
    `a trailing table must be silent, got ${JSON.stringify(p.problems)}`,
  );

  // The same holds for a live run: file in-progress, table pending.
  const live = await plan(WPS, 'neo-build-exit-codes');
  assert.equal(
    live.problems.some((m) => /plan table/.test(m)),
    false,
    `got ${JSON.stringify(live.problems)}`,
  );
});

test('the table running ahead of the file is reported — it can only be a bad write', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(byNumber(p, 7).status?.kind, 'pending');
  assert.ok(
    p.problems.some((m) => /Ticket 07: the plan table says complete, but the ticket file says pending/.test(m)),
    `expected the backwards case to be reported, got ${JSON.stringify(p.problems)}`,
  );
});

test('a halted run: an unknown status stays unknown, a ghost blocker is reported', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(ticketState(byNumber(p, 5), p), 'unknown');
  assert.equal(byNumber(p, 5).status?.raw, 'marinating');
  assert.ok(
    p.problems.some((m) => /Ticket 05: status "marinating" is not a run status/.test(m)),
    `expected the stray status to be reported, got ${JSON.stringify(p.problems)}`,
  );
  assert.deepEqual(danglingBlockers(p), [99]);
  // A blocker with no ticket can never be complete, so 04 stays blocked rather than
  // being offered as work that is ready to start.
  assert.equal(ticketState(byNumber(p, 4), p), 'blocked');
});

test('a halted run: a table row with no ticket file is kept and flagged', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  const ticket = byNumber(p, 6);
  assert.equal(ticket.file, undefined);
  assert.equal(ticket.title, 'Sixth, in the table with no file');
  assert.ok(p.problems.some((m) => /Ticket 06 is in the plan table but has no file/.test(m)));
});

test('a finished run that wrote a synonym: flagged and unknown, never spinning', async () => {
  // The neo-icon-normalizer-tests trial: every ticket done, two files saying "done" and
  // "implemented" — the roll-up read it as a stalled run and spun forever.
  const p = await plan(SYNTHETIC, 'synonym-finished');
  assert.equal(planState(p), 'unknown');
  assert.equal(ticketState(byNumber(p, 2), p), 'unknown');
  assert.ok(
    p.problems.some((m) => /Ticket 02: status "done" is not a run status/.test(m)),
    `expected the synonym to be reported, got ${JSON.stringify(p.problems)}`,
  );
});

test('a failed ticket blocks what follows it', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(ticketState(byNumber(p, 3), p), 'blocked');
});

// ------------------------------------------- a plan mid-way through ticketing

test('a plan being written reports what exists, not what is done', async () => {
  const p = await plan(SYNTHETIC, 'being-written');
  assert.equal(p.declaredStatus?.kind, 'drafting');
  assert.equal(planState(p), 'drafting');
  assert.deepEqual(ticketsWritten(p), { written: 2, total: 4 });
  // Every ticket is `pending` by definition while drafting, so the done count says nothing.
  assert.equal(planProgress(p).complete, 0);
});

test('a plan being written is offered to /drupal-tickets, never to /drupal-run', async () => {
  const p = await plan(SYNTHETIC, 'being-written');
  assert.equal(isRunnable(p), false, 'the run must not pick up a half-written plan');
  assert.ok(isTicketable(p), 'resuming an interrupted ticketing is the useful action');
});

test('rows awaiting their file are not offered as ready to start', async () => {
  const p = await plan(SYNTHETIC, 'being-written');
  assert.equal(ticketState(byNumber(p, 3), p), 'unwritten');
  assert.equal(ticketState(byNumber(p, 4), p), 'unwritten');
  // 01 has a file and no blockers, so it is genuinely the frontier-to-be.
  assert.equal(ticketState(byNumber(p, 1), p), 'frontier');
  assert.equal(ticketState(byNumber(p, 2), p), 'blocked');
});

test('a table row with no file is silent while drafting, reported once ready', async () => {
  const drafting = await plan(SYNTHETIC, 'being-written');
  assert.deepEqual(
    drafting.problems,
    [],
    `a plan mid-write must be quiet, got ${JSON.stringify(drafting.problems)}`,
  );

  // The same shape in a finished plan is a real defect.
  const halted = await plan(SYNTHETIC, 'halted-run');
  assert.ok(halted.problems.some((m) => /Ticket 06 is in the plan table but has no file/.test(m)));
});

// ------------------------------------------------------------------ scanning

test('scanning a workspace finds every plan and backlog under docs/', async () => {
  const ws = await scanWorkspace(WPS);
  assert.deepEqual(
    ws.plans.map((p) => p.name),
    [
      'neo-build-exit-codes',
      'neo-build-flat-declarations',
      'neo-build-hidden-state',
      'neo-build-preparer',
      'neo-font-dead-injections',
      'neo-font-declaration-refusal',
      'neo-font-role-resolver',
      'neo-font-selector-collision',
      'neo-font-settings-injection',
      'neo-font-test-suite',
    ],
  );
  assert.deepEqual(
    ws.backlogs.map((b) => b.module),
    ['neo_build', 'neo_font'],
  );
});

test('backlog candidates are numbered by position, the way /drupal-spec addresses them', async () => {
  const [backlog] = await scanBacklogs(WPS);
  assert.equal(backlog.module, 'neo_build');
  assert.ok(backlog.candidates.length >= 8);
  // Ordinals are positional and gapless — that is exactly what `/drupal-spec <module> <n>`
  // resolves, so a gap here would send the skill to the wrong candidate.
  assert.deepEqual(
    backlog.candidates.map((c) => c.ordinal),
    backlog.candidates.map((_, i) => i + 1),
  );

  const first = backlog.candidates[0];
  assert.equal(first.title, 'The prepare step lives inside a Drush command');
  assert.equal(first.strength, 'Strong');
  assert.equal(first.status?.kind, 'planned');
  assert.equal(first.planLink, 'neo-build-preparer');

  const stillOpen = backlog.candidates.filter((c) => c.status?.kind === 'open');
  assert.deepEqual(
    stillOpen.map((c) => c.ordinal),
    [10, 11],
  );
});

test('a candidate value may span blank lines and a fenced code block', async () => {
  // Candidate #10's `**Friction:**` carries a PHP snippet, so `**Status:** open` sits twenty
  // lines and two blank lines below the first key. Stopping at the first blank line lost it,
  // and an unparsed status meant the candidate offered no action at all.
  const [backlog] = await scanBacklogs(WPS);
  const tenth = backlog.candidates.find((c) => c.ordinal === 10);
  assert.ok(tenth);
  assert.equal(tenth.status?.kind, 'open');
  assert.equal(tenth.strength, 'Moderate');
  assert.match(tenth.friction ?? '', /method_exists/, 'the fenced snippet belongs to Friction');
  assert.ok(tenth.change, 'keys after the fence must still be read');
  assert.ok(tenth.verifiedBy);

  // Nothing below the candidate leaks into it: the next heading still ends the block.
  assert.doesNotMatch(tenth.status?.raw ?? '', /\s/);
});

test('every candidate in a real backlog parses to a known status', async () => {
  const [backlog] = await scanBacklogs(WPS);
  const unknown = backlog.candidates.filter((c) => c.status?.kind === 'unknown' || !c.status);
  assert.deepEqual(
    unknown.map((c) => c.ordinal),
    [],
    'an unparsed status silently strips a candidate of its actions',
  );
});

// ------------------------------------------------ candidates that are not

test('a `### Batch` record is not a candidate', async () => {
  // /drupal-backlog appends `### Batch — {module}, {date}` under `## Batches` after every
  // batch run. Counting those as candidates adds a phantom per run — and worse, one landing
  // mid-file would renumber every candidate below it, which is what `/drupal-spec <module>
  // <n>` resolves against.
  const backlogs = await scanBacklogs(WPS);
  const neoFont = backlogs.find((b) => b.module === 'neo_font');
  assert.ok(neoFont);
  assert.equal(neoFont.candidates.length, 8);
  assert.equal(
    neoFont.candidates.some((c) => /^Batch —/.test(c.title)),
    false,
  );
});

test('every candidate in every real backlog has a status and a gapless ordinal', async () => {
  for (const backlog of await scanBacklogs(WPS)) {
    assert.deepEqual(
      backlog.candidates.map((c) => c.ordinal),
      backlog.candidates.map((_, i) => i + 1),
      `${backlog.module} ordinals must be gapless`,
    );
    const unreadable = backlog.candidates.filter((c) => (c.status?.kind ?? 'unknown') === 'unknown');
    assert.deepEqual(
      unreadable.map((c) => c.ordinal),
      [],
      `${backlog.module}: an unparsed status strips a candidate of its actions and its grouping`,
    );
  }
});

test('a status token written with emphasis still reads', async () => {
  assert.equal(parseStatus('**rejected** — it relocates 36 lines')?.kind, 'rejected');
  assert.equal(parseStatus('*open*')?.kind, 'open');
  assert.equal(parseStatus('__planned__ → docs/plans/x/')?.kind, 'planned');

  // Emphasis inside the tail is the author's, and carries meaning — it must survive.
  const planned = parseStatus('planned → docs/plans/x/ — **the reporting half only.** The rest…');
  assert.equal(planned?.kind, 'planned');
  assert.match(planned?.detail ?? '', /\*\*the reporting half only\.\*\*/);
});

// ------------------------------------------- what a candidate actually is now

test('a candidate is shipped when the plan it names is complete', async () => {
  const workspace = await scanWorkspace(WPS);
  const plans = new Map(workspace.plans.map((p) => [p.name, p]));
  const backlog = workspace.backlogs.find((b) => b.module === 'neo_font')!;
  const state = (n: number) => {
    const c = backlog.candidates.find((x) => x.ordinal === n)!;
    return candidateState(c, c.planLink ? plans.get(c.planLink) : undefined);
  };

  // #1 → neo-font-role-resolver, which is complete.
  assert.equal(state(1), 'shipped');
  // #6 → neo-font-dead-injections, which is still running.
  assert.equal(state(6), 'in-flight');
  // #7 and #8 are rejected — one of them written `**rejected**`.
  assert.equal(state(7), 'settled');
  assert.equal(state(8), 'settled');
});

test('a candidate naming a plan that is not here is orphaned, and never counted as done', async () => {
  const workspace = await scanWorkspace(WPS);
  const plans = new Map(workspace.plans.map((p) => [p.name, p]));
  const backlog = workspace.backlogs.find((b) => b.module === 'neo_build')!;
  const third = backlog.candidates.find((c) => c.ordinal === 3)!;

  assert.equal(third.status?.kind, 'planned');
  assert.equal(plans.has(third.planLink!), false, 'fixture: that plan is deliberately absent');
  assert.equal(candidateState(third, undefined), 'orphaned');
  // The plan may never have been written; filing it under Done is how it would stay lost.
  assert.equal(isCandidateFinished('orphaned'), false);
});

test('finished means shipped, settled or planned elsewhere — nothing else', () => {
  assert.equal(isCandidateFinished('shipped'), true);
  assert.equal(isCandidateFinished('settled'), true);
  // Nothing in this workspace is waiting on a plan another site holds.
  assert.equal(isCandidateFinished('elsewhere'), true);
  assert.equal(isCandidateFinished('open'), false);
  assert.equal(isCandidateFinished('in-flight'), false);
  assert.equal(isCandidateFinished('orphaned'), false);
  assert.equal(isCandidateFinished('unknown'), false);
});

test('a backlog with no candidates is not shown at all', async () => {
  const backlogs = await scanBacklogs(SYNTHETIC);
  assert.equal(backlogs.some((b) => b.module === 'empty_module'), false);
  assert.deepEqual(
    backlogs.map((b) => b.module),
    ['neo_image'],
  );
});

// ------------------------------------------ the cross-site record: issue and site

test('the site contract yields the DDEV project name, and nothing else is read from it', async () => {
  assert.equal(await scanSite(SYNTHETIC), 'coss');
  assert.equal((await scanWorkspace(SYNTHETIC)).site, 'coss');
  // The wps fixture carries no contract; that is not an error, only the absence of a token.
  assert.equal(await scanSite(WPS), undefined);
  assert.equal((await scanWorkspace(WPS)).site, undefined);

  assert.equal(parseDdevProject('## Site\n\n- **DDEV project:** `wps`\n- **Docroot:** `web`\n'), 'wps');
  assert.equal(parseDdevProject('- **DDEV project:** wps'), 'wps');
  assert.equal(parseDdevProject('# Site contract\n\nNo site block.\n'), undefined);
});

test('a candidate reads its issue and the site its plan was written on', async () => {
  const [backlog] = await scanBacklogs(SYNTHETIC);
  assert.equal(backlog.module, 'neo_image');
  const [first, second, third, fourth] = backlog.candidates;

  assert.deepEqual(first.issue, { slug: 'jacerider/neo_image', number: 12 });
  assert.equal(first.planLink, 'neo-image-alt-text');
  assert.equal(first.planSite, 'wps');

  // Backticks around the link and the issue are tolerated, as they are for the link today.
  assert.deepEqual(second.issue, { slug: 'jacerider/neo_image', number: 7 });
  assert.equal(second.planLink, 'halted-run');
  assert.equal(second.planSite, 'coss');

  // The pre-issue shape parses exactly as before: a link, no site, no issue.
  assert.equal(third.planLink, 'neo-image-single-source');
  assert.equal(third.planSite, undefined);
  assert.equal(third.issue, undefined);
  assert.equal(fourth.status?.kind, 'open');
  assert.equal(fourth.issue, undefined);
});

test('a plan reads its issue from plan.md, and the candidate that produced it names the same one', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.deepEqual(p.issue, { slug: 'jacerider/neo_image', number: 7 });
  const [backlog] = await scanBacklogs(SYNTHETIC);
  assert.deepEqual(backlog.candidates[1].issue, p.issue);

  // A plan with no `**Issue:**` line, and a spec-only plan with no plan.md at all.
  assert.equal((await plan(SYNTHETIC, 'being-written')).issue, undefined);
  assert.equal((await plan(WPS, 'neo-build-hidden-state')).issue, undefined);
});

test('planned on another site is elsewhere; the same link with no site token is still orphaned', async () => {
  const workspace = await scanWorkspace(SYNTHETIC);
  const plans = new Map(workspace.plans.map((p) => [p.name, p]));
  const [backlog] = workspace.backlogs;
  const [first, second, third] = backlog.candidates;
  assert.equal(workspace.site, 'coss');

  // #1 is planned on wps; the plan is in wps's docs/plans/, so its absence here is expected.
  assert.equal(plans.has(first.planLink!), false, 'fixture: that plan is deliberately absent');
  assert.equal(candidateState(first, undefined, workspace.site), 'elsewhere');
  // #2 is planned on this very site, and the plan is here — the site token changes nothing.
  assert.equal(candidateState(second, plans.get(second.planLink!), workspace.site), 'in-flight');
  // #3 names no site, so a missing plan is still the warning it always was.
  assert.equal(candidateState(third, undefined, workspace.site), 'orphaned');
});

test('without a site token of its own, a workspace keeps calling a missing plan orphaned', async () => {
  const [backlog] = await scanBacklogs(SYNTHETIC);
  const [first] = backlog.candidates;
  assert.equal(first.planSite, 'wps');
  // No contract here: it cannot know whether it is wps, so it cannot rule the plan out.
  assert.equal(candidateState(first, undefined, undefined), 'orphaned');
  // A contract saying this *is* wps, and no plan: the plan should be here and is not.
  assert.equal(candidateState(first, undefined, 'wps'), 'orphaned');
  // A local plan always wins over the token, whatever site it names.
  const local = await plan(SYNTHETIC, 'halted-run');
  assert.equal(candidateState(first, local, 'coss'), 'in-flight');
});

test('a workspace with nothing to show scans clean rather than throwing', async () => {
  const ws = await scanWorkspace(path.join(FIXTURES, 'does-not-exist'));
  assert.deepEqual(ws.plans, []);
  assert.deepEqual(ws.backlogs, []);
});

test('a plan directory holding neither a plan nor a spec is skipped', async () => {
  const plans = await scanPlans(path.join(FIXTURES, 'does-not-exist'));
  assert.deepEqual(plans, []);
});
