# Plan: being-written

**Status:** drafting
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-22
**Objective:** Synthetic. A plan caught mid-`/drupal-tickets`: plan.md is written and its table
is the one the user approved, but only the first two ticket files exist so far.

## Run record

- **Snapshot:** —
- **Branches:** —
- **Rollback:** —

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | First, already written | — | pkg | lint | pending |
| 02 | Second, already written | 01 (First, already written) | pkg | unit | pending |
| 03 | Third, still being written | 02 (Second, already written) | pkg | unit | pending |
| 04 | Fourth, still being written | 02 (Second, already written) | pkg | unit | pending |

## Dependency graph

```
01 ─► 02 ─┬─► 03
          └─► 04
Frontier at start: 01
```
