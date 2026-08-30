# Spec: Drupal Agent Pipeline

**Plan:** `drupal-pipeline`
**Created:** 2026-08-21
**Status:** ready
**Source:** Design conversation, six grilling rounds, 21 settled decisions.
**Reference:** https://claude.ai/code/artifact/484bfcca-289a-4672-a25f-650b4ad423d6

---

## Problem Statement

Feature development across many Drupal sites has no uniform process. Each feature starts
from scratch: the shape of the work lives in my head, gets partially explained to an agent,
and the agent's output has to be reviewed line by line because nothing declared up front
what "done" meant. There is no durable record of why anything was built, no shared
vocabulary between sessions, and no way to hand a well-specified piece of work to an agent
and walk away.

Two existing repos each solve about half of it. `markshust/hcf` is an autonomous execution
engine — dependency graph, parallel workers, retries, an extensible hook architecture — but
it gates every task on a passing test, has no concept of an incoming issue, and its commit
model would silently discard work in a Drupal site's gitignored package checkouts.
`mattpocock/skills` is an alignment system — triage state machine, spec template, vertical
tracer-bullet tickets, domain glossary — but its `implement` skill is seven lines long and
needs a human driving it.

Neither is adoptable as-is. The half each is missing is the half the other has.

## Solution

A standalone set of nine skills that carry a piece of Drupal work from intake to committed
code, with a verification model built for Drupal rather than for a fast JavaScript test
suite.

The pipeline: an interview produces a **spec**; the spec is broken into **tickets** that are
vertical slices declaring their blocking edges, their target repository, and how they will
be verified; a **run** executes the tickets unattended and commits per repository.

The load-bearing difference from both source repos is the **verification ladder**. TDD can
gate maybe 40% of Drupal work. The rest — views, field and form displays, block layout,
menus, recipes, Twig, Neo components — has no unit-testable seam. Every ticket declares one
of four tiers instead, and the executor enforces whatever that tier requires.

## Prior Art

**This is an adaptation, not a rewrite.** Both source repos are checked out at
`reference/` and every ticket names the specific file it starts from. Where their work
already solves the problem, port it and change only what Drupal forces us to change. The goal
is a better, narrower wheel — not a new one.

| Source | URL | Local |
|---|---|---|
| markshust/hcf | https://github.com/markshust/hcf | `reference/hcf/` |
| mattpocock/skills | https://github.com/mattpocock/skills | `reference/mattpocock-skills/` |

Refresh with `git -C reference/hcf pull` (same for the other). They are gitignored — reference
material, not vendored dependencies.

### What we take, and from where

| Idea | Source |
|---|---|
| Phase enrollment by frontmatter, discovered by script | `hcf/hooks/discover-hooks.sh`, `hcf/HOOKS.md` |
| Enrollment fingerprinting and drift detection | `hcf/hooks/discover-hooks.sh` (`--fingerprint`, `--expect`) |
| Deterministic config resolution instead of prose | `hcf/hooks/resolve-plans-dir.sh`, `resolve-project-dir.sh` |
| Dependency DAG, frontier batching, retry ceilings, resumption | `hcf/skills/plan-orchestrate/SKILL.md` |
| Codebase discovery and permutation brainstorm before questions | `hcf/skills/plan-create/SKILL.md` Phases 1–2 |
| Must-answer vs. will-default question format | `hcf/skills/plan-create/SKILL.md` Phase 2 |
| Red-green-refactor discipline (for the `unit` tier only) | `hcf/agents/tdd-worker.md` |
| Round-based frontier interviewing | `mattpocock-skills/skills/productivity/grilling/SKILL.md` |
| Spec template — problem, stories, decisions, scope | `mattpocock-skills/skills/engineering/to-spec/SKILL.md` |
| Vertical tracer-bullet slices with blocking edges | `mattpocock-skills/skills/engineering/to-tickets/SKILL.md` |
| Expand–contract sequencing for wide refactors | `mattpocock-skills/skills/engineering/to-tickets/SKILL.md` |
| Glossary and ADR discipline, with formats | `mattpocock-skills/skills/engineering/domain-modeling/` |
| Dual-axis review — standards and spec | `mattpocock-skills/skills/engineering/code-review/SKILL.md` |
| Triage state machine and agent briefs | `mattpocock-skills/skills/engineering/triage/` |
| Writing instructions agents actually follow | `mattpocock-skills/skills/productivity/writing-for-agents/SKILL.md` |
| Module scanning for improvement candidates, graded and recorded | `mattpocock-skills/skills/engineering/improve-codebase-architecture/SKILL.md` (adapted) |
| The independence gate applied *before* the run — a plan written unattended is critiqued by readers that did not write it; the dominant-pattern check; the mandatory Unverified line | `brandonsimpson/devils-advocate` (the idea only — see below) |

