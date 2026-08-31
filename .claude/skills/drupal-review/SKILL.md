---
name: drupal-review
description: "Review a branch on two independent axes — Drupal standards, and faithfulness to the spec or ticket that asked for it — across every repository the work touches; or critique a plan that has not run yet, before /drupal-run spends an hour on it. Use to review a pipeline run's branch, any feature branch, changes since a commit, tag, or merge-base, or a ready plan."
argument-hint: "[branch, commit, tag, or plan name] [--plan]"
disable-model-invocation: true
---

# /drupal-review

Two independent passes, run as parallel subagents so neither pollutes the other, reported
side by side and never merged. A change can follow every standard and implement the wrong
thing, or do exactly what was asked while breaking the site's conventions — conflating the
axes lets one failure hide the other.

Usable on any branch, not only pipeline-generated ones. Ported shape: mattpocock's
code-review; the Drupal content of the Standards axis is what this adds.

**Two targets, one shape.** A branch — code that exists — gets the Standards and Spec axes
of Steps 1–5. A plan that has **not run** — `plan.md` `ready` or `drafting`, `feature/{plan}`
in no repository, or any plan named with `--plan` — gets [plan mode](#plan-mode-a-plan-that-has-not-run):
the same two fresh subagents, aimed at the spec and its tickets before `/drupal-run` spends
~20 minutes a ticket on them. Plan mode is what runs by itself wherever no person approved
the ticket table — `/drupal-tickets --auto`, every `/drupal-backlog` batch — and what
`/drupal-run` pre-flight reads back.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Step 1: Pin the target, across every repository

The review target is whatever was given: a branch, commit, tag, merge-base expression, or a
plan name (resolved through its `plan.md`, below). None given → ask.

**A working tree here holds several repositories**, and a feature branch created by
`/drupal-run` exists in each one it touched. Resolve per repository — the site repo plus
every repository in the contract's table where the target ref exists:

```bash
git -C "$REPO" rev-parse --verify {target} 2>/dev/null   # participates if this resolves
git -C "$REPO" diff {base}...{target}                     # three-dot: against the merge-base
git -C "$REPO" log {base}..{target} --oneline
```

The base defaults to each repository's own main line (`develop` for packages; the site's
default branch for the site). Confirm every participating repo has a non-empty diff; drop
the empty ones and say which participated. A bad ref or an all-empty target fails **here**,
not inside two parallel subagents.

**A plan name resolves through `docs/plans/{plan}/plan.md`**, not only through `feature/{plan}`:

- **No Run record** (status `ready` or `drafting`) → the plan has not run. Say so in one line
  and go to plan mode.
- **A Run record** → its `Branches:` line gives, per repository, the base: the recorded
  `was {branch}@{sha}`. The target is `feature/{plan}` where that branch still exists, else
  the recorded prior branch — the run was adopted by fast-forward and the branch deleted,
  which is the usual verdict and changes nothing here. Confirm each sha in the record's
  `Commits:` list is an ancestor of the target (`git -C "$REPO" merge-base --is-ancestor
  {sha} {target}`); one that is not means the leg was discarded or rebuilt — say which and
  stop. Before the merge, after it, and after `pkg push` the diff is the same; the merge is
  local until the push, and the push is the review's real deadline.

## Step 2: Identify the spec source

In order: a plan name → `docs/plans/{plan}/` (the spec **and** the tickets — checked
acceptance criteria are claims this review audits); tracker references in the commit messages;
a path the user passed; a spec under `docs/plans/*/` matching the branch name. Nothing
found → ask; if there genuinely is none, the Spec axis reports "no spec available" and only
Standards runs.

## Step 3: Spawn both passes in parallel

One message, two subagents. Each gets the per-repo diffs and commit lists; subagents inherit
no other context, so paste what each needs.

**Standards subagent** also gets: the site contract's Gates section, the `CONTEXT.md` of each
repository the branch touches (site and packages alike, where present), and this checklist
pasted in full — the things phpcs cannot see:

- `\Drupal::service()` / `\Drupal::` calls in classes where injection was available —
  constructor injection with `create()` is the convention; static calls belong in
  procedural hooks only.
- **Cache metadata**: render arrays and responses built from entities or config must carry
  the tags, contexts and max-age of what they read. A missing cache tag is invisible until
  content edits stop appearing.
