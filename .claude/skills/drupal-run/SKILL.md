---
name: drupal-run
description: "Execute a plan's tickets unattended: snapshot-and-branch pre-flight, serial frontier walk with tier gates, one commit per ticket per repository, and a morning report. Use when a plan at docs/plans/<plan>/ is ready to run, resume, or re-run after a halt."
argument-hint: "[plan-name]"
disable-model-invocation: true
---

# /drupal-run

Unattended execution. Everything here is built for the reader who was **not watching**: the
run either completes with a report that accounts for every commit, or halts early with a
report good enough to act on cold. Halting early with a good report beats finishing with a
poisoned database.

The executor loop is ported from HCF's plan-orchestrate, with three recorded divergences:
serial instead of parallel workers (one shared database); retry-once-then-halt instead of
three-strikes-and-continue (no independent track exists to keep making progress); and a
**thin orchestrator** instead of a session that does the work itself.

**Thin means this session never implements, never runs a gate, never holds tool output.**
Every ticket is implemented by a fresh subagent and verified by a second fresh subagent that
did not write the code; each returns one structured line and dies. The orchestrator's
context holds the ledger and those lines — nothing else — so the ninth ticket of the night
is judged by a session as clear as the first. A long run that accumulates every phpcs dump
and every retry in one context degrades exactly when it matters most; fresh context per
ticket is the whole defence. **Briefs are pointers, not pastes**: paths to the ticket, the
spec, the contract, PHASES.md and TIERS.md, plus the run fingerprint. The only content ever
pasted into a brief is a one-line failure reason and a log path on a retry.

Measured on wps (three 3-ticket runs, 2026-08-28): the orchestration itself is four to five
minutes of an hour-long run — a ticket is ~20 minutes, implementer 9–17 and verifier 4–8 —
and each implementer *alone* ends near 130–195K tokens of context. That is why there is no
inline mode for "small" plans: one ticket fills a window, and the verifier would be grading
inside the context that wrote the code.

**Phase discovery** is `discover-phases.sh` beside this file, and [PHASES.md](PHASES.md) is
its authoritative reference — the caller result table, the empty-phase silence rule, the
drift codes. This skill deliberately does not restate that routine; restating it is what
caused the bug the script exists to end. Every phase call below means:

```bash
"{skill-base-dir}/discover-phases.sh" --phase=<PHASE> --expect="$RUN_FINGERPRINT"
```

…handled exactly per PHASES.md. Gate selection at `verify` is by tier, per
[TIERS.md](TIERS.md).

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Prerequisites

- `$SITE/.claude/drupal.md` exists — else stop: run `/drupal-setup` first.
- `docs/plans/{plan}/plan.md` and `tickets/` exist, plan status `ready` or `in_progress`.
- `ddev describe` answers — the container must be up before anything below.

**No plan named?** Selection is deterministic: a plan is **runnable** when its status is
`ready` (never started) or `in_progress` (resumable). Exactly one runnable plan → name it,
say which of the two states it is in, and confirm through the **AskUserQuestion tool**
(start/resume as the recommended option) before starting —
unlike ticket-writing, this skill's next act is a snapshot and branches, and "walk away"
should never begin on an inference. Several → list them with statuses and ask. None → say
so and point at the plan table.

---

## Part 1 — Pre-flight

A DDEV snapshot restores the **database only** — not exported config, not built assets, not
the git state of the package checkouts. Recoverability means covering all four legs, and
pre-flight is where the run earns the right to be walked away from. Order matters: every
refusal comes before the first side effect.

### 1. Validate the plan against the contract

Parse every ticket. Refuse the whole run, naming each offender, if any ticket:

- is missing `Blocked by`, `Target`, or `Tier`;
- targets a repository that fails the contract's Repositories rule — not the site repo and
  not a contrib checkout with a `github.com/jacerider/*` remote — or one a
  `**Never commit:**` line excludes;