### What we deliberately do not take

These are the places where copying would import a bug or a mismatch. Each is a decision, not
an oversight.

- **HCF's `git add -A` at the project root** (`plan-orchestrate` Step 4a). In a Drupal site
  `web/modules/contrib/` is gitignored, so this commits none of the package work while
  reporting success. Replaced by per-repository fan-out.
- **HCF's parallel batch execution.** Its workers share one tree and one database. Replaced by
  serial-by-default with explicit isolated tagging.
- **HCF's TDD-only gate.** Requirement equals test name, with no path for work that has no
  seam. Replaced by the four-tier ladder.
- **HCF's eight hook points.** Two of them (`pre-batch`, `post-batch`) can never fire in a
  serial pipeline. Reduced to five.
- **HCF's three-strike retry that continues past a blocked task.** Safe with independent
  parallel tracks; not safe serially on a shared database. Replaced by retry-once-then-halt.
- **mattpocock's `implement` skill.** Seven lines, human-driven, and it delegates to `tdd`.
  This is the half we are actually building.
- **HCF's "paste the COMPLETE content verbatim" subagent briefing.** Replaced by pointers:
  a subagent is handed paths and reads what it needs. Pasting inflates every brief and
  every orchestrator turn with content the subagent could have read itself.
- **The ralph-wiggum plugin's single-session persistence.** Its Stop hook keeps one session
  alive and accumulating — every LLM has a smart zone early in its context and a dumb zone
  after it, and the plugin guarantees the dumb zone on a long run. The original bash-loop
  idea (fresh context per iteration, state in files) is what the thin orchestrator gives
  within a session and what re-invoking `/drupal-run` gives across sessions. Automatic
  re-invocation is revisited only if a run ever actually dies mid-night.
- **mattpocock's tracker publishing — as the ledger.** The site repos here have no GitHub
  remote (Pantheon codeserver only), a plan spans the site and packages no single tracker
  owns, the ledger is machine-written ~5–11 times per ticket and re-read every loop by an
  unattended run, and the extension is a read-only filesystem tree. So the ledger stays
  local markdown. What *is* taken (wps/coss trial, 2026-08-28): one GitHub issue per unit
  of work on the **package** repository, rendered whole from the local files by `issues.sh`
  and closed only when git proves the commits on the package's branch — the cross-site
  memory a site-local backlog cannot be. Backlogs in the package tree were rejected for the
  same reason `CONTEXT.md` was accepted there: documentation travels, one site's work state
  does not.
- **An inline, no-subagent mode for small plans.** Measured on wps (2026-08-28, three
  3-ticket runs): the orchestration itself is 4–5 minutes of a ~60-minute run, and each
  implementer subagent alone ends at 127K–195K tokens of context. A run doing the work in
  its own session would compact on the second ticket and grade its own Red evidence;
  "fewer tokens in context" is the argument for fresh subagents, not against them. Run
  time is ~20 minutes a ticket, linear; what read as "hours" was one run finishing in 43
  minutes and waiting 7 hours on the adoption question, so the report now stamps when the
  run finished and the Run log stamps every attempt.
- **devils-advocate's plugin, criteria, hooks and ledger** (asked 2026-08-28). Its code-mode
  critique is what `/drupal-review`'s two axes and `/drupal-run`'s verifier already do,
  Drupal-shaped; its 22 plan criteria are TS/web-flavoured (Zod, barrel exports, env vars)
  and a fixed list invites PASS-with-a-note filler; the commit-nag hook would fire on every
  pipeline commit; its `.devils-advocate/` session log duplicates the plan ledger and the
  package issues; and it is a plugin, which this pipeline never depends on. Taken: the
  independence gate at the one point nothing had it — a plan written with `--auto` or in a
  batch, critiqued by two fresh subagents (Fit, Executability) before `/drupal-run` spends
  an hour on it, recorded as `## Critique` in `plan.md` and asked about at pre-flight.
