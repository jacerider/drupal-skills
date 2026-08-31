---
name: drupal-improve
description: "Scan a Drupal module — typically a jacerider/* package, from within a site that installs it — for graded improvement candidates, keep a per-module backlog, and hand the chosen one to /drupal-spec. Use when asked what could be improved, cleaned up, or modernised in a module, or to audit a package's architecture."
argument-hint: "[module name] [candidate | \"a finding, in your words\"]"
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
  blast is a *site*, and nobody knows how many install it — never write a count.

Read `$SITE/.claude/drupal.md` first — the Repositories rule says whether a resulting plan
could even commit to the module (a `jacerider/*` contrib checkout), and the Gates rows say
which sweeps this site can run.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Entry modes

- **`/drupal-improve {module}`** — the full scan: Steps 1–3b, then the pick.
- **`/drupal-improve {module} {candidate}`** — a courtesy redirect: working a specific
  candidate is `/drupal-spec {module} {candidate}`'s job (it reads the backlog entry and
  interviews from there). Say so, print that command, and stop — do not re-scan.
- **`/drupal-improve {module} "{a finding, in your words}"`** — a **targeted scan**: one
  candidate for one thing already known — a loose thread a spec or a review named, a smell
  noticed in passing — without re-scanning the module. Text that names no existing
  candidate (by number or title) is a finding. Read the backlog and the package's issues
  first, as Step 1 says; if it is already a candidate — open, planned or rejected — say
  which and stop. Otherwise gather evidence for that finding alone: read the files it
  names, run the Step 2 sweeps scoped to them, count the call sites. Grade it and write
  **one** entry in the Step 3 shape, **appended** to the backlog — its ordinal is the next
  number and nothing above it moves — publish it per *Cross-site memory*, print the entry
  in place of the report, and end at Step 4 with the pick, which is usually
  `/drupal-spec {module} {n}` for the entry just written.
  **A finding that reads as a bug report** — a page, a button, a behaviour that does not
  happen or does the wrong thing — is `/drupal-triage`'s: it reproduces before it writes,
  which a scan never does. Say so, print `/drupal-triage {module} "{the finding}"`, and
  stop, the same courtesy as the candidate redirect above.

## Step 1: Pick the target and scope the scan