- declares a tier whose contract requirements are unmet, per the availability mapping in
  [TIERS.md](TIERS.md) — a `unit` ticket on a site with no phpunit fails **here**, never
  silently downgrades;
- has `Tier: config` and no `## Expected config objects` list.

Also refuse if **another** plan under `docs/plans/` has `Status: in_progress` — two plans
interleaved on one database cannot be told apart afterwards. Resume that plan, or roll it
back with its own Run record, first.

**A `## Critique` section in `plan.md` with a `**blocking**` line not yet reworded
`accepted —` or `resolved —`** (a repair rewords the ones it settled) is a question, not a
refusal — asked through the AskUserQuestion tool before
the snapshot, naming every such finding: *fix the plan first* (Recommended — edit the spec,
then `/drupal-tickets {plan}`) / *run anyway*, which rewords each line
`- accepted — {finding}: run {YYYY-MM-DD}`. The critique exists because nobody approved that
ticket table (`/drupal-review`, plan mode); the person starting the run is the first who can.

### 1b. Read every target repository's state live

The contract's Repositories rule says *where* a run may commit, never what state a
repository is in right now. Resolve each target against the rule, then read its state
here, at the moment it matters. For each repository any ticket targets:

```bash
git -C "$REPO" symbolic-ref -q --short HEAD || echo DETACHED
```

`DETACHED` means Composer left the checkout at its released tag — a run branching there
would root its work on the release, quietly diverging from `develop`. Refuse, naming the
repository and the fix: `pkg work {name}` (or `pkg setup --apply` when an update detached
many), then re-run. The contract needs no edit and setup no re-run — repo state is not
contract content. A target that is no longer a git checkout at all *is* a contract-level
change: refuse and say to re-run `/drupal-setup`. The branch this command prints is the
base the Run record captures as `was {branch}@{sha}`; a package target on a branch that is
neither `develop` nor a plan's `feature/…` gets a question, not a guess.

**A target sitting on an earlier plan's `feature/{other-plan}` branch is its own case**: that
plan's leg in this repository was never adopted or discarded, and branching from it would
root this plan on those unreviewed commits — adopting this plan later would fast-forward
past them too, fusing two plans' verdicts into one merge. Say exactly that, name the other
plan, and offer its two exits with the adopt path recommended when the same plan's other
legs are already merged (a plan verified as a whole should not stay half-adopted):

```bash
git -C {repo} checkout {base-branch} && \
  git -C {repo} merge --ff-only feature/{other-plan} && git branch -d feature/{other-plan}
# or discard that leg:  git -C {repo} checkout {base-branch} && git branch -D feature/{other-plan}
```

`{base-branch}` is what the other plan's Run record names in its `was {branch}@{sha}`.
Never "fix" the contract from here: pre-flight reads state, setup writes policy, the user
confirms.

### 2. Refuse a dirty tree — scoped by repository role

```bash
git -C "$REPO" status --porcelain --untracked-files=all
```

The clean requirement follows what the run will do to each repository, not a blanket rule —
a package-only plan does not need a spotless site tree.

First, the **pipeline workspace**: `docs/plans/`, `docs/improvements/` and `.claude/` in
the site repo, and `CONTEXT.md` and `docs/adr/` at the root of **every** repository — site
or package, because a package's glossary and ADRs live in the package. The skills write
these and the user commits them on their own schedule, so uncommitted workspace files are
the pipeline's *normal working state* in any repository — never a refusal, and never staged
into a ticket commit. (Adding the
trial-copied `.claude/skills/drupal-*` to the site's `.gitignore` keeps them out of the
listings entirely.)

Then, by role:

| Repository | Requirement |
|---|---|
| **Every target package repo** | Clean **outside its workspace paths** (`CONTEXT.md`, `docs/adr/`), which are listed informationally and carried. Anything else → refuse, printing it per repository. A run that begins with uncommitted changes cannot tell its own work from yours. |
| **The site repo, when it is a target** (site tickets, or any `config`-tier ticket) | Clean **outside the pipeline workspace** — dirt in `config/` or code paths → refuse, because the scope gate would attribute your half-finished afternoon to the first `config` ticket. Workspace dirt is *listed informationally* and carried, not refused. |
| **The site repo, when it is not a target** | No refusal. List its non-workspace dirt in the Run record as **pre-existing, untouched by this run**, so the morning report can prove whose changes are whose. |

Refusal messages name only the refusal-worthy paths and the remedy (commit or stash);
informational listings are labelled as such so they are not mistaken for a demand.

### 3. Refuse Neo DEV mode

`_neo.lock` at the site root → refuse, and say how to exit: `ddev npm run deploy` or
`ddev drush neo-dev-disable`. Every package's pre-commit hook rejects while it exists, so a
run started now does a night's work it cannot land.

### 4. Snapshot, then branch — and record both

```bash
ddev snapshot --name={plan}-{YYYYMMDD-HHMM}
```

Then in every **target** repository — the site repo included only when it is a target —
record the current branch and commit, and create-or-checkout `feature/{plan}` (existing
branch → resuming; check it out). A non-target site repo is left exactly as found: nothing
will be committed there, so there is nothing to branch.

Write the **Run record** in `plan.md` before the first ticket runs — rollback must be
scriptable from this record alone, not reconstructed from memory in the morning:

```markdown
## Run record

- **Snapshot:** {name}
- **Started:** {YYYY-MM-DD HH:MM}
- **Branches:** feature/{plan} in: {repo} (was {branch}@{short-sha}), …
- **Pre-existing site dirt (untouched by this run):** {list, or None.}
- **Rollback:**
  ```bash
  ddev snapshot restore --name={name}
  git -C {repo-path} checkout {prior-branch} && git -C {repo-path} branch -D feature/{plan}
  # … one line per branched repository …
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:** (appended as the run makes them)
```

Four lines of rollback, four legs: database, git state per branched repository, exported
config, built assets.

Then set the plan's own `**Status:** in_progress` in the same write. This is the flag the
refusal above reads: a plan only becomes `in_progress` here, so leaving it `ready` while a run
is under way means a second run against a second plan sees no reason to refuse, and two runs
share one database. Write it before the first ticket, not after.

### 5. Establish the run fingerprint

Read `docs/plans/{plan}/.phase-fingerprint` and handle **three distinct states** —
conflating them is the mistake to avoid:

| State | Action |
|---|---|
| Present and parseable (`drupal-phases-fingerprint-v1 <64-hex>`) | Use it verbatim as `$RUN_FINGERPRINT` — never trim, reformat, or re-derive. |
| Missing | Not an error. Capture and write by redirect, then continue: `"{skill-base-dir}/discover-phases.sh" --fingerprint > docs/plans/{plan}/.phase-fingerprint` |
| Present but unparseable (empty, truncated, prose) | **Halt.** Recapturing silently would mask a botched write. Tell the user to delete the file to re-baseline. |

A fingerprint is only ever produced by running the script. A remembered or reconstructed one
fails every later phase call with bogus drift and bricks the run.

### 6. Run `pre-run`

Only now, with every refusal passed and the record written. In the same breath, note once
whether the site syncs files into its container with Mutagen —
`grep -Eq '^[[:space:]]*mutagen_enabled:[[:space:]]*true' .ddev/config.yaml` — because
every implementer brief below carries a line for it when it does.

---

## Part 2 — The frontier walk

Progress lives in the ticket files themselves: `Status:` lines and checked criteria are the
ledger, updated in place as things happen, so an interrupted run **resumes** rather than
restarts. On entry with plan status `in_progress`, trust the files — `complete` stays
complete, an `in-progress` ticket continues from its unchecked criteria — and take the
snapshot/branch step as already done (the Run record says so).

The orchestrator's job in this loop is small on purpose: read the ledger, spawn, read one
line back, commit, record. Everything heavy happens in a subagent that starts cold and ends
when its line is returned.

Loop:

### 1. Compute the frontier

Re-read the ticket files (not memory). **Ready** = `Status: pending` and every blocker
`complete`.

- All tickets `complete` → Part 3, final report.
- Nothing ready but `pending` tickets remain → **deadlock**. Report exactly which tickets can
  never become ready and the chain that starves each one, then halt to Part 3.

### 2. Pick the execution set

**One ticket — the lowest-numbered ready one.** That is the default and the safe case: the
tickets share a database and a config export, and concurrent workers corrupt both.

The only exception: multiple ready tickets **all** tagged `Isolated: yes` may run at once —
several implementer subagents in flight, each followed by its own verifier. Never mix
isolated and non-isolated in flight, and treat the tag as the planner's promise, not a thing
to re-derive.

### 3. Implement — a fresh implementer subagent

Mark the ticket `Status: in-progress`, then spawn an implementer with this brief, every
field filled concretely — it inherits nothing from this session:

```
You are implementing ONE ticket of an unattended run. Site root: {absolute path}.
Read, in this order, and work from them — do not ask for more:
  ticket:    {absolute path to docs/plans/{plan}/tickets/NN-slug.md}
  spec:      {absolute path to spec.md}
  contract:  {absolute path to .claude/drupal.md}
  phases:    {absolute path to PHASES.md}   fingerprint: {$RUN_FINGERPRINT}
  {on a retry only:}  previous attempt failed GATE {name} — {one line}; log: {path}
  {on a Mutagen site only:}  this site copies the tree into its container with Mutagen:
     run `ddev mutagen sync` before any container command that must see an edit you
     just made, or it runs the previous file state.