- **domain-modeling's `CONTEXT-MAP.md`.** Its multi-context layout is right — one glossary
  per bounded context — but the map file is a cache of what the site contract's Repositories
  table already says, and here the contexts *are* the repositories. The first wps trial
  showed why the single-file layout we vendored first does not survive module work: 389
  lines of `neo_build` and `neo_font` internals, sectioned per spec, in the site's file.
- **mattpocock's seam and deep-module vocabulary.** Drupal prescribes its seams — services,
  plugins, hooks, event subscribers — so the advice to invent them does not apply.
- **`improve-codebase-architecture`'s dependencies.** Its scan loop and visual report are
  taken (they became `/drupal-improve`), and its grilling loop is too — but it lives in
  `/drupal-spec`'s candidate entry mode rather than in the scan skill, so the frontier
  interview exists exactly once. The first wps trial showed the report and the grilling
  earn their keep in practice. What stays rejected: the
  Tailwind/Mermaid **CDN** build (the report is self-contained inline-CSS HTML in the temp
  dir, with a committed markdown backlog as the durable record the original never had),
  and its runtime calls into the `codebase-design`/`grilling`/`domain-modeling` skills —
  everything is vendored, like every other skill here. The seam-invention advice stays
  rejected for site work; package internals are ordinary PHP architecture, which is
  exactly where the scan aims.

## User Stories

1. As a developer, I want to run one setup command per site, so that a global skill set
   knows that site's test commands, config layout, and available gates.
2. As a developer, I want to be interviewed about a feature before any code is written, so
   that scope, data model, and integration points are settled while they are still cheap to
   change.
3. As a developer, I want the interview to sharpen the site's vocabulary as it goes, so that
   a later session does not invent a second name for something that already exists.
4. As a developer, I want an architecture decision recorded only when it is genuinely hard
   to reverse, so that the record stays worth reading.
5. As a developer, I want the spec broken into vertical slices, so that each ticket is
   independently demoable rather than a horizontal layer that proves nothing.
6. As a developer, I want each ticket to declare which tickets block it, so that the executor
   can derive a safe order without me sequencing by hand.
7. As a developer, I want each ticket to declare its target repository, so that work spanning
   the site and several packages commits to the right places.
8. As a developer, I want each ticket to declare how it will be verified, so that "done" is
   defined before implementation starts rather than argued about afterwards.
9. As a developer, I want a database snapshot and a branch in every affected repository taken
   before the first ticket runs, so that an overnight run is recoverable.
10. As a developer, I want the run to execute tickets serially by default, so that concurrent
    workers cannot corrupt a shared database or config export.
11. As a developer, I want tickets explicitly marked isolated to run in parallel, so that
    genuinely independent work is not needlessly slow.
12. As a developer, I want every ticket to pass phpcs and phpstan before it is accepted, so
    that no ticket lowers the standard of the codebase.
13. As a developer, I want PHP-logic tickets to have a test written before their code, so that
    the parts of Drupal that can be tested properly are.
14. As a developer, I want a config ticket to declare which config objects it expects to
    change, so that unrelated drift in my database is never silently committed.
15. As a developer, I want a theme ticket verified by a build and a screenshot, so that visual
    work is checked visually rather than assumed.
16. As a developer, I want one retry and then a full halt on failure, so that a broken ticket
    does not poison every ticket after it.
17. As a developer, I want a failure report naming the ticket, the gate, the output, the
    snapshot and the branches, so that I can pick it up in the morning without reconstructing
    what happened.
18. As a developer, I want one commit per ticket per repository, so that rollback is granular
    and the history is reviewable in Tower.
19. As a developer, I want every commit written in Conventional Commits with a gitmoji, so
    that pipeline commits are indistinguishable from mine.
20. As a developer, I want nothing ever pushed, so that publishing stays my decision.
21. As a developer, I want a report listing every commit the run made, so that no commit to a
    shared package is ever a surprise.
