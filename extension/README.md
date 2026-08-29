# Drupal Agent Pipeline — VSCode sidebar

A read-only sidebar over the files the `/drupal-*` skills write: plans, tickets, and the
improvement backlog, in one tree, updating live while a run walks the DAG.

It exists because two of the most useful facts about a plan are **not written down anywhere**.
`/drupal-run` recomputes them on every loop of its frontier walk and then discards them:

- **the frontier** — a `pending` ticket whose every blocker is `complete`, i.e. what starts next
- **blocked vs. merely pending** — the difference between "waiting on 06" and "ready to go"

Both are derived here, from the same rule the run uses.

## What it shows

```
PLANS
  ⟳ neo-build-exit-codes         2/6 · next: 04, 05
      ✓ 01  Baseline: commit the site's current build outputs      lint
      ✓ 02  Fatal steps end the prod build non-zero                lint
      ⟳ 03  The dev path: a signal exit is not a failure           lint · 0/3
      ▶ 04  The compiled-versions stamp only on success            ready · lint
      ▶ 05  The browser-test guard refuses an unreadable status    ready · lint
      · 06  Docs: README, both skill copies, release note          blocked by 03, 04, 05
      ⚠ 1 inconsistency
  ◇ neo-build-hidden-state       spec only — no tickets
BACKLOG
  neo_build                      2 open · 8 total
      #7  Scope is a plugin type that nothing consults    open · Worth exploring
```

Ticket rows expand to their acceptance criteria, which the run checks off in place — so a
`unit` ticket's progress is visible without opening anything.