1. Run the `pre-ticket` phase exactly per PHASES.md, using
   "{absolute path to discover-phases.sh}" --phase=pre-ticket --expect="{fingerprint}".
2. Implement what the ticket's "What to build" says, only in the repositories its
   Target names, to its acceptance criteria. A ticket needing more context than the
   three files above is a planning bug: say so in NOTES rather than guessing.
   A package runs on many sites, and nobody knows how many — never write a count of
   sites ("roughly thirty sites"): nothing you write into one — code, comments, tests,
   fixtures, docs, your MESSAGE line — names this site, its DDEV project, its directory
   or a host path, and "this site" is written "a site". The commit is refused otherwise.
   Site-specific facts belong in NOTES, which stays in the site's ledger.
3. If the ticket's tier is unit: per criterion, in order, write the test, observe it
   fail, record the test name and the failure output under "## Red evidence" in the
   ticket file, then implement until green. The verifier will revert your
   implementation and demand the red come back — evidence written afterwards does
   not survive that.
4. Before you return, run the contract's phpcs and phpstan commands on every PHP file
   you changed and fix what they report — pre-existing lines included: the lint gate
   fails on any finding in a changed file, and a retry costs ten minutes. This is
   your own check, not the gate; the verifier still runs it.
5. Leave every change uncommitted. Do not run verify.sh, do not commit, do not push,
   do not touch any other ticket — and never rewrite this ticket's **Status:** line:
   the orchestrator owns it, and only its four values parse.
6. Your final lines are EXACTLY:
   IMPLEMENTED {NN}
   CHANGED {repo-path}: {space-separated paths, relative to that repo}   (one per repo)
   MESSAGE {repo-path}: {emoji type(scope): imperative subject ≤ 72 chars}  (one per repo)
   NOTES: {one line the morning report should carry}
   — or, if you cannot proceed —
   BLOCKED {NN}: {reason}
