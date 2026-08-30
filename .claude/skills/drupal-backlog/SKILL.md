---
name: drupal-backlog
description: "Plan a module's improvement backlog unattended: pick candidates once, then a serial subagent per candidate writes the spec and tickets with --auto; ends with one portfolio table and a suggested run order. Use when a docs/improvements/<module>.md backlog should become ready plans without interviewing each one."
argument-hint: "[module]"
disable-model-invocation: true
---

# /drupal-backlog

Turn a module's improvement backlog into ready plans while you are elsewhere. Thin
orchestration over two skills that already know how to work unattended: for each chosen
candidate, a fresh subagent follows `/drupal-spec` in candidate mode with `--auto`, then
`/drupal-tickets --auto` on the plan it wrote — and this session, not that subagent, then
critiques the plan through `/drupal-review`'s plan mode before the next candidate starts.
The real deliverable is the closing **portfolio pass** — one table to review instead of N
spec files.

**It plans; it never runs.** N runs back-to-back would mean N snapshots, N adoption
verdicts, and cross-plan branch entanglement. Plans come out of here; `/drupal-run` takes
them one at a time, with review between.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

This skill asks **twice, at most**: which module (when none is named), and which
candidates. Then nothing until the summary — that is the contract that lets the user leave.

## Step 1: Resolve the module

An argument names the backlog: `docs/improvements/{module}.md`. Bare invocation → list
every backlog file that holds at least one `open` candidate and ask which. No such file →
say so and point at `/drupal-improve`; do not invent candidates.

Read `$SITE/.claude/drupal.md`, the backlog, the module's own `CONTEXT.md` (at its package
root) and the site's, and the names and scopes of every existing `docs/plans/*/` — later candidates must be able to see earlier plans, this
batch's and before.

## Step 2: Pick once

One AskUserQuestion, **multi-select**: every `open` candidate, strongest first, each
option carrying grade and the one-line friction. Strong and Worth exploring are
recommended; Speculative candidates are listed, not recommended — a speculative plan costs
as much to review as a strong one. An entry already marked `needs decision` is shown with
its question, so the user can answer it here and include it.

After this question the batch is unattended. Do not ask again until Step 5.

## Step 3: One subagent per candidate, serially

