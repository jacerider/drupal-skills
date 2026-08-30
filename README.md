# Drupal Agent Pipeline

Nine skills that carry a piece of Drupal work from intake to committed code, with
verification built for Drupal rather than for a fast JS test suite. This repo is where they
are developed; they run inside a real DDEV site.

**Status: in trial on wps.** Eight of the nine exist and are being exercised on a live
site; `/drupal-handoff` waits on that trial's findings (ticket 10), and nothing is promoted
to `~/.claude/skills` until it passes. Design record:
[docs/plans/drupal-pipeline/](docs/plans/drupal-pipeline/).

| Usage (`[]` = optional) | One line | Exists |
|---|---|---|
| `/drupal-setup` | Once per site: write the site contract, print the pipeline | ✅ |
| `/drupal-improve [module] [candidate \| "finding"]` | Scan a module for graded candidates, or grade one finding | ✅ |
| `/drupal-backlog [module]` | Plan a whole backlog unattended: spec + tickets per candidate | ✅ |
| `/drupal-spec [request \| module N] [--auto]` | Interview a request into a spec | ✅ |
| `/drupal-tickets [plan] [--auto]` | Break a spec into tiered tickets with a validated DAG | ✅ |
| `/drupal-run [plan]` | Execute the tickets unattended; commit per repository; report | ✅ |
| `/drupal-review <target>` | Review a branch on two axes across every repo — or critique a plan before it runs | ✅ |
| `/drupal-triage [module] ["bug or request"]` | Reproduce a bug, check it isn't built or declined, write a ready-for-agent brief | ✅ |
| `/drupal-handoff` | Compact an interrupted run for a fresh context | after trial |

Every bracketed argument can be omitted — each skill then selects deterministically (the
exactly-one candidate proceeds, several get offered, none gets said plainly), and `--auto`
takes every recommended answer while recording each assumption. Details per section.

## 0 — Install into a site for trial

Skills here are only visible to sessions started in this directory. To trial them on a real
site, copy them into that site's `.claude/skills/` (copy, never symlink):

```bash
cp -R .claude/skills/drupal-* ~/Sites/augustAsh/wps/.claude/skills/
```

Only the `drupal-*` directories — the site's own `neo-*` skills stay untouched. Add
`.claude/skills/drupal-*` to the site's `.gitignore` so trial re-copies never show up as
dirt. Start a **new session** in the site directory so they get picked up. To update after
editing here, re-run the copy; to remove, delete the `drupal-*` directories from the site.

**Who commits what:** the authoring skills (spec, tickets, improve, triage) write files
and leave them uncommitted — `docs/plans/`, `docs/improvements/`, and the `CONTEXT.md` and
`docs/adr/` of whichever repository owns them — for you to review; the pipeline never
counts them as dirt, in any repository, and the `**Issue:**` lines the skills write into
them (§2c) are ordinary edits to those files. A package's glossary and ADRs sit **inside
the package** (see §3). The run commits ticket work inside each target repository, and
when you choose to **merge** at its last question it first commits the plan's glossary and
ADRs on the feature branch as their own docs commit (§5) — so adoption leaves no package
dirty. The site's `docs/plans/` and `docs/improvements/` are the ledger and stay yours to
commit in your own conventions. Nothing is ever pushed.

## 1 — `/drupal-setup` (once per site)

Inspects the site — DDEV project, gates, config layout, splits, which `jacerider/*`
packages are commit-eligible git checkouts — and writes **the site contract**,
`.claude/drupal.md`. Every other skill reads it instead of asking.

- It detects from evidence, not intent: a `grumphp.yml` with no `vendor/bin/grumphp` is
  recorded as the mirage it is.
- It ends by printing the **resolved pipeline**: what fires at each of the five phases
  (`pre-run` · `pre-ticket` · `verify` · `pre-commit` · `post-run`).
- Read the file it writes; it is meant to be hand-edited, and it is committed.
- Re-running later reports drift against the site instead of overwriting.