- **Access**: new routes and controllers declare real requirements; entity queries set
  `accessCheck()` explicitly.
- **Twig**: user-facing strings through `t`/`trans`; no `|raw` on anything user-influenced;
  markup built in PHP as render arrays, not concatenated strings.
- **Schema moved?** Config schema for new config keys; update hooks for anything a deployed
  site must migrate; `.info.yml` dependencies for every module whose code is called.
- **Plugin and hook correctness**: right annotations/attributes, right base classes, hooks
  in the right file, services declared with the interfaces they need.
- **The site's own patterns**: does this read like the nearest neighbouring code in the same
  repository, or like a different author?

Brief: report findings per repository and file, quoting the hunk; **separate confirmed
defects from judgement calls**; skip anything phpcs/phpstan already enforce — the gates run
those. Under 400 words.

**Spec subagent** gets the spec, the tickets, and: report (a) requirements asked for that
are missing or partial; (b) behaviour present that nothing asked for — scope creep, and in a
shared `jacerider/*` package name it loudly, because unrequested behaviour there ships to
every site; (c) **acceptance criteria marked `[x]` that the diff does not actually satisfy**
— checked boxes are claims, verify them against the code; (d) requirements implemented but
implemented wrong. Quote the spec or criterion line per finding. Under 400 words.

## Step 4: Aggregate — side by side, never merged

Present `## Standards` and `## Spec` verbatim or lightly cleaned, each finding tagged
**confirmed** or **worth a second look**. Do not rerank across axes or pick one overall
winner — the separation exists to stop one axis masking the other. End with one line per
axis: finding count and the worst item *within that axis*.

**Nothing to report is a valid report.** A clean pass on an axis is one sentence saying what
was reviewed and that it held up — never a manufactured finding to look thorough, and never
silence, which reads as "didn't look".

## Step 5: Disposition — findings become work, or are declined out loud

A review that ends at a findings list strands the reader. Two closing moves, in order:

**State live-or-latent for every confirmed finding**: does anything on this site — or on
every site a shared package ships to — reach the defect *today*? That single call is what
decides adopt-now-fix-next versus fix-before-adopt, and the branch's verdict should never
have to be inferred from severity adjectives. Remember nothing is published until
`pkg push`: adopting a branch with only latent findings parks them on a local `develop`,
which is a normal and honest state as long as the findings are filed.

**Then triage through the AskUserQuestion tool**, confirmed findings first:

- **File as improvement candidates (Recommended)** — append each to its module's
  `docs/improvements/{module}.md` (site-repo findings: `docs/improvements/{site}.md`),
  status `open`, the review's evidence quoted, graded like any scan candidate; then
  `.claude/skills/drupal-improve/issues.sh publish-candidate --module {module} --candidate
  {n}` per new entry, so the package's issue exists from the moment the finding is filed
  (`LOCAL` for site findings — expected). From there the standard path applies:
  `/drupal-spec {module} {n}` → tickets → run.
- **Fix before adopting — or before `pkg push`, when already adopted** — for anything live,
  or anything the user wants dead first; the fixes become their own plan, and the branch
  (or the local `develop`) waits.
- **Accept** — recorded in the backlog as `rejected — accepted at review: {reason}` and
  published the same way, so the issue closes with that reason and no future scan or review
  re-litigates it.

Worth-a-second-look items get the same three ways as a single batch, defaulting to accept.

## Plan mode: a plan that has not run

The same shape — two fresh subagents, side by side, never merged — aimed at
`docs/plans/{plan}/` before `/drupal-run` spends ~20 minutes a ticket on it. Nothing here
reads a diff: the object under review is the spec and its tickets, and the question is
whether the run would build the right thing and get through.

Ported idea: brandonsimpson/devils-advocate's **independence gate** — whoever wrote the plan
never grades it. Interactively the user is that reader (the spec interview, the ticket-table
approval); a plan written with `--auto` or in a batch had none, which is why this mode runs
there by itself, and why a `/drupal-backlog` batch runs it from the orchestrator rather
than from the subagent that wrote the plan.

### P1. Inputs

