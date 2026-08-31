/* eslint-disable @typescript-eslint/no-explicit-any */
import * as assert from 'assert/strict';
import Module from 'module';
import * as path from 'path';
import { test } from 'node:test';
import { createStub, type Recorder } from './vscode-stub';

const FIXTURES = path.resolve(__dirname, '../../test-fixtures');
const PACKAGE = require('../../package.json');

/**
 * Load the extension with `vscode` stubbed, and activate it against the given fixture roots.
 *
 * The module cache is cleared each time so every case gets a fresh provider — the tree keeps
 * per-instance state and would otherwise leak between tests.
 */
async function activateWith(roots: string[]): Promise<{
  recorder: Recorder;
  provider: any;
  subscriptions: { dispose(): any }[];
}> {
  const { vscode, recorder } = createStub(roots);

  const load = (Module as any)._load;
  (Module as any)._load = function (request: string, ...rest: any[]) {
    if (request === 'vscode') return vscode;
    return load.call(this, request, ...rest);
  };

  for (const key of Object.keys(require.cache)) {
    if (key.includes(`${path.sep}out${path.sep}`) && !key.includes('test')) {
      delete require.cache[key];
    }
  }

  try {
    const extension = require('../extension');
    const subscriptions: { dispose(): any }[] = [];
    await extension.activate({ subscriptions });
    return { recorder, provider: recorder.treeView.treeDataProvider, subscriptions };
  } finally {
    (Module as any)._load = load;
  }
}

/** Walk the whole tree, building a TreeItem for every node, and return them flattened. */
function walk(provider: any, node?: any, depth = 0): { depth: number; node: any; item: any }[] {
  const out: { depth: number; node: any; item: any }[] = [];
  for (const child of provider.getChildren(node)) {
    out.push({ depth, node: child, item: provider.getTreeItem(child) });
    out.push(...walk(provider, child, depth + 1));
  }
  return out;
}

test('activate registers exactly the commands package.json declares', async () => {
  const { recorder, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const declared = PACKAGE.contributes.commands.map((c: any) => c.command).sort();
  const registered = [...recorder.commands.keys()].sort();

  for (const command of declared) {
    assert.ok(registered.includes(command), `${command} is declared but not registered`);
  }
  // `drupalPipeline.open` backs every row's click and is intentionally undeclared, so it stays
  // out of the command palette.
  assert.ok(registered.includes('drupalPipeline.open'));
  assert.deepEqual(
    registered.filter((c) => !declared.includes(c)),
    ['drupalPipeline.open'],
  );
  for (const disposable of subscriptions) disposable.dispose();
});

test('activate watches every pipeline path, per workspace folder', async () => {
  const { recorder, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const patterns = recorder.watchers.map((w) => w.pattern.pattern).sort();
  assert.deepEqual(patterns, [
    'docs/improvements/*.md',
    'docs/plans/*/plan.md',
    'docs/plans/*/spec.md',
    'docs/plans/*/tickets/*.md',
  ]);
  for (const disposable of subscriptions) disposable.dispose();
});

test('every node in a real workspace builds a TreeItem', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  assert.ok(nodes.length > 40, `expected a populated tree, got ${nodes.length} nodes`);

  for (const { node, item } of nodes) {
    assert.ok(item.label, `node ${node.id} has no label`);
    assert.equal(item.id, node.id, 'TreeItem id must match the node id');
    assert.ok(item.iconPath || node.kind === 'problem', `node ${node.id} has no icon`);
  }

  // Ids are what keeps expansion stable across a refresh, so they must be unique.
  const ids = nodes.map((n) => n.node.id);
  assert.equal(new Set(ids).size, ids.length, 'duplicate node ids');
  for (const disposable of subscriptions) disposable.dispose();
});

test('the tree shows the derived states, and the run action only where it applies', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);

  const inFlight = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-exit-codes');
  assert.ok(inFlight);
  assert.match(inFlight.item.contextValue, /\brunnable\b/);
  assert.match(String(inFlight.item.description), /1\/6/);

  const done = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-preparer');
  assert.ok(done);
  assert.doesNotMatch(done.item.contextValue, /\brunnable\b/);

  const unticketed = nodes.find(
    (n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-hidden-state',
  );
  assert.ok(unticketed);
  assert.match(unticketed.item.contextValue, /\bticketable\b/);

  // 02 is running and everything else waits behind it, directly or transitively.
  const ticket = (n: number) =>
    nodes.find(
      (x) =>
        x.node.kind === 'ticket' &&
        x.node.plan.name === 'neo-build-exit-codes' &&
        x.node.ticket.number === n,
    );
  assert.equal(ticket(1)!.item.iconPath.id, 'pass-filled');
  assert.equal(ticket(2)!.item.iconPath.id, 'sync~spin');
  for (const n of [3, 4, 5, 6]) assert.equal(ticket(n)!.item.iconPath.id, 'lock', `ticket ${n}`);
  assert.match(String(ticket(4)!.item.description), /blocked by 02/);
  assert.match(String(ticket(6)!.item.description), /blocked by 03, 04, 05/);
  for (const disposable of subscriptions) disposable.dispose();
});