22. As a developer, I want a site's existing `neo-*` skills to join a run by declaring a phase
    in their own frontmatter, so that adding a site-specific step never means editing a
    global skill.
23. As a developer, I want to see the resolved phase pipeline before a run, so that I know
    exactly what will fire.
24. As a maintainer, I want incoming requests moved through a triage state machine, so that
    only fully-specified work reaches an agent.
25. As a developer, I want a long run compacted into a handoff document, so that a fresh
    context can resume it.
26. As a developer, I want to review a branch on two axes — standards and faithfulness to the
    spec — so that a passing test suite is not mistaken for correct work.
27. As a maintainer, I want a module's whole improvement backlog planned unattended — one
    pick, then specs and tickets per candidate — so that I review one portfolio table
    instead of interviewing each candidate.

## Implementation Decisions

### Vocabulary

A **plan** is a container directory. It holds one **spec** and N **tickets**. HCF's "task"
and Drupal.org's "issue" are retired so that no word means two things.

### Structure

- Skills live in `~/.claude/skills/` and are **fully standalone** — the grilling and
  domain-modeling logic is vendored, not borrowed from an installed plugin.
- Per-site variation lives in one committed `.claude/drupal.md`, written by setup.
- Plans live at `docs/plans/<plan>/` in the site repo, left uncommitted for the user's review
  (the run treats them as workspace). Work state — plans and backlogs — stays in the site;
  documentation — a package's `CONTEXT.md` and `docs/adr/` — travels with the package. A
  package's cross-site record of work is its GitHub issues, rendered from the local files by
  `issues.sh`.
- A run operates in one working tree containing N git repositories: the site repo plus every
  `jacerider/*` package it touches. Commits fan out per repository.
- Glossaries and ADRs follow repositories: a package's `CONTEXT.md` and `docs/adr/` live at
  the package root and travel with it to every site; the site's hold only the site's own
  domain. The contract's Repositories table is the context map. Entries are definitions
  clustered by concept — never a section per spec, never history or rationale — so the file
  grows with the domain, not with the number of plans.

### The nine skills

| Skill | Responsibility | Build order |
|---|---|---|
| `/drupal-setup` | Once per site. Detect and record the site contract; print the resolved pipeline. | 1 |
| `/drupal-spec` | Interview to a spec; maintain the owning repository's glossary; offer ADRs sparingly. | 1 |
| `/drupal-tickets` | Spec to tiered tickets with blocking edges and target repos; validate the DAG. | 1 |
| `/drupal-run` | Unattended execution: pre-flight, frontier walk, verify, commit, report. | 1 |
| `/drupal-review` | Dual-axis review — standards and spec faithfulness. | 2 |
| `/drupal-improve` | Scan a module for improvement candidates; keep a backlog; feed `/drupal-spec`. | 2 |
| `/drupal-backlog` | Plan a whole backlog unattended: a serial subagent per candidate runs spec then tickets with `--auto`; one portfolio table out. Never runs. | 2 |
| `/drupal-triage` | Intake state machine for incoming requests. | 3 |
| `/drupal-handoff` | Compact a long run for a fresh context. | 4 |

`/drupal-improve` is the one skill that **generates** intake rather than carrying it: it
scans a module — typically a `jacerider/*` package, from within a site that installs it —
and its chosen candidates enter the pipeline through `/drupal-spec` like any other request.
`/drupal-backlog` is pure composition of this pipeline's own skills — no prior art — and
stops at plans: N runs back-to-back would mean N adoption verdicts and entangled branches.

### Extension phases

Five, not HCF's eight — serial execution makes `pre-batch` and `post-batch` permanently dead,
and an API with unreachable hooks misleads a future reader.

`pre-run` · `pre-ticket` · `verify` · `pre-commit` · `post-run`

Enrollment is by convention: any agent or step file declaring `phase:` in its own frontmatter
is discovered by a script. No central registry, and the core skills hold no list of site
skills.

### Verification tiers

Cumulative; `lint` is the floor under all of them.

- **lint** — phpcs (Drupal, DrupalPractice) and phpstan/drupal-check on changed files. No
  ticket skips it.