A plan or candidate that carries an `**Issue:** owner/name#N` line — the GitHub issue on the
package repo, the pipeline's cross-site record of a unit of work — shows `#N` on the end of its
row, and **Open GitHub Issue** opens it in a browser. A candidate whose status reads
`planned → docs/plans/… on wps` from a site that is not `wps`, or `planned → … elsewhere`
(an entry pulled in from the package's issue, which never names a site), shows as
`planned on wps` / `planned elsewhere` rather than as a plan gone missing (see *Shipped is
derived, not recorded*, below).

## Actions

Right-click a row. Every action opens a **new Claude Code session with the prompt already in
the input box** — it is never sent. `/drupal-run` takes a DDEV snapshot, branches every target
repository and commits, so a misclick must not be able to start one.

| Row | Action | Prompt |
|---|---|---|
| plan, `ready` / `in_progress` / halted | Run this plan | `/drupal-run <plan>` |
| plan with a spec and no tickets | Break into tickets | `/drupal-tickets <plan>` |
| ticket, `failed` | Diagnose failure | a read-only diagnosis prompt naming the ticket file |
| candidate, any status | Spec this candidate | `/drupal-spec <module> <n>` |
| candidate, `planned → …` | Go to plan | reveals that plan in the tree |
| candidate or plan with an `Issue:` | Open GitHub Issue | opens the issue in a browser — no session |
| backlog module | Rescan module | `/drupal-improve <module>` |

Every numbered backlog candidate can be taken into a spec, whatever its status — the ordinal
in the label is the one `/drupal-spec <module> <n>` resolves. `open` ones launch straight from
the hover button; one that already produced a plan asks first, since re-speccing it interviews
from scratch and writes a second plan for the same candidate, and offers to reveal the
existing plan instead.

There is deliberately **no "run a single ticket"**. `/drupal-run` owns the frontier walk, the
gates and the commit fan-out; a per-ticket launch would route around all three.

## What it will not do

**It never writes.** The run owns the ledger — `Status:` lines and checked criteria are how an
interrupted run resumes rather than restarts, and a second writer would mean it resumes from a
lie. Nothing here modifies a plan, ticket, backlog or `.phase-fingerprint` file.

It also never consults git. `docs/plans/` and `docs/improvements/` are deliberately left
uncommitted in site repos, so untracked is the normal case.

**It never talks to GitHub.** *Open GitHub Issue* hands the issue URL to the browser and
nothing more: it never posts a comment, changes a label, closes an issue, or reads one back.
The issue number and the site token are read from the local files, which remain the only
source of truth here.

## Reading a schemaless format

Nothing the pipeline writes has frontmatter. Metadata is a run of `**Key:** value` lines under
a heading, and the format has drifted in four ways the parser has to absorb:

| Hazard | Where it shows up |
|---|---|
| Plans say `in_progress`, tickets say `in-progress` | every generated plan |
| `Tier` column here, `Verification` column in this repo's own plan | `docs/plans/drupal-pipeline/plan.md` |
| Tickets in this repo declare **no** `**Status:**` at all | their status is only in the plan table |
| Backlog `Status:` carries a free-text tail, wrapped over lines | `planned → docs/plans/… (spec 2026-08-22; …)` |
| Backlog candidates have no ID — `#3` is the third `###` heading | inserting one renumbers references |

So: table cells are read **by header name**, never by index; status tokens normalize for
comparison but keep their raw string for display; an unrecognized status renders as itself
rather than being coerced; and metadata is only ever read from the contiguous block under a
heading, because prose further down uses the same bold styling for emphasis.

## The table trails the files, by design

`/drupal-run` writes a ticket file at every transition, but rewrites `plan.md`'s row only when
a ticket **succeeds** (SKILL.md steps 3, 5 and 6):

| Step | Ticket file | `plan.md` table |
|---|---|---|
| 3 — the ticket starts | `in-progress` | untouched |
| 5 — the ticket fails | `failed` | untouched |
| 6 — the ticket succeeds | `complete` | row updated |

So the table is a **completion log, not a live mirror**. Every ticket in flight reads
`in-progress` in its file and `pending` in the table, and a failed ticket never reaches the
table at all. That is not a disagreement, and the sidebar says nothing about it — it just
shows the file's status, which is the true one.

The table running **ahead** of a ticket file is the only direction worth reporting: since the
table advances only on success, it can never legitimately claim progress the file does not
have. That means a hand-edit or a half-finished write, and it shows as an inconsistency.

## Finished work gets out of the way

A mature site is mostly history. On `wps` that is 14 completed plans and 18 candidates already
turned into plans, against one running plan and one open candidate — so the two rows that
matter sit under thirty-three that do not.

Completed plans, and candidates that shipped or were settled, collapse into a single `Done (N)`
node at the bottom of their section:

```
PLANS
  ⟳ neo-font-dead-injections     1/2
  ▸ Done (14)
BACKLOG
  neo_font                       0 open · 8 total
      → #6  Two injected services…    planned → neo-font-dead-injections
      ▸ Done (7)
  neo_build                      all 11 done
```

Nothing is deleted or moved — expand `Done` and every finished plan is still there, still
opening its files, still offering **Go to plan**. `drupalPipeline.finishedWork` takes `group`
(default), `show` for a flat list, or `hide` to drop it entirely.

### Shipped is derived, not recorded

`/drupal-improve` keeps three statuses forever — `open`, `planned → docs/plans/{plan}/`,
`rejected — {reason}` — and **`planned` is terminal**. A candidate whose plan shipped months
ago reads exactly like one whose plan starts tomorrow.

The missing fact is already on disk, in the plan the status names, so it is read from there
rather than copied into the backlog where two records would drift:

| Candidate | Derived from | Shown as |
|---|---|---|
| `open` | — | open, with its strength grade |
| `planned → X`, X is complete | that plan's `Status: complete` | **shipped**, under Done |
| `planned → X`, X is running | that plan's state | in flight, listed live |
| `planned → X on S`, X is absent, S is another site | the status tail's site token | **planned on S**, under Done |
| `planned → X elsewhere`, X is absent | the literal `elsewhere` (an entry pulled in from the package issue) | **planned elsewhere**, under Done |
| `planned → X`, X is absent | — | **orphaned**, listed live with a warning |
| `rejected — …` | — | settled, under Done |

An orphan is deliberately *not* filed under Done: a link to a plan that is not here may mean
the plan was never written, and tidying it away is exactly how it would stay lost.

**Planned on another site** is the one case where an absent plan is the expected state. A
plan lives in one site's uncommitted `docs/plans/`, but the backlog naming it is read from every
site that installs the package — so `/drupal-spec` records *which* site as the DDEV project
name on the status tail (`planned → docs/plans/… on wps`), and the extension reads its own
site's name from `.claude/drupal.md`. When the two differ, the candidate is finished as far as
this workspace is concerned and files under Done as `planned on wps`. An entry that
`/drupal-improve` pulled in from the package's GitHub issue reads `elsewhere` instead of a
site name — the issues never name a site, because the package repositories are public — and
files the same way as `planned elsewhere`. Whether that work
**shipped** is recorded on the package's GitHub issue — the record that outlives any one
site's `docs/` — and the extension does not read it: a workspace without the plan sees
`planned on wps` and the issue number, and the issue is one click away. A workspace with no
site contract cannot tell the two apart and keeps calling the candidate orphaned.

**Won't-do is `rejected — {reason}`.** The vocabulary already means settled and never
re-proposed, which covers a candidate folded into other work. Leaving such a thing `open` puts
it back in front of `/drupal-spec` on every bare invocation.

## Watching a plan get written

`/drupal-tickets` writes `plan.md` **first**, with `**Status:** drafting` and the full ticket
table it just got approved, then the ticket files, then flips the status to `ready`. So a plan
being broken into tickets shows up as it happens:

```
✎ neo-build-scope-constant     writing tickets · 2/4
    ▶ 01  First slice                    ready · lint
    ·  02  Second slice                   blocked by 01 · unit
    …  03  Third slice                    not written yet · unit
    …  04  Fourth slice                   not written yet · unit
```

Rows waiting for their file are dimmed and say so rather than being advertised as ready to
start — there is nothing to work from yet, and the run cannot pick the plan up at all while it
is `drafting`. That state offers `/drupal-tickets` and never `/drupal-run`, so an interrupted
ticketing is resumed rather than half-executed.

Before this, a plan mid-ticketing was indistinguishable from one nobody had touched: both read
`spec only — no tickets`.

## Installing it

```bash
cd extension
npm install
npm run install-local     # compile → package → install into VSCode
```

Then **reload the window** (`Cmd+Shift+P` → *Developer: Reload Window*). A "Drupal Pipeline"
icon appears in the activity bar of any workspace containing `docs/plans/` or
`docs/improvements/`, and nowhere else.

This installs a **snapshot** — editing the source does not change what VSCode runs. Re-run
`npm run install-local` and reload after a change. To remove it:

```bash
code --uninstall-extension jacerider.drupal-agent-pipeline
```

## Working on it

```bash
npm test            # compiles, then runs the parser and activation tests
npm run compile
```

Press **F5** for an extension host that runs the working tree instead of the installed
snapshot — that is the loop to use while changing the code, since it needs no re-install. Two
configurations are set up: this repo, and the wps site. If the extension is also installed,
the development host takes precedence in that window.

The parsers are tested against **real plans copied into `test-fixtures/`**, not hand-written
ones — both table shapes, both status separators, a completed plan, one in flight, and a spec
with no tickets yet. `test-fixtures/synthetic/` covers what no real plan carries yet: a
`failed` ticket, a file that disagrees with the table, a blocker naming a ticket that does not
exist, a status outside the vocabulary, and — with a site contract saying the workspace is
`coss` — a backlog whose candidates carry `**Issue:**` lines and a `planned → … on wps` status.

To check the derived states against a real site without launching an extension host:

```bash
node out/preview.js ~/Sites/augustAsh/wps
```

It prints the same tree as text, using the same model functions.
