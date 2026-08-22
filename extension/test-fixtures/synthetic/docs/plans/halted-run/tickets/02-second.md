# 02 — Second, and broken

**Blocked by:** 01 (First, and done)
**Target:** pkg
**Tier:** unit
**Status:** failed

## What to build

The ticket file says `failed` while the plan table still says `in-progress`, which is exactly
what a halted run leaves behind: the run writes the ticket first and does not always get to the
table. The file wins.

## Acceptance criteria

- [x] the first thing works
- [ ] the second thing works
- [ ] the third thing works

## Run notes (2026-08-22)

GATE unit: FAIL — 1 failed assertion in `SecondTest::testTheSecondThing`.