```

`BLOCKED` counts as a failed attempt for retry accounting. Record the result lines in the
ticket file under `## Run log` (attempt number, lines verbatim) — that is the ledger, not
this conversation. The heading carries the wall-clock span:
`### Attempt 1 — implementer (12:43–12:55)`. Take `date +%H:%M` in the same Bash call
that marks the ticket in-progress and the one that writes the lines — no extra turns, and
the morning report's timing is then a sum, not a memory.

### 4. Verify — a fresh verifier subagent that did not write the code

Spawn a verifier with this brief:

```
You are verifying ONE ticket of an unattended run; you did not implement it.
Site root: {absolute path}.
  ticket:    {path}     contract: {path}     tiers: {absolute path to TIERS.md}
  phases:    {path to PHASES.md}   fingerprint: {$RUN_FINGERPRINT}
  changed:   {the implementer's CHANGED lines, verbatim}
  log file:  {absolute path to docs/plans/{plan}/.verify/NN-{attempt}.log}
  verify.sh: {absolute path to verify.sh}
  {on a Mutagen site only:}  this site copies the tree into its container with Mutagen.
     verify.sh syncs before every run it makes; anything you re-run by hand after a
     stash, pop or edit must be preceded by `ddev mutagen sync`, or you are adjudicating
     against the previous file state.

1. Resolve the verify phase: "{discover-phases.sh}" --phase=verify --expect="{fp}",
   handled exactly per PHASES.md.
2. Run the mechanical half, once:
     "{verify.sh}" --site="{site root}" --tier={tier} --ticket={NN} --attempt={n} \
       --log="{log file}" --repo={one --repo per repository in the CHANGED lines}
   It runs the lint gate entirely and, for a unit ticket, the stash → red → restore →
   green → suite sequence, writing every tool's output to the log file and printing
   a summary. Read the summary; open the log only for a FAIL excerpt. Its GATE lint
   line is final. Do not rerun what it ran.
3. Judge what it cannot. unit: gates/unit.md §1 (Red evidence recorded per
   requirement) and §3 (over-implementation), then emit the GATE unit line yourself.
   config or visual: follow that gate's file by hand. Any other resolved verify step
   whose tier is the ticket's or always: read its file and follow it. Append your
   findings to the log file.
4. Mark each acceptance criterion [x] in the ticket file as you prove it; note the
   ones you could not verify and why. Do not mark what you did not check.
5. If every gate passed (SKIP with its contract reason counts as a pass), run the
   pre-commit phase the same way and include its result.
6. Your final line is EXACTLY one of:
   VERIFIED {NN}: GATE lint: PASS · GATE {tier}: PASS — {note} · PRECOMMIT: {ok|…}
   FAILED {NN}: GATE {name} — {one-line reason}; log={log file}
```

Record the line under the ticket's `## Run log`, with its span in the heading the same
way: `### Attempt 1 — verifier (12:55–12:59)`. The log file holds what the line
summarises; the report links it.

`verify.sh` exists because the mechanical part is the same six commands every ticket, and
a verifier improvising them cost 44–69 turns for about a minute of shell. Its summary is
what the verifier reasons over; its exit code (0 passed, 3 a check failed, 1 the tree
could not be restored — stop and say so) is not the ticket's verdict, only the mechanical
half of it.

### 5. On failure: retry once, then halt everything

First `FAILED` or `BLOCKED` → a **fresh** implementer with the failure line and the log path
in its brief, so the retry is informed rather than hopeful, then a fresh verifier. Second →
mark the ticket `Status: failed` with the gate name and log path in the ticket file,
**update its row in `plan.md` to `failed`**, and **halt the entire run** — straight to Part
3's halted report. The plan's own status stays `in_progress`; that is what makes the halt
resumable.

Updating the row matters because the table is otherwise only touched on success: leave it
and `plan.md` shows the failed ticket as `pending`, making a halted plan indistinguishable
from one that never started to anyone reading the file cold. Do not continue to unblocked
tickets: execution is serial because state is shared, so every subsequent ticket would build
on the damage, and there is no independent parallel track whose progress justifies pressing
on.