**Serial is deliberate.** Candidates in one backlog share the module's `CONTEXT.md` and
`docs/adr/` (and the site's), and the backlog file — concurrent writers race on every one
of them — and candidate 3's spec should
*see* candidate 1's plan, because they often touch the same service. Fresh context per
candidate is the point; simultaneity is not. The user is not waiting.

Spawn one subagent per chosen candidate, strongest first, each with this brief, fields
filled concretely — a subagent inherits nothing from this conversation:

```
You are planning ONE improvement candidate as part of an unattended batch.
Site root: {absolute path}. Work there.

1. Follow `.claude/skills/drupal-spec/SKILL.md` exactly, in its candidate entry
   mode (Step 0b), for module `{module}`, candidate `{n} — {name}`. Treat `--auto`
   as set, and read that skill's "In a batch" section: there is no user here.
2. When `docs/plans/{plan}/spec.md` exists, follow
   `.claude/skills/drupal-tickets/SKILL.md` exactly, with `--auto`, for that plan.
3. Plans already written this batch: {plan — one-line scope; …}. Do not duplicate
   their work. If this candidate overlaps one, say so in the spec's Further Notes
   and keep this plan to what is distinct.
4. Leave everything uncommitted. Run nothing, snapshot nothing, branch nothing.
5. Your final line is EXACTLY one of:
   PLANNED {plan} tickets={n} tiers={comma list} targets={comma list} assumed={m} critique=deferred
   NEEDS_DECISION {candidate}: {the one question, verbatim}
   FAILED {candidate}: {reason}
```

Wait for each subagent to finish before starting the next. Subagents cannot invoke a
user-invoked skill, but they can follow a `SKILL.md` as instructions — the run skill's
gates rely on exactly this.

## Step 4: Collect and record

Per result:

- **`PLANNED`** — confirm `docs/plans/{plan}/` holds `spec.md`, `plan.md` and `tickets/`,
  and that the backlog entry now reads `planned → docs/plans/{plan}/ on {site}`. Fix the
  entry if the subagent left it behind; never fix the plan. The spec and tickets skills it
  followed each ran `issues.sh publish-plan`; if neither `ISSUE` receipt appears in the
  subagent's output, run `.claude/skills/drupal-improve/issues.sh publish-plan --plan {plan}`
  once here. **Then critique the plan before the next candidate starts**: follow
  `.claude/skills/drupal-review/SKILL.md`, plan mode, for `{plan}` — this session spawns
  its two subagents (a subagent cannot, which is what `critique=deferred` means), the
  section lands in `plan.md`, nothing is asked. The subagent that wrote the plan never
  grades it; that independence is the point of doing it from here.
  **Blocking findings get one repair round, not a table row and a shrug.** Spawn a fresh
  repair subagent — not the one that wrote the plan — briefed with the plan directory, the
  blocking findings verbatim, and `.claude/skills/drupal-tickets/SKILL.md`: it edits
  `spec.md` to settle each finding (recording the decisions), regenerates the tickets, and
  never touches `## Critique`. Then re-run the plan-mode critique with fresh readers; the
  new dated section stands beside the old one, whose settled `- **blocking**` lines the
  critique pass rewords to `- resolved ({date}, {how}) — …` per the review skill. One round only — the run's
  retry-once-then-halt, applied to planning: findings still blocking after the repair are
  recorded and left for pre-flight's question. Re-run `issues.sh publish-plan` after a
  repair, since the ticket table changed. Carry the final counts of blocking findings and
  notes to the table.
- **`NEEDS_DECISION`** — the candidate hit a question auto mode would not answer. Leave it
  `open`, append `needs decision: {question}` to its entry, continue. Planning shares no
  state, so skipping is safe — this is the one place the pipeline continues past a stop.
  An entry carrying `**Issue:**` gets the same line as a comment:
  `issues.sh comment {module} {n} --body "needs decision: {question}"`.
- **`FAILED`** — record `batch failed: {reason}` on the entry (and as an issue comment, the
  same way), continue. A second consecutive failure is a signal about the batch, not the
  candidate: stop and report.

Never retry silently. A candidate gets one subagent.

## Step 5: The portfolio pass

After the last candidate, the part a loop could not do:

```markdown
## Batch — {module}, {YYYY-MM-DD}

| Plan | Tickets | Tiers | Targets | Assumed | Critique | From candidate |
|---|---|---|---|---|---|---|
| {plan} | {n} | {…} | {…} | {m} | {b} blocking · {k} notes | {n — name} |

**Overlaps:** {plan A ↔ plan B: same target {repo} / config object {name} / file {path}}
**Suggested run order:** {strongest first; overlapping plans adjacent, the one the other
builds on first; one line of why — a plan with a blocking finding runs after it is fixed}
**Blocking findings:** {per plan, each blocking line from its `## Critique`, verbatim}
**Assumed decisions, aggregated:** {per plan, the ones most likely to want a human — the
ones the Fit axis named first, then load-bearing interface or migration choices}
**Skipped:** {candidate — needs decision: {question}} · {candidate — failed: {reason}}
```

Present it, and **append it to the backlog file** under a `## Batches` heading so it
survives the session. Overlaps come from the plans' ticket files — shared targets, shared
expected config objects, shared files named — not from memory of what the subagents said.

## Step 6: Hand off

End by naming the first command in the suggested order:

> Review the table — the blocking findings first, each is a plan `/drupal-run` will ask
> about — then `/drupal-run {first-plan}`, one plan at a time, `/drupal-review` and adopt
> between runs.

Everything written is uncommitted workspace; nothing was run, snapshotted, or branched.

## Done when

Every chosen candidate ended `planned` with a real plan directory, or `open` with its
recorded question or failure; the portfolio table is presented and appended; and the user
holds the first run command. Nothing was executed.
