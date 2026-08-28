---
name: drupal-review
description: "Review a branch on two independent axes — Drupal standards, and faithfulness to the spec or ticket that asked for it — across every repository the work touches. Use to review a pipeline run's branch, any feature branch, or changes since a commit, tag, or merge-base."
argument-hint: "[branch, commit, tag, or plan name]"
disable-model-invocation: true
---

# /drupal-review

Two independent passes, run as parallel subagents so neither pollutes the other, reported
side by side and never merged. A change can follow every standard and implement the wrong
thing, or do exactly what was asked while breaking the site's conventions — conflating the
axes lets one failure hide the other.

Usable on any branch, not only pipeline-generated ones. Ported shape: mattpocock's
code-review; the Drupal content of the Standards axis is what this adds.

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
plan name (which means `feature/{plan}`). None given → ask.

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
the ~30 a shared package ships to — reach the defect *today*? That single call is what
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
- **Fix before adopting** — for anything live, or anything the user wants dead first; the
  fixes become their own plan and the branch waits.
- **Accept** — recorded in the backlog as `rejected — accepted at review: {reason}` and
  published the same way, so the issue closes with that reason and no future scan or review
  re-litigates it.

Worth-a-second-look items get the same three ways as a single batch, defaulting to accept.