### 6. On `VERIFIED`: commit, mark, continue

Commit per Part 3's fan-out from the implementer's `CHANGED` and `MESSAGE` lines. Mark the
ticket `complete`, update its row in `plan.md`, append the commits to the Run record, loop.
The ticket-status vocabulary is exactly `pending | in-progress | complete | failed` — never a
synonym ("done" appeared once in a trial and left the finished plan looking live in the
sidebar, because a reader that cannot parse a status refuses to file the plan as finished).
A note belongs after a dash on `failed` only, as Part 2 §5 writes it. The prose rule has
been beaten twice ("done", then "implemented" — a subagent rewrote a Status line it was told
to leave alone), so after updating the files, check the whole directory mechanically:

```bash
grep -h '^\*\*Status:\*\*' docs/plans/{plan}/tickets/*.md \
  | grep -vwE 'pending|in-progress|complete|failed'
```

Any line it prints is out of vocabulary — correct it to the true state now, while this
ticket's context still knows what that is, not at adoption when nobody does.

---

## Part 3 — Commits and the report

### The fan-out

One commit per ticket **per repository**, from the implementer's result lines: each
`CHANGED {repo}: {paths}` is the stage list, each `MESSAGE {repo}: …` the subject. A ticket
touching the site and two packages produces three commits, each staged and committed inside
its own repository:

```bash
git -C "$REPO" add {the CHANGED paths for that repo}
git -C "$REPO" commit -m "…"
```

Sanity-check the `CHANGED` lines against `git -C "$REPO" status --porcelain` before staging:
a path the implementer forgot to list is still its work and gets included; a dirty path
under the pipeline workspace is not (below). The orchestrator stages and commits; it does
not read the diff.

**Never `git add -A` at the site root.** `web/modules/contrib/` is gitignored there, so that
command stages none of the package work while succeeding — the run would report commits that
contain nothing. This is the exact bug in HCF's orchestrator (its Step 4a) and the single
most important thing this stage gets right. Every repository stages **named paths** — the
`CHANGED` lines plus what the sanity check adds — and **never a pipeline workspace path**:
`docs/plans/`, `docs/improvements/`, `.claude/` in the site repo, and `CONTEXT.md` and
`docs/adr/` at any repository's root, a package's included. The workspace stays uncommitted
for the user's own review, and a ticket commit that swept it in would publish it under the
wrong authorship.

One exception, and it is the ticket's to claim: **a path the ticket itself names as its
deliverable is ticket work wherever it lives**, `.claude/` included — a ticket regenerating
a site skill commits it like any other file. When the site's `.gitignore` excludes such a
path, committing is impossible: deliver the file and record it in the report as
**delivered, untracked** — never report it as committed, and never un-ignore it on the
run's own initiative.

**Before every package commit, the site-reference check:**

```bash
"{skill-base-dir}/site-refs.sh" --site="{site root}" --repo={package path} --staged
```

It scans only the lines the staged diff adds, for the site's DDEV project name, its
directory and parent directory names, its absolute path and any `/Users/` or `/home/`
path, and prints `SITE-REF {path}:{line}: …` per hit. Exit 3 is a **halt**, handled like a
pre-commit hook rejection: unstage nothing, surface the lines verbatim, and the retry brief
carries them — a package runs on many sites and a line that names this one is a defect
wherever it sits, comment, test or docblock. The site repo is never checked; it may name
itself. (`--tree --soft` is the audit form, for a whole package by hand.)

Messages are Conventional Commits with a leading gitmoji, lines ≤ 100 characters, so
pipeline commits are indistinguishable from hand-written ones:

```
✨ feat({scope}): {imperative description}

- {what and why, factual}

Ticket: {plan}/{NN}
```

