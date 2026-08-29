# 08 — /drupal-run frontier walk

**Blocked by:** 05 (/drupal-tickets), 06 (verification tier gates), 07 (run pre-flight)
**Target:** aro (this repo)
**Verification:** Execute a real multi-ticket plan on a live site, including one ticket deliberately made to fail, and confirm the halt behaves as specified.
**Prior art:** `reference/hcf/skills/plan-orchestrate/SKILL.md` Steps 3–8 — ready-task computation, termination conditions, deadlock detection, retry accounting, and the "Handling Edge Cases" section on resumption and partial completion. Port the loop; it is the most developed part of either repo.

**Two deliberate divergences,** both recorded in the spec: HCF spawns one worker per independent task in a batch — we run serially unless a ticket is tagged isolated. And HCF retries three times then marks a task blocked and continues — we retry once and halt, because its model is only safe when independent parallel tracks exist.

## What to build

The executor loop. Find every ticket whose blockers are all complete, run it, verify it at its
declared tier, mark it, repeat.

Serial by default — one ticket at a time — because a shared database and a shared config
export mean concurrent workers corrupt each other. A ticket runs in parallel only if the
planner tagged it isolated: writes no config, runs no database-touching drush command, shares
no file with a sibling.

On a failed gate: one retry, with the failure output in context so the retry is informed
rather than hopeful. If it fails again, **halt the entire run**. Serial execution means every
subsequent ticket would build on damaged state, and unlike HCF there is no independent
parallel track still making progress. Halting early with a good report beats finishing with a
poisoned database.

Progress lives in the ticket files themselves — checked acceptance criteria are the ledger —
so an interrupted run resumes rather than restarts.

## Acceptance criteria

- [x] Computes the ready frontier from blocking edges and executes serially.
- [x] Runs isolated-tagged tickets in parallel, and nothing else.
- [x] Runs `pre-ticket` before each ticket and `verify` gates after.
- [x] Retries a failed ticket exactly once, with the failure output supplied.
- [x] Halts the whole run on second failure — does not continue to unblocked tickets.
- [x] Marks acceptance criteria in the ticket file as they pass.
- [x] Resumes correctly from a partially-complete plan without redoing finished tickets.
- [x] Detects a dependency deadlock and reports which tickets can never become ready.

## Implementation notes

- The deliberate-failure halt test runs live in ticket 10. Resumption trusts the ticket-file
  ledger (`Status:` + checked criteria), and the Run record marks pre-flight as already done.
- **Design finding (after the wps trial):** Part 2 had the orchestrator implement every
  ticket and run every gate in one accumulating context — the ralph-plugin failure mode
  rebuilt by hand, ported from HCF. Restructured as a thin orchestrator: a fresh
  implementer subagent and a fresh, independent verifier subagent per ticket, briefed by
  pointers, each returning one structured line; tool output goes to
  `docs/plans/{plan}/.verify/` logs. Sources: the smart-zone/dumb-zone argument against
  single-session persistence, and mattpocock's `implement-spec` (thin orchestrator,
  pointer-only communication; its worktree concurrency does not transfer to one database).
- **Trial finding (wps, neo-image-style-id-codec, 2026-08-28):** on a DDEV site with
  `mutagen_enabled: true`, `verify.sh`'s stash → red → pop → green runs each executed the
  file state one beat behind the host — a self-contradictory summary the independent
  verifier caught and re-ran by hand with `ddev mutagen sync` and md5 checks. It cuts both
  ways: `neo-image-style-scan` ticket 03, still on the pre-fix copy, had the *red* run read
  the pre-stash file and report a pass (`UNIT red: FAIL`) — the direction that halts a run
  on correct work if nobody adjudicates. The script now syncs before lint, after the stash
  and after the restore, says so in its summary, and both briefs carry the fact. The same run's only retry was a lint-only failure — three phpcs
  warnings on pre-existing lines of a changed file — so the implementer brief now has it
  run the contract's phpcs and phpstan on its changed files before returning.
