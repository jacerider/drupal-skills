# Plan: drupal-pipeline

**Status:** ready
**Created:** 2026-08-21
**Spec:** [spec.md](spec.md)
**Objective:** Build a nine-skill pipeline that carries Drupal feature work from intake to
committed code, with verification built for Drupal rather than for a fast JS test suite.

## Run record

Populated by `/drupal-run` at pre-flight. Empty until a run starts.

- **Snapshot:** —
- **Branches:** —
- **Rollback:** —

## Tickets

| # | Ticket | Blocked by | Target | Verification | Status |
|---|--------|-----------|--------|--------------|--------|
| 01 | [Site contract format](tickets/01-site-contract.md) | — | aro | Cold-read on a real site | complete |
| 02 | [Phase discovery script](tickets/02-phase-discovery.md) | — | aro | Fixture shell tests | complete |
| 03 | [/drupal-setup](tickets/03-drupal-setup.md) | 01, 02 | aro | Two real sites | complete |
| 04 | [/drupal-spec](tickets/04-drupal-spec.md) | 01 | aro | Real feature interview | complete |
| 05 | [/drupal-tickets](tickets/05-drupal-tickets.md) | 01, 04 | aro | Executable DAG | complete |
| 06 | [Verification tier gates](tickets/06-verification-tiers.md) | 01, 02 | aro | Deliberate failures | complete |
| 07 | [Run pre-flight](tickets/07-run-preflight.md) | 01, 03 | aro | Live snapshot + branches | complete |
| 08 | [Run frontier walk](tickets/08-run-frontier.md) | 05, 06, 07 | aro | Live multi-ticket plan | complete |
| 09 | [Commit fan-out and report](tickets/09-run-commit-report.md) | 08 | aro | Multi-repo ticket | complete |
| 10 | [End-to-end trial](tickets/10-end-to-end-trial.md) | 03, 04, 05, 09 | live site | Is the verification | pending |
| 11 | [/drupal-review](tickets/11-drupal-review.md) | 01 | aro | Planted defects | complete |
| 12 | [/drupal-triage](tickets/12-drupal-triage.md) | 01, 10 | aro | Three real requests | pending |
| 13 | [/drupal-handoff](tickets/13-drupal-handoff.md) | 01, 10 | aro | Cold resumption | pending |
| 14 | [Promote to global](tickets/14-promote-to-global.md) | 10 | aro + `~/.claude` | Runs from another site | pending |
| 15 | [/drupal-improve](tickets/15-drupal-improve.md) | 01, 04 | aro | Real scan of a jacerider package | complete |
| 16 | [/drupal-backlog](tickets/16-drupal-backlog.md) | 04, 05, 15 | aro | Real backlog, one pick, N plans | complete |

## Dependency graph

```
01 ─┬─► 03 ─────────────► 07 ─┐
    │                          │
02 ─┴─► 06 ──────────────┐    │
                          ├────┴─► 08 ─► 09 ─► 10 ─┬─► 12
01 ─► 04 ─► 05 ──────────┘                          ├─► 13
                                                     └─► 14
01 ─► 11
01 ─► 04 ─► 15 ─┐
      04, 05 ───┴─► 16
```

**Frontier at start:** 01, 02, 04, 11 — four tickets with no blockers.

**Frontier now:** 10 alone. Tickets 01–09, 11, 15 and 16 are complete; 12, 13 and 14
stay blocked until the end-to-end trial has run on a live site and its findings are folded
back in.

## Notes

**Every ticket names its prior art.** Both source repos are checked out at `reference/`; the
spec's Prior Art section holds the full mapping and the list of what we deliberately do not
take. Tickets 02 and 12 are close to direct ports. Tickets 06 (the `config` and `visual`
tiers), 09 (commit fan-out) and 07 (snapshot pre-flight) have no prior art in either repo —
that is the new work.

Tickets 01, 02, 04 and 11 are unblocked immediately but are **not** tagged isolated: they all
write into the same `.claude/skills/` tree and would collide. This plan runs serially.

Ticket 10 is the real gate. Nothing promotes until one live feature has gone spec → tickets →
run unattended and the findings have been fed back into 01–09.
