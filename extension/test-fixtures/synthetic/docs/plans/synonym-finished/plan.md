# Plan: synonym-finished

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-31
**Objective:** Synthetic. A finished run whose ticket file carries a status synonym ("done")
instead of `complete`. The table and the plan header both say complete, the file wins and
parses unknown — the tree must flag it rather than spin on it forever.

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | First, truly complete | — | pkg | unit | complete |
| 02 | Second, "done" | 01 (First, truly complete) | pkg | unit | complete |
