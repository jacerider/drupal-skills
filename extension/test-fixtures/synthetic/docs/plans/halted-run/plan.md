# Plan: halted-run

**Status:** in_progress
**Spec:** [spec.md](spec.md)
**Issue:** jacerider/neo_image#7
**Created:** 2026-08-22
**Objective:** Synthetic. Covers the states no real plan on disk carries yet: a `failed` ticket,
a ticket file that disagrees with the plan table, a blocker naming a ticket that does not exist,
and a status the vocabulary does not know.

## Run record

- **Snapshot:** halted-run-20260822-0000
- **Commits:**
  - pkg `abc1234` — ✨ feat(thing): do the thing — ticket 01

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | First, and done | — | pkg | lint | complete |
| 02 | Second, and broken | 01 (First, and done) | pkg | unit | in-progress |
| 03 | Third, waiting on the failure | 02 (Second, and broken) | pkg | unit | pending |
| 04 | Fourth, blocked on a ticket nobody wrote | 99 (Ghost) | pkg | unit | pending |
| 05 | Fifth, in a state we do not know | 01 (First, and done) | pkg | unit | marinating |
| 06 | Sixth, in the table with no file | 01 (First, and done) | pkg | lint | pending |
| 07 | Seventh, where the table claims work the file has not done | 01 (First, and done) | pkg | unit | complete |

## Dependency graph

```
01 ─┬─► 02 ─► 03
    ├─► 05
    ├─► 06
    └─► 07
99 ─► 04
```