test('a ticket whose blockers are all complete is drawn as the frontier', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'aro')]);
  const nodes = walk(provider);
  const ticket = (n: number) =>
    nodes.find((x) => x.node.kind === 'ticket' && x.node.ticket.number === n)!;

  // Ticket 10 is the only one with every blocker complete; 12, 13 and 14 wait on it.
  assert.equal(ticket(10).item.iconPath.id, 'play');
  assert.match(String(ticket(10).item.description), /^ready/);
  for (const n of [12, 13, 14]) assert.equal(ticket(n).item.iconPath.id, 'lock', `ticket ${n}`);

  // No ticket file here declares a status, so it comes from the plan table — and the tooltip
  // says so rather than presenting it as the file's own.
  assert.match(ticket(10).item.tooltip.value, /Status read from the plan table/);
  for (const disposable of subscriptions) disposable.dispose();
});

test('the status bar reports the plan in flight', async () => {
  const { recorder, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  assert.equal(recorder.statusBar.visible, true);
  assert.match(recorder.statusBar.text, /neo-build-exit-codes 1\/6/);
  for (const disposable of subscriptions) disposable.dispose();
});

test('launch actions prefill a new session and never send it', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);

  const plan = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-exit-codes')!;
  await recorder.commands.get('drupalPipeline.runPlan')!(plan.node);
  assert.deepEqual(recorder.prompts, ['/drupal-run neo-build-exit-codes']);

  const unticketed = nodes.find(
    (n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-hidden-state',
  )!;
  await recorder.commands.get('drupalPipeline.ticketPlan')!(unticketed.node);
  assert.equal(recorder.prompts[1], '/drupal-tickets neo-build-hidden-state');

  const candidate = nodes.find((n) => n.node.kind === 'candidate' && n.node.candidate.ordinal === 10)!;
  assert.equal(candidate.node.candidate.status?.kind, 'open');
  await recorder.commands.get('drupalPipeline.specCandidate')!(candidate.node);
  assert.equal(recorder.prompts[2], '/drupal-spec neo_build 10');

  const backlog = nodes.find((n) => n.node.kind === 'backlog')!;
  await recorder.commands.get('drupalPipeline.improve')!(backlog.node);
  assert.equal(recorder.prompts[3], '/drupal-improve neo_build');

  // Every launch went through the prefill command, never the terminal.
  const launches = recorder.executed.filter((e) => e.command.startsWith('claude-vscode.'));
  assert.equal(launches.length, 4);
  assert.ok(launches.every((e) => e.command === 'claude-vscode.editor.open'));
  assert.ok(launches.every((e) => e.args[0] === undefined), 'sessionId must be undefined');
  for (const disposable of subscriptions) disposable.dispose();
});