Types: ✨ feat · 🐛 fix · ♻️ refactor · 💄 style · 📝 docs · ✅ test · 🔧 chore · ⚡️ perf.

**Each repository's own pre-commit hook fires normally.** A rejection halts the run with the
hook's output surfaced verbatim — never `--no-verify`, never a workaround. The hook is a
site's last line and the run does not get to overrule it.

Append every commit to the Run record as it lands: repository, short sha, subject, ticket.
**Nothing is ever pushed.**

### Close the plan

Every ticket `complete` → set the plan's own `**Status:** complete` in `plan.md`. A halted run
leaves it `in_progress`, which is what makes it resumable and what keeps the two states apart
on disk: `in_progress` with a `failed` ticket is a halt, `in_progress` with none is a run still
under way or one that died mid-ticket.

Then update the package's issue: `.claude/skills/drupal-improve/issues.sh publish-plan
--site "{site root}" --plan {plan}` re-renders it with the ticket statuses and the Run
record's commits. It closes the issue only when git already proves the commits are on the
package's branch — a fresh run's are not; adoption below does that. A failure or a `LOCAL`
answer goes into the report as one line (`issue #n not updated: {reason}`) and never halts.

### The end state

**The run's last git action in each repository is its final ticket commit.** Every target
repository is left **checked out on `feature/{plan}`**, deliberately: the checkout is the
code the site runs, so the browser shows the run's result while the user reviews in Tower.

Merging into `develop`, rebasing, or switching branches afterwards is the user's review
verdict, not the run's. Adoption is the same class of decision as pushing — `pkg push`
publishes `develop` to every site, so work auto-merged to `develop` is one habitual push
away from production before anyone has reviewed it. The run never merges on its own
initiative; on a completed run it **asks** (below), and executing a yes is the user's
verdict, not the run's.

### The report

