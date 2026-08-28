# 06 — Verification tier gates

**Blocked by:** 01 (site contract format), 02 (phase discovery script)
**Target:** aro (this repo)
**Verification:** Each gate run by hand against a deliberately-failing change on a live site, and observed to fail for the right reason.
**Prior art:** `reference/hcf/agents/tdd-worker.md` — the red-green-refactor rules, the over-implementation guards, and the "if the test passes immediately you wrote too much" check. Port that discipline into the `unit` tier **only**; the whole point of this ticket is that it does not apply to the other three. `reference/hcf/agents/standards-enforcer.md` for the shape of a gate agent. `reference/mattpocock-skills/skills/engineering/tdd/SKILL.md` for a second reading on the same loop.

The `config` and `visual` tiers have **no prior art in either repo** — neither has any concept of verifying work that isn't a test. They are the genuinely new part.

## What to build

The four gates themselves, each enrolled at the `verify` phase so a site can add its own by
dropping in a file. This is the piece that replaces TDD as the definition of done.

**lint** — phpcs against Drupal and DrupalPractice plus phpstan/drupal-check, on changed
files only. Every ticket, no exceptions.

**unit** — a PHPUnit Unit or Kernel test written before the code, at a real seam. Enforce the
ordering: the test must be observed failing before implementation exists.

**config** — the dangerous one. Run `drush cex`, diff the result against the config objects
the ticket declared, and fail if anything outside that list moved. Never write `config-dev/`
and never touch the dev split. Then verify the acceptance criteria in a browser.

**visual** — Neo build, then a Chrome DevTools screenshot checked against the acceptance
criteria.

Tiers are cumulative: `unit`, `config` and `visual` all run `lint` first.

## Acceptance criteria

- [x] Each gate is a separate file declaring `phase: verify`.
- [x] `lint` scopes to changed files, not the whole codebase.
- [x] `unit` fails a ticket where the test was written after the implementation.
- [x] `config` fails when the export diff touches an undeclared object, and prints that diff.
- [x] `config` refuses to write `config-dev/` or any excluded split, even if asked.
- [x] `visual` captures a screenshot and states what it checked against.
- [x] A gate whose tool is absent on this site is skipped with a stated reason, not failed.
- [x] Every gate reports pass/fail machine-readably so the executor can branch on it.

## Implementation notes

- Live deliberate-failure verification is ticket 10's trial.
- One criterion diverged during review: "a gate whose tool is absent is skipped with a stated
  reason, not failed" now holds for **site-added verify steps and partial absences** (phpstan
  within `lint`), not for the four tier gates. Tier availability is settled at pre-flight
  against TIERS.md's mapping, so a tier gate finding its tool absent mid-run means pre-flight
  was bypassed — that fails. Skipping there would land unverified work under a passing report.
- **Trial finding (wps, 2026-08-28):** verifiers spent 44–69 turns and 3.4–5 minutes per
  ticket on lint plus the unit red/green/suite sequence — about a minute of shell — and each
  improvised it differently (per-hunk reverts, extra regression runs). Added `verify.sh`, the
  deterministic implementation of `lint` and of `unit` §2, with its own suite
  (`tests/test-verify.sh`). Two site facts it encodes that the gate docs had wrong or
  missing: bare phpcs silently skips a named `.module` file without `--extensions`, and
  phpstan analyses files outside `paths:` but refuses those under `excludePaths:`.