`spec.md`, `plan.md`, every `tickets/*.md`, and the site contract; the backlog entry the plan
came from — the candidate in `docs/improvements/{module}.md` whose status names this plan —
because its quoted evidence is the problem the spec claims to solve; the owning repository's
`CONTEXT.md` and `docs/adr/`, and the site's `CONTEXT.md`. A spec-first plan has no
candidate: say so, and the Fit axis works from the Problem Statement alone.

### P2. Spawn both passes in parallel

One message, two subagents. Each gets absolute paths to the inputs above plus its checklist
pasted in full, reports **under 400 words**, quotes the spec or ticket line per finding,
and tags each finding **blocking** — the run would build the wrong thing, or halt — or
**note**. Each ends with one mandatory `Unverified:` line naming what it did not check; a
pass that verified everything is not a pass anyone should believe.

**Fit subagent** — does this plan solve the right problem, the way this module does things?

- **The evidence.** Does the Solution remove the failure the candidate's evidence shows, or
  a symptom of it? A plan that leaves the quoted defect reachable is the finding.
- **ADRs and glossary.** Does the spec contradict an ADR in the owning repository, use a term
  `CONTEXT.md` defines differently, or retire one without saying so?
- **The dominant pattern.** For each kind of operation the spec introduces, grep how the
  module does the same thing in three to five neighbouring places. Five doing it one way is
  the convention whether or not anything documents it; a plan that bypasses it — a static
  call where the module injects, a second base class beside the one every plugin extends —
  is a finding even when the new way is cleaner.
- **A shared package.** Anything the spec adds that no requirement asked for ships to every
  site that installs the module. Name it.
- **Public surface.** A service id, a method signature, a hook, a config schema that sites
  call changes by expand–contract or not at all; a spec that changes one in place is
  blocking.
- **`## Assumed decisions`.** For each: would a maintainer of this module plausibly have
  chosen otherwise? Name the load-bearing ones — those are the questions the batch skipped.

**Executability subagent** — would `/drupal-run` get through this, building what the spec says?

- **Coverage both ways.** Every requirement in the spec lands in some ticket's "What to
  build"; no ticket builds what the spec never asked.
- **Provable at the tier.** A `unit` ticket's criteria name tests at a real seam, and the
  module has — or a ticket creates — a `tests/` to hold them; a `config` ticket's expected
  objects are the complete list; a `visual` ticket's criteria say what the screenshot shows.
- **Edges.** A ticket whose "What to build" needs something a *later* ticket builds is a
  wrong or missing edge; an edge nothing justifies is a needless serialisation. Say which.
- **Self-contained.** The implementer gets the ticket, the spec and the contract, nothing
  else. A ticket that needs more — a decision the spec never made, a file it cannot find
  from those three — is a planning bug the run reports as `BLOCKED`; catch it here.
- **Targets and tiers.** Every `Target:` satisfies the contract's Repositories rule on
  disk — the site repo, or a `jacerider/*` contrib checkout; every tier is one the contract
  can verify.

### P3. Record it in the plan

Append to `plan.md` — the ledger, not this conversation — and present the same text:

```markdown
## Critique — {YYYY-MM-DD}

### Fit
- **blocking** — {finding, quoting the line} → {what would resolve it}
- note — {finding}
_Unverified:_ {one line}

### Executability
- …
_Unverified:_ {one line}
```

A clean axis is one sentence saying what was read and that it held up. A second critique of
the same plan appends a new dated section; in the older section, reword each settled
`- **blocking**` line to `- resolved ({date}, {how}) — …` so pre-flight stops asking about
findings that no longer exist — the same shape as `accepted`, and the history stays
legible. Notes are left as they are.

### P4. Disposition — when someone is there

Per **blocking** finding, through the AskUserQuestion tool:

- **Fix the plan now (Recommended)** — edit the spec where the finding lives, then
  `/drupal-tickets {plan}` rewrites the tickets from it (the plan passes through `drafting`
  again, by that skill's own rules). A finding at the root of the spec goes back to
  `/drupal-spec` instead, and the backlog entry to `open` with the finding as its note.
- **Run anyway** — reword the line `- accepted — {finding}: {reason}`. `/drupal-run`
  pre-flight stops asking about it; the record stays.

Notes need no answer. In an unattended context — `/drupal-tickets --auto`, a batch — nothing
is asked: the section is written, the counts travel in the summary, and pre-flight is where
a person first meets the blocking ones.