test('every candidate can be specced, whatever its status', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  const candidate = (n: number) =>
    nodes.find((x) => x.node.kind === 'candidate' && x.node.candidate.ordinal === n)!;

  // An open one goes straight through — the primary flow.
  await recorder.commands.get('drupalPipeline.specCandidate')!(candidate(11).node);
  assert.deepEqual(recorder.prompts, ['/drupal-spec neo_build 11']);
  assert.equal(recorder.warnings.length, 0);

  // One that already produced a plan asks first, and dismissing it does nothing.
  const planned = candidate(1);
  assert.equal(planned.node.candidate.status?.kind, 'planned');
  await recorder.commands.get('drupalPipeline.specCandidate')!(planned.node);
  assert.equal(recorder.prompts.length, 1, 'a dismissed dialog must not launch anything');
  assert.match(recorder.warnings[0], /already planned as neo-build-preparer/);

  // Confirming launches the same prompt the user asked for.
  recorder.answerWarningWith = 'Spec it again';
  await recorder.commands.get('drupalPipeline.specCandidate')!(planned.node);
  assert.equal(recorder.prompts[1], '/drupal-spec neo_build 1');

  // Choosing the other button reveals the plan instead of launching.
  recorder.answerWarningWith = 'Go to the plan';
  await recorder.commands.get('drupalPipeline.specCandidate')!(planned.node);
  assert.equal(recorder.prompts.length, 2);
  assert.equal(recorder.treeView.revealed.at(-1).node.plan.name, 'neo-build-preparer');
  for (const disposable of subscriptions) disposable.dispose();
});

test('a planned candidate names its plan on the row, not only in the tooltip', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  const candidate = (n: number) =>
    nodes.find((x) => x.node.kind === 'candidate' && x.node.candidate.ordinal === n)!;

  // The link the backlog records is the one thing the row is asked for; a bare "planned"
  // makes every planned candidate look identical.
  // Both plans are complete, so both candidates read as shipped and still name the plan.
  assert.equal(candidate(9).item.description, 'shipped → neo-build-flat-declarations');
  assert.equal(candidate(1).item.description, 'shipped → neo-build-preparer');
  // One whose plan is not in this workspace says so rather than claiming to be finished.
  assert.equal(
    candidate(5).item.description,
    'planned → neo-build-dead-weight (not in this workspace)',
  );

  // Open candidates keep the strength grade — that is their triage signal.
  assert.equal(candidate(10).item.description, 'open · Moderate');
  for (const disposable of subscriptions) disposable.dispose();
});

test('a planned candidate reveals the plan it points at', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  // Candidate #4 is `planned → docs/plans/neo-build-exit-codes/`.
  const candidate = nodes.find((n) => n.node.kind === 'candidate' && n.node.candidate.ordinal === 4)!;
  assert.equal(candidate.node.candidate.planLink, 'neo-build-exit-codes');

  await recorder.commands.get('drupalPipeline.gotoPlan')!(candidate.node);
  assert.equal(recorder.treeView.revealed.length, 1);
  assert.equal(recorder.treeView.revealed[0].node.plan.name, 'neo-build-exit-codes');
  for (const disposable of subscriptions) disposable.dispose();
});

test('reveal works on a collapsed tree, where no node has been cached', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  // No getChildren walk at all — nothing is cached.
  const node = provider.findPlanNode('neo-build-preparer');
  assert.ok(node, 'findPlanNode must build the node rather than rely on the cache');
  // neo-build-preparer is complete, so it lives inside the Done group. `reveal` walks parent
  // by parent, so the group has to be its parent or the reveal would skip straight past the
  // collapsed node and find nothing.
  const group = provider.getParent(node);
  assert.equal(group.kind, 'group');
  assert.match(group.label, /^Done \(/);
  const section = provider.getParent(group);
  assert.equal(section.kind, 'section');
  assert.equal(provider.getParent(section), undefined, 'a single folder puts sections at the root');
  assert.equal(recorder.treeView.revealed.length, 0);
  for (const disposable of subscriptions) disposable.dispose();
});

