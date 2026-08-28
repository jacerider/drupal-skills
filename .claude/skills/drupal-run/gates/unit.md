---
name: unit
description: "A PHPUnit test at a real seam, written before the code and proven to have failed without it."
phase: verify
order: 20
tier: unit
---

# Gate: unit

Runs `lint` first. Adds a PHPUnit Unit or Kernel test that was written **before** the
implementation, at a real seam.

This is the only tier where red-green-refactor applies. Ported from HCF's `tdd-worker`, which is
right about the discipline and wrong only in believing every task has a seam. Roughly 40% of
Drupal work does; the other three tiers exist for the rest.

## Inputs

- The ticket file, for its requirements and its **Red evidence** section.
- `.claude/drupal.md` → **Gates**, for the phpunit row.

## The seam

Drupal prescribes its seams, so there is nothing to invent: a service, a plugin, an event
subscriber, a form class, a queue worker. Test the seam the ticket already targets. If the
ticket's work has no such seam, the ticket is on the wrong tier and it should have been `lint` or
`config` — say so and fail rather than manufacturing a seam to satisfy the gate.

Prefer the **highest** seam that still isolates the behaviour. A Kernel test over a real
container beats a Unit test over five mocks; five mocks is a test of the mocks.

## What to check

### 1. Red evidence is recorded

The ticket file carries a `## Red evidence` section, written during implementation, with one
entry per requirement: the test name, and the failure output observed **before** the
implementation existed.

Missing evidence is a **fail**. The gate cannot reconstruct history after the fact, and accepting
its absence makes the whole tier decorative.

> If a test passed the first time it was run, the implementation already existed. Record that
> honestly and move the requirement to `lint` — it is not a TDD requirement, it is an assertion
> about code that was already there.

### 2. The test fails without the implementation

Independent of what the ticket claims — and you are independent of whoever wrote it: this
gate runs in a verifier subagent that did not implement the ticket, which is what makes the
check below honest rather than self-graded. This is the mechanical check, and it is what actually
catches a test written after the code:

1. Stash the implementation only, keeping the test files:
   `git -C "$REPO" stash push --keep-index -- {non-test paths}`, or stash everything and restore
   the test paths — either way the tree must end up with the new test and none of the new
   implementation.
2. Run the new test. It **must fail**. If it passes, the test does not exercise the new code:
   either it was written to fit behaviour that already existed, or the implementation is
   unnecessary. Both are failures, and both are invisible to a test that is only ever run green.
3. Restore the implementation.
4. Run the new test again. It **must pass**.
5. Run the target's full suite. Everything else must still pass.

Report which step failed. "The test passes without the implementation" and "the test fails with
it" are entirely different bugs and the morning report should not make them look alike.

If stashing cannot cleanly separate test from implementation — one file holds both — say so and
fall back to the recorded Red evidence alone, stating that the mechanical check was not possible.
A stated weaker check beats a fabricated stronger one.

[`verify.sh`](../verify.sh) performs steps 1–5 for the verifier: it stashes the implementation
paths by pathspec (untracked files included) in every target repository, proves they left the
tree before running anything, runs each changed `*Test.php` red, restores with `--index` and
checks the tree is identical to before, runs each test green, then each `tests/src` suite the
tests belong to. It prints `UNIT red|green|suite|mechanical` lines and never the `GATE unit`
line — §1 and §3 are the verifier's, and so is the verdict. A test-only change (no
implementation path) is reported `red: NOT APPLICABLE`; the Red evidence carries that case
alone.

On a site whose `.ddev/config.yaml` has `mutagen_enabled: true` the script also runs
`ddev mutagen sync` before the lint tools, after the stash and after the restore. Mutagen
copies the host tree into the container asynchronously, and a phpunit run issued straight
after a stash otherwise executes the previous file state — seen on wps: a red run reported
green, a green run reported red, and the suite, run last, passed. A sync that fails ends
the script with the tree restored and exit 1; results from a stale tree are not results.

### 3. Over-implementation

From HCF's `tdd-worker`, and it earns its place: **if a test passed immediately, too much was
written in a previous step.** Note it in the report. It is not a fail on its own — the code
works — but it is the signal that the ticket outgrew its slice.

Check the implementation handles the tested requirement and not four more that no test names.
Untested behaviour added under a `unit` ticket is scope creep with a test suite for cover.

### 4. Absent tooling

A site with no `phpunit.xml` cannot run this gate. On such a site a ticket must never have been
assigned `tier: unit` — the contract's default-tier table routes PHP work to `lint` instead, and
pre-flight rejects a `unit` ticket before the run starts.

Reaching this gate on such a site means pre-flight was bypassed. **Fail, do not skip.** Silently
downgrading would land untested code under a passing report, and the tier was somebody's
judgement that this work needs a test.

## Result

```
GATE unit: PASS — {n} requirements, each observed red then green
GATE unit: FAIL — no Red evidence recorded for {requirement}
GATE unit: FAIL — {test} passes with the implementation reverted
GATE unit: FAIL — {test} fails with the implementation in place: {output}
GATE unit: FAIL — this site has no phpunit configuration; the ticket should not carry tier: unit
```
