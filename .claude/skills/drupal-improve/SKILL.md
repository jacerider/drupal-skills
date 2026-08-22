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

End the scan with a one-line **top recommendation** and the question: which one, if any?

## Step 4: Roll the chosen one into the pipeline

- The user picks a candidate → mark it `planned`, then start `/drupal-spec` with the
  candidate **and its evidence** as the request. The scan already did the discovery, so the
  interview starts warm — the questions left are the genuine decisions (exact interface,
  migration order, what stays out of scope), not the facts.
- The user rejects one with a load-bearing reason → mark it `rejected` with the reason. If
  the reason is hard to reverse, surprising without context, *and* a real trade-off, offer
  an ADR — all three or none, and say which failed when declining.
- Nothing chosen → the backlog holds; that was still a useful scan.

The resulting plan targets the package's repository, so everything downstream already
works: pre-flight branches the package, the gates verify at the declared tiers, commits
land inside the package repo, and nothing is pushed.

## Done when

The backlog file reflects the scan — every candidate graded, evidenced, and statused;
nothing rejected re-proposed — and either a chosen candidate has started `/drupal-spec`, or
the user has explicitly left the backlog to stand.