test('without the Claude extension, the prompt is offered rather than lost', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  recorder.claudeInstalled = false;
  const plan = walk(provider).find((n) => n.node.kind === 'plan' && n.node.plan.name === 'neo-build-exit-codes')!;

  await recorder.commands.get('drupalPipeline.runPlan')!(plan.node);
  assert.deepEqual(recorder.prompts, []);
  assert.equal(recorder.warnings.length, 1);
  assert.match(recorder.warnings[0], /not installed/);
  for (const disposable of subscriptions) disposable.dispose();
});

test('inconsistencies surface as their own branch rather than being swallowed', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'synthetic')]);
  const nodes = walk(provider);

  const problems = nodes.find((n) => n.node.kind === 'problems');
  assert.ok(problems, 'a plan with problems must show them');
  const messages = nodes.filter((n) => n.node.kind === 'problem').map((n) => n.node.message);
  assert.ok(messages.some((m: string) => /Ticket 07: the plan table says complete/.test(m)));
  // Ticket 02's file is ahead of the table, which is the run behaving normally.
  assert.equal(messages.some((m: string) => /Ticket 02: the plan table says/.test(m)), false);
  // The synonym plan's stray status is reported by name.
  assert.ok(messages.some((m: string) => /Ticket 02: status "done" is not a run status/.test(m)));

  // The halted plan is still runnable — resuming it is the whole point.
  const plan = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'halted-run')!;
  assert.match(plan.item.contextValue, /\brunnable\b/);
  assert.match(String(plan.item.description), /halted/);
  for (const disposable of subscriptions) disposable.dispose();
});

test('a plan mid-ticketing is shown as being written, and offers only /drupal-tickets', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'synthetic')]);
  const nodes = walk(provider);
  const plan = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'being-written')!;

  assert.match(String(plan.item.description), /writing tickets · 2\/4/);
  assert.equal(plan.item.iconPath.id, 'loading~spin');
  assert.match(plan.item.contextValue, /\bticketable\b/);
  assert.doesNotMatch(plan.item.contextValue, /\brunnable\b/);
  assert.match(plan.item.tooltip.value, /is writing this plan — 2 of 4 ticket files exist/);

  // The rows still waiting for a file are dimmed, not advertised as ready to start.
  const ticket = (n: number) =>
    nodes.find(
      (x) => x.node.kind === 'ticket' && x.node.plan.name === 'being-written' && x.node.ticket.number === n,
    )!;
  assert.equal(ticket(3).item.iconPath.id, 'ellipsis');
  assert.match(String(ticket(3).item.description), /not written yet/);
  assert.equal(ticket(1).item.iconPath.id, 'play');

  // And none of it is reported as an inconsistency.
  assert.equal(
    nodes.some((n) => n.node.kind === 'problems' && n.node.plan.name === 'being-written'),
    false,
  );
  for (const disposable of subscriptions) disposable.dispose();
});

test('two populated folders get a folder level; one does not', async () => {
  const two = await activateWith([path.join(FIXTURES, 'wps'), path.join(FIXTURES, 'aro')]);
  const roots = two.provider.getChildren();
  assert.deepEqual(
    roots.map((r: any) => r.kind),
    ['workspace', 'workspace'],
  );
  for (const disposable of two.subscriptions) disposable.dispose();

  const one = await activateWith([path.join(FIXTURES, 'aro')]);
  assert.deepEqual(
    one.provider.getChildren().map((r: any) => r.kind),
    ['section'],
  );
  for (const disposable of one.subscriptions) disposable.dispose();
});

test('an empty workspace shows nothing and does not throw', async () => {
  const { provider, recorder, subscriptions } = await activateWith([
    path.join(FIXTURES, 'does-not-exist'),
  ]);
  assert.deepEqual(provider.getChildren(), []);
  assert.equal(recorder.statusBar.visible, false);
  for (const disposable of subscriptions) disposable.dispose();
});

