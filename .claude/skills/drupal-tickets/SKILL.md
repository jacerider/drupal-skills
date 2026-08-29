---
name: drupal-tickets
description: "Break a spec into tiered tickets with blocking edges and target repositories, validate the DAG, and write docs/plans/<plan>/. Use when a spec at docs/plans/<plan>/spec.md is ready to become executable tickets."
argument-hint: "[plan-name] [--auto]"
disable-model-invocation: true
---

# /drupal-tickets

Turn a spec into tickets `/drupal-run` can execute unattended. Each ticket is a vertical
slice declaring the three things the executor needs and cannot infer: what **blocks** it,
which **repository** it targets, and its verification **tier**.

Vendored from mattpocock's to-tickets (slicing, blocking edges, expand–contract) and HCF's
plan-create phases 4–5 (sizing, dependency rules, cycle validation, the graph shown before
approval). The tier and target-repo fields are ours; neither source has them.

Read first: the spec at `docs/plans/<plan>/spec.md`, and `$SITE/.claude/drupal.md` — the
contract's **Repositories** table is the closed set of legal targets and its **Default
tiers** table is where tier proposals come from.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## In a batch

When a `/drupal-backlog` subagent is following this skill, `--auto` is implied and there is
no user to ask. A judgement nobody can make here — a target the contract cannot honor, a
tier the site cannot run, a slice that will not decompose — is not worked around: stop and
end with the exact line `NEEDS_DECISION {plan}: {question}`; a mechanical failure ends
with `FAILED {plan}: {reason}`. The batch records either and continues. Validation is
never skipped.

## Auto mode: `--auto`

`--auto` means Step 4 does not stop: the table and graph are still shown, then taken as
approved. Everything else is unchanged — the four validations, `plan.md` before the
tickets, `ready` last. Because nobody approved that table, **the plan is critiqued once it
is written**: after 5c, follow `.claude/skills/drupal-review/SKILL.md` in plan mode for this
plan — two fresh subagents, findings recorded as `## Critique` in `plan.md`, nothing asked.
Say how many blocking findings it left; `/drupal-run` pre-flight asks about them.

Inside a batch a subagent cannot spawn, so it skips the critique and the batch orchestrator
runs it — that is what `critique=deferred` in the batch's `PLANNED` line means, and it is
also the right division: the context that wrote the plan never grades it.

## No plan named

Selection is deterministic, never improvised. Scan `docs/plans/*/`: a spec is **ticketable**
when its `spec.md` exists and its `tickets/` does not exist or is empty.

- **Exactly one ticketable spec** → name it in one line and proceed. (Safe to move on: the
  Step 4 approval gate still stands between this choice and any file being written.)