- **unit** — adds a PHPUnit Unit or Kernel test written before the code, at a real seam. The
  only tier where red-green-refactor applies.
- **config** — adds a scoped `drush cex`. The ticket declares expected config objects; any
  diff outside that list fails the ticket and halts the run. Never writes `config-dev/` or
  touches the dev split. Then a browser check of the acceptance criteria.
- **visual** — adds a Neo build plus a Chrome DevTools screenshot checked against the
  acceptance criteria.

### Execution and safety

- Serial by default. Parallel only for tickets the planner tags isolated: writes no config,
  runs no database-touching drush command, shares no file with a sibling.
- Pre-flight takes a named DDEV snapshot and creates the same feature branch in every target
  repository. Both are written into the plan file so rollback is scriptable.
- On failure: one retry with the failure output in context, then halt the entire run.
- **Thin orchestrator.** The run session never implements, never runs a gate, never holds
  tool output: each ticket is implemented by a fresh subagent and verified by a second
  fresh subagent that did not write the code, each returning one structured line. Briefs
  are pointers (paths and the fingerprint), never pasted content. The orchestrator's
  context holds the ledger and those lines, so the last ticket of the night is judged by a
  session as clear as the first.
- **Mechanical verification is a script.** `verify.sh` runs the lint gate and the unit
  gate's stash → red → restore → green → suite sequence deterministically, logs every
  tool's output, and prints a summary; the verifier subagent judges what a script cannot.
  Measured on wps before it existed: 44–69 verifier turns per ticket for about a minute of
  shell, and each verifier improvising the sequence slightly differently.
- One commit per ticket per repository, Conventional Commits with gitmoji, each repository's
  own pre-commit hook firing normally. Nothing is ever pushed.
- **A package never names a site.** Nothing committed to a `jacerider/*` package — code,
  comments, tests, fixtures, ADRs, `CONTEXT.md`, commit messages — names the site the work
  happened on: not its DDEV project, its directory, a host path, or "this site". The reader
  is on another site. `site-refs.sh` checks every package commit's added lines
  mechanically (user request, 2026-08-29, after an audit found the pipeline's own `Plan: …
  on wps` ADR lines, a `wps.ddev.site` test fixture and a list of site names in an ADR).

## Testing Decisions

This project builds skills, not Drupal code, so the Drupal tiers do not apply to its own
tickets. Each ticket declares a plain **Verification** instead.

- **Authoring correctness** is verified in this repository: the skill loads, its frontmatter
  parses, and its instructions are unambiguous when read cold.
- **Behavioural correctness** is verified only on a real site. A ticket that changes runtime
  behaviour is not done until it has been exercised in a DDEV site with a real database.
- **The format is verified by this plan itself.** This spec and its tickets are written in the
  exact structure `/drupal-tickets` will later generate. If the format is awkward to work
  from here, it is wrong, and it gets fixed before the skill that emits it is written.
- **The end-to-end trial is a ticket, not an afterthought** (ticket 10). The core four are not
  considered complete until one real feature has gone spec → tickets → run on a live site.

## Out of Scope

- Any change to the `jacerider/*` packages themselves, or to `pkg` tooling.
- Pushing, releasing, or tagging. The pipeline commits; publishing stays manual.
- Multi-site or batch operation across sites. One run, one site.
- Replacing the existing `neo-*` skills. They join a run by declaring a phase; they are not
  rewritten.
- Distribution to teammates. Global `~/.claude/skills` was chosen knowingly; revisit if
  anyone else adopts this.
- CI integration.

## Further Notes

**Why standalone rather than reusing `mattpocock-skills`.** Reuse would have given free
updates on the generic pieces, but it makes the pipeline's reliability depend on a plugin
that can be uninstalled or changed underneath it. For tooling that runs unattended overnight
against many production sites, no external dependency is the right trade.

**The `git add -A` hazard, recorded because it will be tempting to simplify back into it.**
HCF ends a run with `git add -A` at the project root. In these sites `web/modules/contrib/`
is gitignored, so that command commits none of the package work while still reporting
success. Any future simplification of the commit stage must preserve per-repository staging.

**Global storage has one known cost.** No version pinning and nothing to share. It is the
single most expensive decision to reverse once every installing site depends on the behaviour.