// --------------------------------------------------- finished work is folded away

test('finished work is folded into one Done node, live work stays at the top', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const plansSection = provider
    .getChildren()
    .find((n: any) => n.kind === 'section' && n.section === 'plans');
  const rows = provider.getChildren(plansSection);

  const groups = rows.filter((r: any) => r.kind === 'group');
  assert.equal(groups.length, 1, 'one bucket, not one per state');
  assert.equal(groups[0], rows.at(-1), 'the Done node sorts last');

  // Every completed plan is inside it, and every live one is not.
  const live = rows.filter((r: any) => r.kind === 'plan');
  assert.ok(live.length > 0);
  assert.equal(
    live.some((r: any) => r.plan.tickets.length > 0 && r.plan.declaredStatus?.kind === 'complete'),
    false,
    'a completed plan must not remain in the live list',
  );
  assert.match(provider.getTreeItem(groups[0]).label, /^Done \(\d+\)$/);
  assert.ok(groups[0].children.length > 5, 'the fixtures carry plenty of finished plans');
  for (const disposable of subscriptions) disposable.dispose();
});

test('a module with nothing live says so and collapses', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  const neoFont = nodes.find((n) => n.node.kind === 'backlog' && n.node.backlog.module === 'neo_font')!;

  // #6 is in flight, so neo_font still has live work and stays expanded.
  assert.equal(neoFont.item.collapsibleState, 2);
  assert.match(String(neoFont.item.description), /0 open · 8 total/);

  const candidates = provider.getChildren(neoFont.node);
  const shown = candidates.filter((c: any) => c.kind === 'candidate');
  assert.deepEqual(
    shown.map((c: any) => c.candidate.ordinal),
    [6],
    'only the in-flight candidate is live; the rest shipped or were settled',
  );
  const group = candidates.find((c: any) => c.kind === 'group');
  assert.ok(group);
  assert.equal(group.children.length, 7);
  for (const disposable of subscriptions) disposable.dispose();
});

test('a shipped candidate names its plan and still offers Go to plan', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'wps')]);
  const nodes = walk(provider);
  const shipped = nodes.find(
    (n) => n.node.kind === 'candidate' && n.node.candidate.ordinal === 1 && n.node.backlog.module === 'neo_font',
  )!;

  assert.equal(shipped.item.description, 'shipped → neo-font-role-resolver');
  assert.equal(shipped.item.iconPath.id, 'pass-filled');
  // The menus follow the file's status, so a shipped candidate is still `planned` to them.
  assert.match(shipped.item.contextValue, /\bplanned\b/);
  assert.match(shipped.item.contextValue, /\bshipped\b/);
  assert.match(shipped.item.tooltip.value, /\*\*Shipped\.\*\*/);
  for (const disposable of subscriptions) disposable.dispose();
});

// ------------------------------------------- the issue link and the site token