A named module resolves to its contrib checkout (`web/modules/contrib/{name}`, per the
contract's Repositories rule), or `web/modules/custom/`. No name given → find the hot spots and propose targets instead of
guessing:

```bash
git -C "$PKG" log --oneline --since="18 months ago" --name-only | \
  grep -E '\.(php|module|inc|install|theme)$' | sort | uniq -c | sort -rn | head -15
```

Improvement pays where change keeps happening — weight recently-churned files first, and
say when a module is so quiet that scanning it is probably not worth the evening.

Scanning is read-only, so a detached-HEAD checkout scans fine — but note it in the output:
the resulting plan needs `pkg work {name}` before pre-flight will accept it.

Read the module's own `CONTEXT.md` and `docs/adr/` at its package root first — that is where
its vocabulary and settled decisions live — then the site's `CONTEXT.md` and the module's
README: candidates use the glossary's names, and an ADR is a decision already made — re-litigate one only when
the friction is strong enough to say so out loud, marked as such.

**Read the backlog before scanning.** If `docs/improvements/{module}.md` exists, its
**rejected** entries are settled — never re-proposed — and its **open** entries get their
evidence refreshed rather than duplicated. Then read the package's issues the same way —
`.claude/skills/drupal-improve/issues.sh list {module}` (see *Cross-site memory* below): a
closed issue, or one labelled `rejected`, is settled on every site, and an open
`status:planned` one is work another site already specced. Pull either into the local file
when it is not there (`rejected — {its closing comment}` / `planned → docs/plans/{plan}/
elsewhere (#n)` — the issue never says which site, by design: the package repositories are
public), so this scan neither re-proposes nor re-plans it. The local file wins: an
entry the user set back to `open — reopened {date}: {why}` is open here whatever the issue
says, and the next `publish-candidate` reopens the issue to match. A `LOCAL` line on stdout
means no GitHub remote or no `gh` login: say so once and continue with the file alone.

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

Three optional fields belong to `/drupal-triage`, which writes entries in this same shape:
`**Category:** bug | enhancement`, `**Reproduced:**` and a `**Brief:**` block. A scan never
writes them; every reader keys on field names, so an entry with or without them parses alike.

Write or update `docs/improvements/{module}.md` in the **site repo** — the backlog, not a
report. Ordered by strength, dated per scan, statuses maintained forever: `open`,
`planned → docs/plans/{plan}/ on {site}`, `rejected — {reason}`. The rejected entries are
why a re-scan six months from now does not re-argue the same case. The file lives in the
site and not the package because it is one site's work state, and a package ships to every
site that installs it; what the other sites need to know travels as the package's GitHub
issues instead — *Cross-site memory*, below.

**Three statuses, and no fourth.** In particular there is no `done`: `planned → {plan}` is
not terminal, and whether that work shipped is read from the plan it names — `Status: complete`
in its `plan.md`. Recording completion here too would be a second copy of a fact that already
exists, free to go stale the moment a plan is resumed or rolled back. A reader wanting "what
still needs doing" resolves the link; it does not need a new word.

**A candidate folded into other work is `rejected — folded; {where it arrives}`, not `open`.**
`rejected` means settled and never re-proposed, which is exactly the case — the work happens,
just not as its own plan. Leaving it `open` puts it back in front of `/drupal-spec` on every
bare invocation and in every listing of what is left to do.

### Cross-site memory — the package's GitHub issues

A package is installed by many sites, and each site's backlog is invisible to the others.
The record that crosses sites is an issue on the package's own repository, kept by
[`issues.sh`](issues.sh): created here, carried through the spec, the tickets and the run,
and closed when git can prove the work is on the package's branch. Every publish renders the
issue body whole from the local entry — so re-running is idempotent — and writes
`**Issue:** owner/name#n` into the entry, so every later step finds the same issue.

After the backlog is written, once per new or refreshed candidate:

```
.claude/skills/drupal-improve/issues.sh publish-candidate --site "{site root}" --module {module} --candidate {n}
```

`ISSUE …: created|updated` on stdout is the receipt. `LOCAL …` (exit 3) means the module's
origin is not GitHub or `gh` is not logged in: one line in the output, the file stands,
nothing else changes. Never block on it, and never ask for a login mid-scan.

**Entries with no `**Issue:**` line** — a backlog that predates this — are offered once,
through AskUserQuestion: *publish them now* (Recommended) / *keep local*. Publishing is
`publish-candidate` per entry, as above. For a whole site with many backlogs and plans,
`issues.sh backfill --site . --dry-run` prints what would happen and the same command
without `--dry-run` does it, once; a second run changes nothing.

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
too, and put the pick through the **AskUserQuestion tool**: the strongest candidates as
options — the top recommendation first, labelled "(Recommended)", each description one
line of why — plus an explicit "Leave the backlog as-is" option. A candidate beyond the
option limit is reachable through the tool's free-text path; never replace the tool with a
prose "which one?" the user has to answer by essay.

## Step 4: Record the decision

This skill's job ends at the pick — the interview that turns a candidate into a spec is
`/drupal-spec`'s, which knows how to read the backlog. Three outcomes:

- **Picked** → say exactly what to run, and stop (this skill cannot invoke another):

  > Run `/drupal-spec {module} {number}` — it reads the candidate and its evidence from
  > `docs/improvements/{module}.md`, grills you through the open decisions, writes the
  > spec, and marks the entry `planned`.

- **Rejected with a load-bearing reason** → `rejected` with the reason in the backlog, and
  an ADR offered — framed as "so a future scan does not re-suggest this" — when the reason
  is hard to reverse, surprising without context, *and* a real trade-off. All three or
  none, naming the failing criterion when declining. Then `publish-candidate` for that
  entry, so the package's issue closes with the reason and no other site re-proposes it.
- **Nothing chosen** → the backlog and report stand; that was still a useful scan.

From `/drupal-spec` onward it is ordinary pipeline work: the plan targets the package's
repository, pre-flight branches it, the gates verify at the declared tiers, commits land
inside the package repo, and nothing is pushed.

## Done when

The backlog reflects the scan — every candidate graded, evidenced, statused, nothing
rejected re-proposed — the report has been rendered and opened, and the user either has
the exact `/drupal-spec` command for their pick or has left the backlog to stand.
The backlog file is deliberately **left uncommitted** for the user's review; committing it
is their step. `/drupal-run` treats `docs/improvements/` as pipeline workspace, so it
blocks nothing.