- **Several** → list them — plan, spec title, created date — and ask which.
- **None** → say which case it is: every spec already has tickets (name the plans whose
  status is `ready`, which are `/drupal-run`'s business), or no specs exist yet
  (`/drupal-spec` comes first). Never re-ticket a plan that already has tickets unless the
  user names it explicitly — that is a rewrite of an approved breakdown, not a default.

## Step 1: Draft vertical slices

Each ticket cuts a **narrow but complete path through every layer** — demoable on its own,
sized to one fresh context window. Not a horizontal layer that proves nothing until the next
one lands. For Drupal that means a slice is "the field exists, the form saves it, the view
shows it", never "all the fields" then "all the displays".

- Prefactoring first: if the spec needs an existing structure reshaped before the feature
  lands cleanly, that is ticket one, and everything else blocks on it.
- 3–7 acceptance criteria per ticket. More: split it. Fewer: merge it into its neighbour,
  unless it is genuinely one atomic thing.
- **Sizing is context, not effort.** A mechanically large but repetitive change is one
  ticket; a small change requiring the whole spec in mind sits alone.

**Wide refactors are the exception to vertical slicing.** One mechanical change whose blast
radius fans across the codebase cannot land green as a slice. Sequence it
**expand → migrate → contract**: add the new form beside the old (nothing breaks), migrate
call sites in batches sized by blast radius — each batch its own ticket blocked by the
expand — then delete the old form in a ticket blocked by every batch. The site stays working
between every pair of tickets.

## Step 2: Declare the three fields — and the fourth

Per ticket:

**Blocked by** — the tickets that must complete first. Declare every real edge and no
speculative ones; an unnecessary edge serialises work for nothing, a missing one lets a
ticket run against state that does not exist yet.

**Target** — the repositories it commits to, each a row from the contract's Repositories
table with `May commit: yes`. A ticket naming an ineligible or unlisted repository is
invalid **now**, at planning time — pre-flight would only reject it later and waste the run.

One distinction before rejecting: an unlisted target that **exists on disk as a checkout**
(`web/modules/contrib/{name}/.git` is there) usually means the contract is stale — the
package arrived after setup last ran. The remedy is `pkg setup --apply` if it is detached,
then `/drupal-setup` (drift mode) to add the row, then validate again — not routing real
work away because a cache lagged. Only work in a package the site genuinely has no source
checkout of goes back to the spec, never into a site-repo workaround.

**Tier** — proposed from the contract's Default tiers table, from what the ticket touches:

- PHP behind a real seam (service, plugin, event subscriber, form class) → `unit`, and its
  acceptance criteria are written **as test names** — `it denies access without the
  permission` — because those become the tests.
- Work that lands in exported config → `config`, and the ticket **must** carry an
  `## Expected config objects` section enumerating every object it expects to change, by
  full name (`views.view.events`, `node.type.program`, `core.entity_view_display.node.program.default`).
  The list is not optional and "various view config" is not a list — the scope gate diffs the
  export against exactly these names, and an unenumerable list means the ticket is too big or
  the spec's Testing Decisions section was incomplete. Both a build and config? Name
  `neo_build.info.yml` too, so the scope check never has to reason about the exception.
- Theme, Twig, Neo component, SCSS work → `visual`.
- Everything else → `lint`.

A ticket may take a higher tier than its default, never a tier the contract marks
unavailable.

**Isolated** — the fourth field, and the only optional one. Tag a ticket `isolated: yes`
only when **all three** hold: writes no config, runs no database-touching drush command,
shares no file with any ticket it could run beside. Isolated tickets may run in parallel;
everything else runs serially, because the tickets share one database and one config export.
When in doubt, do not tag — the cost of a wrong omission is a slower run, the cost of a
wrong tag is a corrupted one.

## Step 3: Validate the graph

Before showing anything:

1. **Acyclic.** Check mechanically, not by eyeball:

   ```bash
   python3 -c "
   import sys
   edges = {NN: [blockers], ...}   # from the draft
   seen, done = set(), set()
   def walk(n, path):
       if n in done: return
       if n in path: sys.exit('CYCLE: ' + ' -> '.join(map(str, path[path.index(n):] + [n])))
       for b in edges.get(n, []): walk(b, path + [n])
       done.add(n)
   for n in edges: walk(n, [])
   print('acyclic')
   "
   ```

   On a cycle, report the path that forms it and fix the draft — usually by splitting the
   ticket that faces both ways.
2. **Reachable.** Every ticket's blockers exist. A blocker naming a merged-away ticket is a
   dangling edge.
3. **A non-empty frontier.** At least one ticket has no blockers, or nothing can ever start.
4. **Complete context.** Each ticket is executable by a fresh context holding only the
   ticket, the spec, and the contract. If executing one would need the interview transcript,
   the ticket is missing its context — write it in.

## Step 4: Present for approval

Nothing is written yet. Show:

- The ticket table: number, title, blocked-by, target, tier, isolated.
- The dependency graph, ASCII, and the frontier at start:

  ```
  01 ─┬─► 03 ─► 04
  02 ─┘
  Frontier at start: 01, 02
  ```

- Per `config` ticket, its expected-objects list — this is the part the user can sanity-check
  in ten seconds and the run cannot recover from if wrong.

Ask directly: is the granularity right, are the edges real, should anything merge or split,
are the tiers what you'd have chosen? Iterate until approved.

## Step 5: Write the plan

Only after approval. `docs/plans/<plan>/`, **in this order** — the order is the point, and the
reason is below:

### 5a. `plan.md` first, status `drafting`

Everything it needs is already settled: step 4's table and graph are what the user approved.
Write the whole container now — spec link, objective, an empty **Run record** (`Snapshot: —`,
`Branches: —`, `Rollback: —` — pre-flight fills it), the ticket table with every Status
`pending`, the dependency graph, the frontier at start — with one difference:

```markdown
**Status:** drafting
```

`drafting` means *the ticket files are being written right now*. It is not a runnable state:
`/drupal-run` takes `ready` or `in_progress` and must not pick up a plan whose tickets are
half-written.

**Why this file comes first.** Until it exists, a plan directory holding only `spec.md` is
indistinguishable from one nobody has touched in a week — there is no way to tell "tickets are
being built" from "tickets were never started", and an interrupted ticketing leaves nothing
behind saying so. Writing the container first makes the work visible while it happens: the
plan, its objective and its full ticket list are on disk immediately, and the ticket files
land into a table that already expects them.

### 5b. The ticket files

- **`tickets/NN-slug.md`**, numbered from `01` in dependency order (blockers before blocked):

  ```markdown
  # {NN} — {Title}

  **Blocked by:** {NN (title), … | None — can start immediately.}
  **Target:** {repository, …}
  **Tier:** {lint | unit | config | visual}
  **Isolated:** yes            ← only when tagged; omit the line otherwise
  **Status:** pending

  ## What to build
  {the end-to-end behaviour this slice makes work, in glossary vocabulary}

  ## Expected config objects   ← config tier only, mandatory there
  - {full.object.name}

  ## Acceptance criteria
  - [ ] {criterion — a test name, for unit tickets}
  ```

  No file paths or code snippets — they stale fast. Exception: a snippet that *encodes a
  decision* (a schema, a settings shape) earns its place, trimmed to the decision.

### 5c. Flip the plan to `ready`

Every ticket file written and numbered → change `plan.md`'s `**Status:**` from `drafting` to
`ready`. That single edit is what hands the plan to `/drupal-run`, and it happens last, so a
plan is never runnable before its tickets exist.

Then tell the package: `.claude/skills/drupal-improve/issues.sh publish-plan --site "{site
root}" --plan {plan}`. It moves the plan's GitHub issue to `status:planned` with the ticket
table in its body — or creates the issue now, for a spec-first plan whose target repositories
were unknown until this step — and records `**Issue:**` in `plan.md`. `LOCAL` on stdout means
no target is on GitHub or `gh` is not logged in: one line, and nothing waits on it.

Interactively that is the end: the user approved the table in Step 4, and
`/drupal-review {plan}` is there if they want a second reader before running. Under
`--auto`, the critique above runs now.

Interrupted before this? The plan stays `drafting`, which is the honest record: the table says
what was approved, and the gap between it and `tickets/` says exactly how far the writing got.
Re-run `/drupal-tickets` on the same plan to finish it — do not re-interview.

The ticket files are the run's ledger: `/drupal-run` marks criteria and flips `Status:` in
place, so an interrupted run resumes from the files alone.

## Done when

- Every ticket declares blocked-by, target and tier; every `config` ticket enumerates its
  objects; isolated tags are justified three ways.
- The graph passed all four validations, and the cycle check ran mechanically.
- The user approved the exact table and graph that got written — or `--auto` took them, and
  the plan carries a `## Critique` section (or `critique=deferred` went back to the batch).
- `plan.md` and `tickets/` exist, numbered in dependency order, every ticket status `pending`.
- `plan.md` was written **before** the ticket files and its own status ends at `ready` — a
  plan left `drafting` means the writing did not finish.
The plan directory is deliberately **left uncommitted** for the user's review; committing
it is their step, in their own conventions. `/drupal-run` treats `docs/plans/` as pipeline
workspace, so an uncommitted plan blocks nothing — pre-flight reads it from the tree.