test('a row with an issue carries its number, and Open GitHub Issue opens exactly that URL', async () => {
  const { recorder, provider, subscriptions } = await activateWith([path.join(FIXTURES, 'synthetic')]);
  const nodes = walk(provider);
  const candidate = (n: number) =>
    nodes.find((x) => x.node.kind === 'candidate' && x.node.candidate.ordinal === n)!;
  const plan = nodes.find((n) => n.node.kind === 'plan' && n.node.plan.name === 'halted-run')!;

  // The number rides on the end of whatever the row already said.
  assert.equal(candidate(1).item.description, 'planned on wps · #12');
  assert.equal(candidate(2).item.description, 'planned → halted-run · #7');
  // A triaged entry (Category / Reproduced / Brief fields) is an ordinary open candidate.
  assert.equal(candidate(5).item.description, 'open · Strong');
  assert.match(String(plan.item.description), /halted · #7$/);
  // The menu key is the `issue` token; rows without one never offer the command.
  assert.match(candidate(1).item.contextValue, /\bissue\b/);
  assert.match(plan.item.contextValue, /\bissue\b/);
  assert.doesNotMatch(candidate(3).item.contextValue, /\bissue\b/);
  assert.match(candidate(1).item.tooltip.value, /https:\/\/github\.com\/jacerider\/neo_image\/issues\/12/);
  assert.match(plan.item.tooltip.value, /https:\/\/github\.com\/jacerider\/neo_image\/issues\/7/);

  const open = recorder.commands.get('drupalPipeline.openIssue')!;
  await open(candidate(1).node);
  await open(plan.node);
  await open(candidate(3).node);
  assert.deepEqual(recorder.external, [
    'https://github.com/jacerider/neo_image/issues/12',
    'https://github.com/jacerider/neo_image/issues/7',
  ]);
  // A browser is all it ever reaches for: no session, no command, nothing sent anywhere.
  assert.deepEqual(recorder.prompts, []);
  assert.equal(recorder.executed.some((e) => e.command.startsWith('claude-vscode.')), false);
  for (const disposable of subscriptions) disposable.dispose();
});

test('planned elsewhere is filed under Done; a link with no site token stays live and warned', async () => {
  const { provider, subscriptions } = await activateWith([path.join(FIXTURES, 'synthetic')]);
  const nodes = walk(provider);
  const backlog = nodes.find((n) => n.node.kind === 'backlog' && n.node.backlog.module === 'neo_image')!;
  assert.equal(backlog.node.site, 'coss');

  const rows = provider.getChildren(backlog.node);
  const live = rows.filter((r: any) => r.kind === 'candidate').map((r: any) => r.candidate.ordinal);
  const group = rows.find((r: any) => r.kind === 'group');
  assert.deepEqual(live, [2, 3, 4, 5], 'the in-flight, orphaned, open and triaged candidates are live');
  assert.deepEqual(
    group.children.map((c: any) => c.candidate.ordinal),
    [1],
    'the candidate planned on wps is finished as far as coss is concerned',
  );

  const candidate = (n: number) =>
    nodes.find((x) => x.node.kind === 'candidate' && x.node.candidate.ordinal === n)!;
  assert.match(candidate(1).item.contextValue, /\belsewhere\b/);
  assert.equal(candidate(1).item.iconPath.id, 'link-external');
  assert.match(candidate(1).item.tooltip.value, /\*\*Planned on `wps`\*\*/);
  // The orphan is unchanged: warning icon, and the row says the plan is not here.
  assert.match(candidate(3).item.contextValue, /\borphaned\b/);
  assert.equal(candidate(3).item.iconPath.id, 'warning');
  assert.equal(candidate(3).item.description, 'planned → neo-image-single-source (not in this workspace)');
  for (const disposable of subscriptions) disposable.dispose();
});

test('finishedWork "show" restores the flat list, "hide" drops it', async () => {
  const shown = await activateWith([path.join(FIXTURES, 'wps')]);
  shown.recorder.settings['finishedWork'] = 'show';
  const flat = shown.provider.getChildren(
    shown.provider.getChildren().find((n: any) => n.kind === 'section' && n.section === 'plans'),
  );
  assert.equal(flat.some((r: any) => r.kind === 'group'), false);
  assert.ok(flat.every((r: any) => r.kind === 'plan'));
  for (const d of shown.subscriptions) d.dispose();

  const hidden = await activateWith([path.join(FIXTURES, 'wps')]);
  hidden.recorder.settings['finishedWork'] = 'hide';
  const live = hidden.provider.getChildren(
    hidden.provider.getChildren().find((n: any) => n.kind === 'section' && n.section === 'plans'),
  );
  assert.equal(live.some((r: any) => r.kind === 'group'), false);
  assert.ok(live.length < flat.length, 'hiding must actually remove rows');
  for (const d of hidden.subscriptions) d.dispose();
});
