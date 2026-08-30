# 16 — /drupal-backlog

**Blocked by:** 04 (/drupal-spec), 05 (/drupal-tickets), 15 (/drupal-improve)
**Target:** aro (this repo)
**Verification:** Run against one real backlog with at least two open candidates on a site; one up-front pick, no further questions, N ready plans, one portfolio table, nothing run.
**Prior art:** None — a composition of this pipeline's own `/drupal-spec --auto` and `/drupal-tickets --auto`. The subagent-follows-SKILL.md mechanism is the one `/drupal-run`'s gates already rely on.

## What to build

The ninth skill: plan a module's improvement backlog unattended. Pick candidates once,
walk away, and come back to N ready plans and a single table to review. A serial subagent
per candidate follows `/drupal-spec` in candidate mode with `--auto`, then
`/drupal-tickets --auto`; a candidate that hits an unrankable question is skipped and left
`open` with the question recorded; the batch ends with a portfolio pass — overlaps,
suggested run order, aggregated assumed decisions — appended to the backlog file.

It plans; it never runs.

## Acceptance criteria

- [x] Asks at most twice: the module (when unnamed) and one multi-select of candidates, Strong + Worth exploring recommended.
- [x] One subagent per chosen candidate, serially, each following the spec and tickets SKILL.md files with `--auto` and returning one structured result line.
- [x] `NEEDS_DECISION` skips the candidate, leaves it `open` with the question recorded, and continues; `FAILED` is recorded the same way; two consecutive failures stop the batch.
- [x] Verifies every chosen backlog entry ended `planned` with a real plan directory or `open` with a recorded reason.
- [x] Ends with a portfolio table — plans, tickets, tiers, targets, assumed decisions — plus cross-plan overlaps from the ticket files and a suggested run order, appended to the backlog under `## Batches`.
- [x] Never runs, snapshots, branches, or commits; names the first `/drupal-run` command.
- [x] Fully standalone: no reference to any installed plugin.

## Implementation notes

- Live verification on a real backlog is deferred to the site trial, as for tickets 03–15.
- `/drupal-spec` and `/drupal-tickets` gained "In a batch" sections: with no user on the
  other end of a subagent, a would-be question is returned as `NEEDS_DECISION`, not asked.
- **Critique per plan (2026-08-28):** the batch's plans reached `ready` with no reader —
  the six neo_image plans on wps came out this way. After each `PLANNED`, the orchestrator
  now runs `/drupal-review`'s plan mode on the plan (the writing subagent cannot spawn and
  must not grade its own work — `critique=deferred` in its final line); the portfolio table
  gains a Critique column and a **Blocking findings** line, and the hand-off says to read
  those first.
- **Trial finding (2026-08-30):** a batch left four plans `ready` with twelve blocking
  findings between them, and every `/drupal-run` start asked the same pre-flight question
  until the specs were repaired by hand — recording findings is not resolving them. The
  batch now gives blocking findings one repair round: a fresh subagent settles them in the
  spec and re-tickets, fresh readers re-critique, once — then whatever still blocks is
  genuinely pre-flight's question.