## 2 — `/drupal-improve [module] [candidate | "finding"]` (optional — generates work)

Point it at a module (typically a `jacerider/*` checkout) or let it find hot spots from git
history. It runs the full-module sweeps the gates deliberately don't, grades candidates
(Strong / Worth exploring / Speculative) with evidence and blast radius, opens a visual
HTML report, and keeps a backlog at `docs/improvements/<module>.md`. Read-only — safe
anywhere, anytime. Three ways in:

```
/drupal-improve neo_build        →  the full scan: sweep, grade, open the report, write the backlog
/drupal-improve neo_build 3      →  a redirect: working a candidate is /drupal-spec's job; it prints the command
/drupal-improve neo_font "getGoogleUrl() ships every declared family, not the roles' two"
                                 →  a targeted scan: one graded candidate for a finding you already
                                    have — a loose thread a spec or review named — with no re-scan.
                                    Appended to the backlog (nothing renumbers), published, handed on.
```

The scan ends by asking which candidate to pursue. **Picking one does not start the design
conversation here** — it hands you the exact next command:

```
/drupal-spec neo_build 3         →  take candidate 3 from the backlog into a spec
```

Run that now, in a new session, or next week — the backlog file carries everything the
interview needs (evidence is quoted into it at scan time), so nothing depends on the
session that ran the scan. A **bug report** is not a finding — "the Test loader button does
nothing" goes to `/drupal-triage` (§2d), which reproduces it first; the targeted scan
redirects there when it sees one. Before any scan it reads the backlog *and* the package's GitHub
issues (§2c), so a candidate rejected or planned anywhere is never re-proposed. To plan many
candidates in one unattended pass instead, see §2b, `/drupal-backlog`.

## 2b — `/drupal-backlog [module]` (optional — plan a whole backlog, unattended)

One multi-select up front — every open candidate with its grade, Strong + Worth exploring
recommended — then it walks the list **serially**: a fresh subagent per candidate follows
`/drupal-spec --auto` then `/drupal-tickets --auto`, so each plan is written in its own
context and later candidates can see earlier plans. A candidate that hits a genuinely
unrankable question is skipped and left `open` with the question recorded; the batch
continues. After each plan, the orchestrator — never the subagent that wrote it —
critiques it (§6, plan mode) before the next candidate starts. It ends with one
**portfolio table** — plans, tickets, tiers, targets, assumed decisions, blocking
findings, cross-plan overlaps — and a suggested run order, appended to the backlog file.
It plans; it never runs. Then `/drupal-run` one plan at a time, reviewing between.

## 2c — GitHub issues: the cross-site record of a package's work

The files under `docs/` are **this site's** ledger. A package is installed by many sites, so
each unit of work on a package is also **one issue on the package's GitHub repository**
(`jacerider/<module>`, label `improve`), carried from candidate to closed:

| Stage | Who moves it | Issue |
|---|---|---|
| candidate recorded | `/drupal-improve` (scan or targeted), `/drupal-review` filing a finding | created, `status:open` |
| spec written | `/drupal-spec` | retitled to the spec, `status:planned` |
| tickets written | `/drupal-tickets` | ticket table in the body |
| run complete | `/drupal-run` | ticket statuses and commits in the body; still open |
| **adopted** (merged at the run's last question) | `/drupal-run` | **closed, `adopted`** — only once git proves every commit on the package's branch |
| rejected — at scan, at review, or by an interview that kills it | the skill that decided | closed, `rejected`, the reason as the closing comment |
| needs a decision, batch failure, halt | `/drupal-backlog`, `/drupal-run` | a comment |

Everything on GitHub is **rendered from the local files** by
[`issues.sh`](.claude/skills/drupal-improve/issues.sh), whole, every time — nothing is
authored there, re-running changes nothing, and the entry, `plan.md` and `spec.md` carry
`**Issue:** owner/name#n` so every later step finds the same issue. Specs, tickets and runs
stay local files: the site repos are not on GitHub, and the run's ledger is machine-written
and re-read every loop. `CONTEXT.md` and ADRs are the other direction — documentation that
travels *with* the package (§3); one site's work state never does. **Nothing sent to GitHub
names a site** — the package repositories are public, so bodies, markers and comments carry
the plan name and never the DDEV project; another site pulling an entry in records it as
`planned → … elsewhere`. The local text an issue quotes is scrubbed on the way out: every
site name known on this machine (`ddev list`, the site and client directories beside this
one) becomes "this site" or "another site", the site repository in a commit row becomes
`site`, a count of sites ("roughly thirty sites") becomes "many sites", and a `WARN` line says
how many were replaced so the local entry can be reworded.

**Needs `gh auth login` once.** Without it — or offline, or for a site-only module with no
GitHub remote — every skill still writes the local file and prints one `LOCAL` line; nothing
waits, nothing asks mid-run. Calls retry on GitHub's rate limit and the backfill paces itself.

**A site that predates this** — plans and backlogs with no `**Issue:**` lines — is
published once, in place:

```
.claude/skills/drupal-improve/issues.sh backfill --site . --dry-run   →  the table of what would happen
.claude/skills/drupal-improve/issues.sh backfill --site .             →  do it; a second run changes nothing
.claude/skills/drupal-improve/issues.sh backfill --site . --refresh   →  re-render every published issue from the files
```

Plans already adopted (commits on `develop`) arrive closed; everything else arrives open in
its current state. Comments are posted once and never re-rendered.

**Reopening a rejected candidate** is a decision, so it lives in the backlog, not on GitHub:
`/drupal-spec <module> <n>` on a rejected entry quotes the reason and offers to reopen it —
the status becomes `open — reopened {date}: {why}`, the issue reopens with that comment, and
the interview runs. By hand: make that status edit yourself and run
`issues.sh publish-candidate --module <module> --candidate <n>`. The same issue then
carries the rest of the lifecycle. `--auto` runs and batches never reopen anything, and an
entry you set back to `open` wins over the closed issue at the next scan.

## 2d — `/drupal-triage [module] ["bug or request"]` (something is broken or wanted)

The intake. Give it a sentence — `/drupal-triage neo_loader "the Test loader button on the
settings form does nothing — the loader disappears too soon"` — and it classifies the
request (`bug` / `enhancement`), searches the codebase **by domain concept** for the
behaviour already existing (and says where it looked), checks the backlog, the package's
closed issues and its ADRs for a prior rejection, and — for a bug — **reproduces it before
writing anything**, through the contract's browser row for a page or `ddev drush` for the
rest, reading the code path it exercised to name the cause. Then it recommends one of the
five states and asks:

| State | What gets written |
|---|---|
| ready-for-agent | a backlog entry with a durable **Brief** — interfaces by name, testable criteria, out of scope; `/drupal-spec <module> <n>` then writes the spec **without an interview** |
| needs info | the same entry, `open — needs info: …` with specific questions |
| ready for human | `open — ready for human: …` saying why an agent cannot |
| wontfix | `rejected — …`; already built: `rejected — already built: where it lives` |

Every state is an ordinary backlog entry, so the package issue (§2c, with GitHub's `bug`
label), the sidebar and the rest of the pipeline work unchanged; there is no tracker and
no other file. Bare `/drupal-triage` lists the entries waiting on an answer or a human. It
never interviews — a vague enhancement is handed to `/drupal-spec` with the request.

## 3 — `/drupal-spec [request | module N] [--auto]` (a request becomes a spec)

**Planning a new site feature is this skill.** Describe the feature —
`/drupal-spec "member directory with filterable specialties"` — and the frontier
interview, the glossary, and the ADR discipline do the rest (that combination is the
`grill-with-docs` idea, vendored). No module, no backlog, no package required: tickets
targeting only the site repo are the normal case, and the whole pipeline downstream works
the same.

Three ways in:

- **A feature request** — `/drupal-spec` plus the ask. It explores the codebase first
  (exported config is the data model), then interviews toward a spec.
- **Bare `/drupal-spec`** — nothing given: it offers the `open` candidates from every
  `docs/improvements/*.md` backlog, strongest first, and the one you pick proceeds as a
  candidate. Nothing queued → it says so and points at `/drupal-improve`.
- **A backlog candidate** — `/drupal-spec <module> <n>`, e.g. `/drupal-spec neo_build 3`.
  It loads that candidate and its quoted evidence from `docs/improvements/<module>.md` —
  no re-scan — and grills through the refactor's open decisions: constraints, the new
  interface, what moves behind it, migration order, what survives, out of scope. On the
  way out it marks the backlog entry `planned` with the plan link — or `rejected` with the
  reason, if the interview honestly kills the candidate (a valid outcome; no spec is
  written and future scans won't re-pitch it).
- **A triaged entry** — the same command on an entry `/drupal-triage` wrote (§2d): its
  `Brief` is the fully specified case, so the spec is written from it with **no
  interview** and the criteria go to the tickets verbatim.

Add `--auto` to take every recommended answer without being asked — the spec then carries
an **Assumed decisions** section listing each one, so review means scanning assumptions
instead of answering questions. Only a genuinely unrankable question still stops.

**Versus Claude's plan mode:** plan mode designs *this session's* work and evaporates
with it. `/drupal-spec` leaves durable artifacts — `spec.md`, glossary, ADRs — that feed
`/drupal-tickets` → `/drupal-run` with gates, a snapshot, and per-repository commits.
Exploratory work that stays in-session: plan mode. Anything that should end as tickets, a
run, and a committed record: this skill.

Either way the interview runs in frontier rounds — every question numbered with a
recommendation, must-answers separated from stated defaults — maintaining the owning
repository's `CONTEXT.md` as terms resolve and offering an ADR only when a decision is hard
to reverse, surprising, *and* a real trade-off. A fully-specified request skips the
interview entirely. Output: `docs/plans/<plan>/spec.md`.

**Glossaries follow repositories.** The site's `CONTEXT.md` holds only the site's own
domain; a package's vocabulary and ADRs live at that package's root
(`web/modules/contrib/neo_build/CONTEXT.md`, `…/docs/adr/`) and travel with it to every
site that installs it — so `/drupal-spec neo_build 3` on another site starts from the same
words, not a second glossary. Entries are definitions, clustered by concept, never a
section per spec; history and reasoning go to the plan and to ADRs. A site whose
`CONTEXT.md` predates this rule is offered, on its next `/drupal-spec`, a move of each
misplaced section into its package. Rules:
[CONTEXT-FORMAT.md](.claude/skills/drupal-spec/CONTEXT-FORMAT.md).

**Who reads an ADR, and how it travels.** The skills first: `/drupal-spec` reads the owning
repository's ADRs before it interviews, `/drupal-improve` treats one as a decision already
made and never re-proposes it (`neo_image`'s 0011 is what keeps every scan from re-pitching
a method collapse that is wrong for `private://`), and `/drupal-review`'s plan mode checks
a spec against them. Then any later session on any site the package ships to; then you, in
Tower, asking why something is duplicated. A package ADR reaches the other sites by the
ordinary route — commit it in the package, `pkg push`, release, `pkg update` — and an
uncommitted or unpushed one reaches nobody; `pkg status` shows both. The shape is forty
lines at most, the decision as the title, an `Issue:` line as the reference that exists on
every site (the plan directory exists on one).

## 4 — `/drupal-tickets [plan] [--auto]` (a spec becomes a plan)

No plan named? It finds the specs that have no tickets yet: exactly one → names it and
proceeds, several → asks which, none → says whether everything is already ticketed (that
is `/drupal-run`'s territory) or nothing is specced yet. It never re-tickets an approved
breakdown unless you name the plan explicitly.

Vertical slices, each declaring **blocked-by**, **target repository**, and **tier**:

- `lint` — phpcs + phpstan on changed files. The floor under everything.
- `unit` — a PHPUnit test at a real seam, written first and observed red.
- `config` — a scoped export; the ticket enumerates its expected config objects and any
  drift outside that list halts the run.
- `visual` — build + screenshot checked against the acceptance criteria.

It validates the DAG (cycles reported with the path), tags genuinely parallel-safe tickets
`isolated`, and shows you the table, the graph, and every config ticket's object list
**before writing anything** — or, with `--auto`, shows them and writes without waiting for
approval (validation never skipped; the plan notes the auto-approval). Output: `docs/plans/<plan>/plan.md` + `tickets/`.

## 5 — `/drupal-run [plan]` (walk away)

No plan named? It finds the runnable plans (`ready` to start, or `in_progress` to resume):
exactly one → names it and asks a single confirming question — a snapshot and branches
should never begin on an inference — several → lists them with statuses, none → says so.

**Pre-flight refuses before touching anything**: a dirty tree in any *target* repository
(named per repo — the site repo only counts when the plan actually commits there, and the
pipeline's own uncommitted outputs never count), Neo DEV mode (`_neo.lock`), tickets whose
tier the site can't verify, targets the contract doesn't allow, another plan mid-flight. Then it takes a DDEV snapshot, creates `feature/<plan>` in the site repo and every
target package, and writes the rollback block into `plan.md` — all four legs: database, git
state, exported config, built assets.

Then the walk: serial by default, **each ticket implemented by a fresh subagent and verified
by a second fresh subagent that did not write the code** — the orchestrator only reads the
ledger, spawns, and commits, so its context stays small all night. The verifier runs the
mechanical checks through one script (`verify.sh`: the lint gate, and the unit gate's
revert-and-rerun) and spends its turns on judgement. One retry with the failure output in
context, then a **full halt** — no ticket runs on damaged state. One
commit per ticket **per repository** (never `git add -A` at the site root — package
checkouts are gitignored there), Conventional Commits with gitmoji, every pre-commit hook
firing normally. **Nothing is ever pushed.** Before each *package* commit, `site-refs.sh`
scans the added lines for the site's DDEV project name, its directory names, its path and
any host path, and halts on a hit: a package runs on many sites, and nothing committed to
one — code, comments, tests, ADRs, the glossary — may name the site it was written on.
`site-refs.sh --repo=<package> --tree --soft` audits a whole package by hand.

**Where the time goes.** About 20 minutes a ticket — implementer 9–17, verifier 4–8,
measured on wps — and about 5 minutes a run for the orchestration itself, so a 3-ticket
plan is an hour and a 10-ticket plan an evening. There is no inline "small plan" mode: one
ticket's implementer alone ends near 130–195K tokens, so the fresh subagents are what keep
the last ticket judged as clearly as the first. The report's `## Timing` block says when
the run actually finished; a run that ends at 1 a.m. and waits on the adoption question
until 9 took an hour, not eight. On a DDEV site with Mutagen enabled, `verify.sh` syncs the
container before every run that must see a change — without it the container tests the
previous file state.

The morning report lists every commit (repository, subject, ticket), repeats the rollback
block, and on a halt names the ticket, the gate, and its output. Every target repo is left
**checked out on `feature/<plan>`, un-merged** — the site runs the result while you review.
A completed run then **asks** whether to merge into `develop` and switch (ff-only, across
all repos or none); a yes first commits the plan's `CONTEXT.md` and ADR changes on the
feature branch as a docs commit per repository (site-reference check included), so the
package is clean after adoption; saying no leaves everything as the run left it and the
commands in the report for after your Tower review. Merging also closes the plan's GitHub issue (§2). A halted run never offers the merge. Resume with `/drupal-run <plan>` — progress
lives in the ticket files, so it continues rather than restarts.

## 6 — `/drupal-review <branch|plan>` (before you keep it)

Two independent passes, side by side: **Standards** (what phpcs can't see — injection,
cache metadata, access, Twig escaping, update hooks) and **Spec** (checked acceptance
criteria are audited as claims; scope creep in a shared package is flagged loudly). Works
across every repository the branch touches, and on branches the pipeline didn't make. It
ends with a **disposition**: each confirmed finding is called live or latent, then filed
as an improvement candidate, marked fix-before-adopt, or accepted out loud — never just
left on the table.

**Plan mode — before the run.** Name a plan that has not run (status `ready`, no
`feature/<plan>` anywhere, or pass `--plan`) and the same two-subagent shape critiques the
spec and its tickets instead of a diff: **Fit** (does it remove the evidenced defect or a
symptom; does it contradict an ADR or the glossary; does it bypass how the module already
does the same thing; unasked-for behaviour in a shared package; public surface changed
without expand–contract; which assumed decisions a maintainer might have taken
differently) and **Executability** (every requirement lands in a ticket and nothing more;
criteria provable at the tier; edges real; tickets self-contained; targets legal). Findings
are **blocking** or notes, quoted to the line, recorded as `## Critique` in `plan.md`. It
runs by itself wherever no person approved the ticket table — `/drupal-tickets --auto` and
every `/drupal-backlog` plan — and `/drupal-run` pre-flight asks about any blocking finding
not yet marked accepted before taking the snapshot. The idea is
[devils-advocate](https://github.com/brandonsimpson/devils-advocate)'s independence gate,
applied at the one point this pipeline had no independent reader; the plugin itself is not
used.

## The sidebar — [extension/](extension/)

A read-only VSCode tree over the same files: every plan with its frontier and blocked
tickets, every backlog with its candidates, a status-bar line while a run is in flight, and
one-click prompts for the next skill. It watches the filesystem and never consults git or
the network — the pipeline's outputs are uncommitted by design. Candidates and plans show
their `#n` with an *Open GitHub Issue* action (a browser tab, nothing sent), and a candidate
whose plan lives on another site reads `planned on <site>` or `planned elsewhere`. Install,
reinstall after a change,
and what it deliberately will not do: [extension/README.md](extension/README.md).

## Extending — a site joins the pipeline without editing it

Any agent or skill on the site declaring a `phase:` in its frontmatter is discovered and
runs; `order:` sorts within a phase, `tier:` scopes a verify step. A site file overrides a
bundled gate of the same `name`. No registry anywhere.

```yaml
---
name: my-site-check
phase: verify
tier: always
---
```

Debugging: `.claude/skills/drupal-run/discover-phases.sh` with no arguments prints all five
phases with explicit empty markers — the fastest answer to "why didn't my step fire?".
Details: [PHASES.md](.claude/skills/drupal-run/PHASES.md) ·
[TIERS.md](.claude/skills/drupal-run/TIERS.md) ·
contract format: [SITE-CONTRACT.md](.claude/skills/drupal-setup/SITE-CONTRACT.md).

## The wps trial (ticket 10)

What "tested" means before anything promotes — pick one real feature that:

1. covers `unit`, `config` **and** `visual` tiers;
2. touches the site repo **and** at least one `jacerider/*` package;
3. runs unattended: `/drupal-spec` → `/drupal-tickets` → `/drupal-run`, then walk away.

While it runs (or after), deliberately make one out-of-scope config change and confirm the
scope check halts with that object named. In the morning: did the report tell you enough
without the transcript? Findings go back into the skills here, then the trial repeats or
`bin/sync.sh` (ticket 14) promotes to `~/.claude/skills`.

Development conventions for this repo itself: [AGENT.md](AGENT.md). Tests:
`./tests/run-tests.sh`.
