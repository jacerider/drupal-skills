import * as assert from 'assert/strict';
import * as path from 'path';
import { test } from 'node:test';
import {
  danglingBlockers,
  frontier,
  planProgress,
  planState,
  isRunnable,
  isTicketable,
  ticketState,
  type Plan,
} from '../model';
import { readCheckboxes, readMetaBlock, readTable } from '../parse/meta';
import {
  parseBlockedBy,
  parseStatus,
  parseTargets,
  parseTicketNumber,
} from '../parse/normalize';
import { scanBacklogs, scanPlan, scanPlans, scanWorkspace } from '../scan';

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

test('a halted run: the ticket file beats the plan table, and says so', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(byNumber(p, 2).status?.kind, 'failed');
  assert.ok(
    p.problems.some((m) => /Ticket 02: file says failed, plan table says in-progress/.test(m)),
    `expected a contradiction problem, got ${JSON.stringify(p.problems)}`,
  );
  assert.equal(planState(p), 'failed');
  assert.ok(isRunnable(p));
});

test('a halted run: an unknown status stays unknown, a ghost blocker is reported', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(ticketState(byNumber(p, 5), p), 'unknown');
  assert.equal(byNumber(p, 5).status?.raw, 'marinating');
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

test('a failed ticket blocks what follows it', async () => {
  const p = await plan(SYNTHETIC, 'halted-run');
  assert.equal(ticketState(byNumber(p, 3), p), 'blocked');
});

// ------------------------------------------------------------------ scanning

test('scanning a workspace finds every plan and backlog under docs/', async () => {
  const ws = await scanWorkspace(WPS);
  assert.deepEqual(
    ws.plans.map((p) => p.name),
    ['neo-build-exit-codes', 'neo-build-hidden-state', 'neo-build-preparer'],
  );
  assert.deepEqual(
    ws.backlogs.map((b) => b.module),
    ['neo_build'],
  );
});

test('backlog candidates are numbered by position, the way /drupal-spec addresses them', async () => {
  const [backlog] = await scanBacklogs(WPS);
  assert.equal(backlog.module, 'neo_build');
  assert.equal(backlog.candidates.length, 8);
  assert.deepEqual(
    backlog.candidates.map((c) => c.ordinal),
    [1, 2, 3, 4, 5, 6, 7, 8],
  );

  const first = backlog.candidates[0];
  assert.equal(first.title, 'The prepare step lives inside a Drush command');
  assert.equal(first.strength, 'Strong');
  assert.equal(first.status?.kind, 'planned');
  assert.equal(first.planLink, 'neo-build-preparer');

  const stillOpen = backlog.candidates.filter((c) => c.status?.kind === 'open');
  assert.deepEqual(
    stillOpen.map((c) => c.ordinal),
    [7, 8],
  );
});

test('a backlog with no candidates is not shown at all', async () => {
  const backlogs = await scanBacklogs(SYNTHETIC);
  assert.deepEqual(backlogs, []);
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