Run `post-run` first (even on a halt — a site's cleanup step wants to fire either way). Then
write the report — the last thing the run says, built for the morning:

```markdown
# Run report: {plan} — {COMPLETE | HALTED at ticket NN}

{n}/{total} tickets complete.

## Timing
Started {HH:MM} · finished {HH:MM} · {n} min: pre-flight {m} · 01 {m} (implement {m},
verify {m}) · 02 {m} (…; retry {m}, {m}) · … — from the Run record's Started line and the
Run log spans. "Finished" is when this report was written; the adoption question below
waits on you from then, and that wait is not run time.

## Commits — nothing was pushed
| Repository | Commit | Subject | Ticket |
{every commit the run made; a package commit here changes code shared by every site that installs it,
and this table is why none of them is ever a surprise}

## Verification notes
{every SKIP and every pass-with-exclusion a gate reported, with its reason; per ticket,
the implementer's NOTES line and the verify log path docs/plans/{plan}/.verify/NN-*.log}

## Uncommitted, by design
The ledger updates in docs/plans/{plan}/ (run record, ticket statuses, checked criteria)
are left uncommitted for your review — commit them in your own conventions. The plan's
glossary and ADR changes ({repo}: CONTEXT.md, docs/adr/NNNN-…) are committed on
feature/{plan} the moment you choose to merge below, as their own docs commit.
{any ADR that belongs to another plan's issue, named, and left alone}
{plus the pre-existing site dirt list from the Run record, restated so nothing the run
did not touch gets attributed to it}

## Recovery
Snapshot: {name} · Branches: {list}
{the rollback block from the Run record, repeated verbatim}

## After review — your verdict, not the run's
Every target repo is left on feature/{plan}; the site is running the result now.
Review: pkg tower for the commits, the browser for the behaviour, and
  /drupal-review {plan} for the two-axis pass across every repository this plan touched.
Adopt (per repository):
  git -C {repo-path} checkout {prior-branch} && \
    git merge --ff-only feature/{plan} && git branch -d feature/{plan}
  (--ff-only should always hold — pre-flight branched from the tip. If it refuses,
  something else moved {prior-branch} mid-run: stop and look before merging.)
Discard: the rollback block above.
Publish: pkg push, when and if you choose.

## On a halt only
Ticket {NN} — {title}: failed GATE {name} twice.
{the gate's final output, verbatim}
{what the retry changed, one line}
Everything before ticket {NN} is committed and verified; review with `pkg tower`,
resume with /drupal-run {plan} after fixing, or roll back with the block above.
```

### The last act: offer adoption — complete runs only

**The report is not the last act of a complete run; this question is.** Once the report
has been presented, ask through the **AskUserQuestion tool** — one question covering every target repository, because a ticket's work spans them
and adopting half of it leaves a site commit referencing package changes that were not
adopted:

- **Merge into {prior-branch} and switch** — per repository: commit the plan's
  documentation (below), check out the prior branch, `git merge --ff-only feature/{plan}`,
  delete the feature branch. The clean adopt; `pkg push` stays a separate decision, and
  `/drupal-review {plan}` still works afterwards — it reads the Run record, not the branch.
  Then `issues.sh publish-plan --plan {plan} --close`: the package's issue closes with the
  adoption comment, now that git can prove it.
- **Merge and switch, keep the branch** — same, but `feature/{plan}` survives as a marker.
- **Stay on feature/{plan}** — review first: `pkg tower` for the commits, the browser
  for the behaviour, and `/drupal-review {plan}` for the two-axis pass across every
  repository the plan touched. The report's command block remains for later.

Before merging anything, pre-check every repository:
`git -C "$REPO" merge-base --is-ancestor {prior-branch} feature/{plan}` — all must pass, or
something else moved a prior branch mid-run: merge **nothing**, name the repository, and
leave the whole run on its feature branches rather than half-adopting.

**The documentation commit.** Adopting is the review the workspace was waiting for, so a
merge answer first commits **this plan's documentation** on `feature/{plan}`, per target
repository, as its own commit — the glossary and the decisions belong with the code they
describe, and a package left dirty after adoption is what blocks `pkg update-all`:

- `CONTEXT.md` when it is dirty — the glossary is cumulative and says what the words mean
  now, so whichever plan adopts first carries it.
- Every dirty `docs/adr/*.md` whose `**Issue:**` line names this plan's issue (the
  `**Issue:**` in `plan.md`), or that names no issue when the plan has none. An ADR that
  names **another** issue belongs to a plan not yet adopted: leave it, and list it in the
  report as left uncommitted with the issue it belongs to.
- In a package, `"{skill-base-dir}/site-refs.sh" --site="{site root}" --repo={package} --staged`
  first — an ADR is the likeliest place a site name lands. A hit means the documentation
  stays uncommitted and the report quotes the lines; the merge still proceeds, because the
  code was verified and the prose can be fixed by hand.
- `git -C "$REPO" add {those paths}` — named, never `-A` — then
  `📝 docs({scope}): glossary and ADR {NNNN} for {plan}` (only the parts that apply), the
  same Conventional Commits shape as a ticket commit, appended to the Run record and the
  report's commit table.

The site repo's `docs/plans/` and `docs/improvements/` are not documentation but the
ledger, and stay yours to commit. **Stay on feature/{plan}** commits nothing: the workspace
is exactly as the run left it, for review in Tower.

**A halted run never gets this offer.** Its work is unverified past the failing ticket;
the halt report's resume-or-rollback paths are the only ones on the table. Its issue gets a
comment instead — `issues.sh comment {owner-module} {n} --body "halted at ticket
{NN}: GATE {name} — {reason}"` — when `plan.md` carries an `**Issue:**` line.

## Done when

Every ticket is `complete`, the report is written, **and the adoption question has been
asked and answered** — or the run halted at a failed gate, a deadlock, or a drift stop,
and the report names the cause, the state of every repository, and the exact commands
that undo the night (no adoption question on a halt).
