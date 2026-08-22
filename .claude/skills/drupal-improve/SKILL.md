---
name: drupal-improve
description: "Scan a Drupal module — typically a jacerider/* package, from within a site that installs it — for graded improvement candidates, keep a per-module backlog, and hand the chosen one to /drupal-spec. Use when asked what could be improved, cleaned up, or modernised in a module, or to audit a package's architecture."
argument-hint: "[module name]"
disable-model-invocation: true
---

# /drupal-improve

The one skill in this pipeline that **generates** intake instead of carrying it. Scan a
module for improvement candidates with evidence behind them, grade each, record them all,
and feed the chosen one into `/drupal-spec` — from there it is ordinary pipeline work:
spec → tickets → run.

Standalone by design. The few concepts it leans on are defined here, not borrowed:

- A module is **deep** when its interface is much simpler than what it hides, **shallow**
  when using it is as complicated as reading its implementation would have been.
- The **deletion test**: would deleting this piece concentrate its complexity somewhere
  sensible, or just relocate it? "Concentrates" marks a real candidate.
- **Blast radius**: what breaks when this changes. For a `jacerider/*` package the unit of
  blast is a *site*, and there are roughly thirty.

Read `$SITE/.claude/drupal.md` first — the Repositories table locates the module and says
whether a resulting plan could even commit to it, and the Gates rows say which sweeps this
site can run.

## Entry modes

- **`/drupal-improve {module}`** — the full scan: Steps 1–3b, then pick and grill.
- **`/drupal-improve {module} {candidate}`** — a number or name that matches an entry in
  `docs/improvements/{module}.md`: **skip the sweeps entirely**. Load that candidate's
  entry and its quoted evidence from the backlog, re-read the files it names to get
  current, and go straight to Step 4's grilling. This is the resume path — grilling in a
  fresh session needs only the backlog, which is exactly why evidence lives in the file
  rather than in the conversation that found it.
- A named candidate that is `rejected` is settled — say so, quote the recorded reason, and
  stop rather than re-litigating. One already `planned` points at its plan. A partial brief
  under an `open` candidate means an earlier grilling was interrupted: treat its settled
  decisions as settled and resume the frontier from what is still open.

## Step 1: Pick the target and scope the scan

A named module resolves against the contract's Repositories table, or
`web/modules/custom/`. No name given → find the hot spots and propose targets instead of
guessing:

```bash
git -C "$PKG" log --oneline --since="18 months ago" --name-only | \
  grep -E '\.(php|module|inc|install|theme)$' | sort | uniq -c | sort -rn | head -15
```

Improvement pays where change keeps happening — weight recently-churned files first, and
say when a module is so quiet that scanning it is probably not worth the evening.

Scanning is read-only, so a detached-HEAD checkout scans fine — but note it in the output:
the resulting plan needs `pkg work {name}` before pre-flight will accept it.

Read the site's `CONTEXT.md` and the module's docs first, and any ADRs in reach: candidates
use the glossary's names, and an ADR is a decision already made — re-litigate one only when
the friction is strong enough to say so out loud, marked as such.

**Read the backlog before scanning.** If `docs/improvements/{module}.md` exists, its
**rejected** entries are settled — never re-proposed — and its **open** entries get their
evidence refreshed rather than duplicated.

## Step 2: Sweep

The verify gates scope to changed files on purpose; this is the one place full-module
sweeps belong. Run what the contract offers, skip what it lacks with the contract's reason:

```bash
ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice {module-path}     # whole module
ddev exec vendor/bin/phpstan analyse --level=6 {module-path}                  # above the gate's level
ddev exec vendor/bin/drupal-check {module-path}                               # deprecations, when installed
```

Findings here are **evidence for candidates, never gate failures** — the gate's level is
the standard the code must meet; the raised level is a lens for latent weakness, and a wall
of level-6 findings in one service is a fact about that service worth grading, not a fault
to report line by line.

Then read the module the way a reviewer would, looking for the friction static tools miss:

- **Shallow services and plugins** — an interface as fiddly as the code it wraps; callers
  that must understand the internals to call it.
- **Procedural weight** — a `.module` file carrying logic that belongs in services, event
  subscribers, or plugin classes; hooks doing work instead of delegating.
- **`\Drupal::` in classes** where injection was available, as a *pattern* — one call is a
  lint fix, thirty are an architecture candidate.
- **Untested seams** — services and plugins with real logic and nothing in `tests/`; count
  what exists against what has behaviour worth testing.
- **Duplication across the module**, and near-duplication across sibling `neo_*` packages
  worth naming even though fixing it spans repos.
- **Cache metadata and access patterns** repeated by hand where a base class or trait
  should own them.
- **Dead weight** — apply the deletion test to anything unused or vestigial.

## Step 3: Grade and record

Each candidate is written for a reader deciding whether to spend a plan on it:

```markdown
### {Candidate name, in glossary vocabulary}

**Strength:** Strong | Worth exploring | Speculative
**Where:** {files / services / plugin types}
**Friction:** {what hurts today, with the evidence quoted — churn counts, phpstan
findings, the missing tests, the duplicated hunks}
**Change:** {plain description of the improvement}
**Blast radius:** internals only | public API — {what sites touch; API changes get an
expand–contract note, since /drupal-tickets will sequence them that way}
**Verified by:** {the tier(s) the resulting tickets would use — a candidate no tier can
verify is flagged, not hidden}
**Status:** open
```

Write or update `docs/improvements/{module}.md` in the **site repo** — the backlog, not a
report. Ordered by strength, dated per scan, statuses maintained forever: `open`,
`planned → docs/plans/{plan}/`, `rejected — {reason}`. The rejected entries are why a
re-scan six months from now does not re-argue the same case, and the file living in the
site repo (not the package) is deliberate: writing into the package checkout would dirty a
repo pre-flight requires clean. Known cost, recorded: another site scanning the same module
does not see this backlog.

## Step 3b: Render the report, and open it

The backlog is the record; a scan is *judged* visually. Write a self-contained HTML report
to the temp directory — nothing lands in the repo — and open it before asking anything:

```bash
REPORT="${TMPDIR:-/tmp}/drupal-improve-{module}-{YYYYMMDD-HHMM}.html"
open "$REPORT"    # macOS
```

**Self-contained means it**: inline CSS, no CDN scripts, no external requests — it must
render offline and still render in a year. Design it properly rather than dumping the
markdown into tags:

- A header: module, scan date, and the sweep in numbers (files, churn window, findings per
  tool, test coverage counted against services with behaviour).
- One card per candidate: the strength grade as a colour-coded badge, files, friction with
  the evidence quoted, the change, blast radius, verifying tier.
- A **before/after visual** per candidate, hand-built from divs/SVG — boxes and arrows are
  enough. Show the shape of the problem: the wide interface collapsing to a narrow one, the
  scattered call sites gathering behind a seam, the procedural block moving into a service.
- A closing **top recommendation** section: which one first, and why.

Re-running against a module whose backlog already exists re-renders the report from it even
when the scan adds nothing new — the report is presentation, regenerated at will; the
backlog file is the truth.

Then tell the user the report path, give the one-line top recommendation in the terminal
too, and ask: which one, if any?

## Step 4: Grill the chosen candidate

A picked candidate is not handed off — it is **grilled to a shared understanding right
here**, because the questions a refactor turns on are decisions, and every one silently
assumed now resurfaces as a rewrite later.

Work it as a design tree in **frontier rounds** — the same mechanic `/drupal-spec` uses,
vendored: each round asks every question whose prerequisites are settled, numbered, each
with a recommended answer; facts get looked up, never asked; a question depending on an
answer still open this round waits for the next. Done when the frontier is empty.

The refactor's tree, roughly in dependency order:

1. **Constraints** — what cannot change: the public API sites call, config schemas already
   deployed, behaviour other `neo_*` packages depend on.
2. **The deepened interface** — its exact shape, in glossary vocabulary. What does a caller
   see, and what disappears behind it?
3. **What sits behind the seam** — what moves in, what dissolves, what the deletion test
   already condemned.
4. **Migration order** — expand–contract for anything public: what is added beside the old,
   how call sites move in batches, when the old form dies.
5. **What survives** — which existing tests still hold, which new seams need tests, and the
   tier each resulting ticket verifies at.
6. **Out of scope** — the neighbouring improvements this plan deliberately does not absorb.

Side effects happen inline, as decisions crystallise: a resolved term goes into
`CONTEXT.md` the moment it resolves; a decision that is hard to reverse, surprising without
context, *and* a genuine trade-off gets an ADR offered — all three or none, naming the
failing criterion when declining.

**Settle the answers into a brief** appended under the candidate's backlog entry: the
settled decisions, tight, in glossary vocabulary. Then mark the candidate `planned`.

If instead the user **rejects** the candidate with a load-bearing reason → `rejected` with
the reason, and offer an ADR framed as "so a future scan does not re-suggest this" when the
reason meets the three-part test. Nothing chosen → the backlog and report stand; that was
still a useful scan.

## Step 5: Hand off to the pipeline

This skill cannot invoke `/drupal-spec` (it is user-invoked by design), so end by saying
exactly what to run:

> Run `/drupal-spec {module}: {candidate name}` — the brief is in
> `docs/improvements/{module}.md`, and the interview will skip: the decisions are settled.

`/drupal-spec`'s fully-specified check reads the brief, verifies the named things exist,
and goes straight to writing the spec. From there it is ordinary pipeline work: the plan
targets the package's repository, pre-flight branches it, the gates verify at the declared
tiers, commits land inside the package repo, and nothing is pushed.

## Done when

The backlog reflects the scan — every candidate graded, evidenced, statused, nothing
rejected re-proposed — and the report has been rendered and opened. If a candidate was
picked: its frontier is empty, its brief is in the backlog, and the user has the exact
`/drupal-spec` command to run next.
