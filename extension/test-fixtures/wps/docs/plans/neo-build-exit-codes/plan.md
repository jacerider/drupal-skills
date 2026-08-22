# Plan: neo-build-exit-codes

**Status:** in_progress
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-22
**Source:** `docs/improvements/neo_build.md` candidate #4, absorbing the `getNeoStatus()` blind
spot in its neighbourhood

## Objective

The build CLI owns its exit status honestly. Every build step's status is read; the four fatal
steps — the dev-mode toggle, prepare, the compile and the type check — end the run non-zero, the
run stops at the first failing scope, and a failure report names the scope, the step and whether
`dist/` was written. A signal exit stays what it always was: quitting the dev server proceeds to
the prod rebuild. Build cleanup splits at the seam that matters — it always unlocks, and stamps
the compiled-versions record only when the build succeeded. The browser-test guard stops reading
an unreadable status as a clean one. No opt-out flag ships; the rollout is documentation and a
release note.

## Run record

- **Snapshot:** `neo-build-exit-codes-20260822-1349`
- **Branches:** `feature/neo-build-exit-codes` in: `.` (wps site, was `master`@c90acaad),
  `web/modules/contrib/neo_build` (was `develop`@fc64750)
- **Pre-existing site dirt (untouched by this run):** None. Both target repositories were
  fully clean at pre-flight, including untracked files.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-build-exit-codes-20260822-1349
  git -C /Users/jacerider/Sites/augustAsh/wps checkout master && \
    git -C /Users/jacerider/Sites/augustAsh/wps branch -D feature/neo-build-exit-codes
  git -C /Users/jacerider/Sites/augustAsh/wps/web/modules/contrib/neo_build checkout develop && \
    git -C /Users/jacerider/Sites/augustAsh/wps/web/modules/contrib/neo_build branch -D feature/neo-build-exit-codes
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  | Repository | Commit | Subject | Ticket |
  |---|---|---|---|
  | wps (site) | `7571ea2d` | 🔧 chore(build): baseline the compiled-versions record against installed packages | 01 |

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | Baseline: commit the site's current build outputs | — | wps | lint | complete |
| 02 | Fatal steps end the prod build non-zero, with a failure report | 01 | neo_build, wps | lint | pending |
| 03 | The dev path: a signal exit is not a failure, a failed dev server is | 02 | neo_build, wps | lint | pending |
| 04 | The compiled-versions stamp only on success; the unlock always | 02 | neo_build, wps | lint | pending |
| 05 | The browser-test guard refuses an unreadable status | 02 | neo_build, wps | lint | pending |
| 06 | Docs: README, both skill copies, release note | 03, 04, 05 | neo_build, wps | lint | pending |

No ticket is isolated; everything runs serially. Every ticket touches the build CLI or runs a
build that rewrites `neo.json`, `dist/` and the compiled-versions record.

## Dependency graph

```
                 ┌─► 03 ──┐
01 ─► 02 ────────┼─► 04 ──┼─► 06
                 └─► 05 ──┘
Frontier at start: 01
```

Validated 2026-08-22, mechanically: acyclic, every blocker exists, frontier non-empty. 06's edge
to 02 is transitive through all three of 03/04/05 and is deliberately not declared.

## Notes for the run

- **Every ticket lists the site repo as a target, and that is not padding.** This site *tracks*
  its build outputs — `web/themes/{front,back}/dist`, `neo.tsconfig.json`, `phpstan.neon` and
  `config/neo_build.info.yml` are all committed, and every prod build rewrites some of them. A
  ticket that ran a build without the site repo being a target would leave that churn on `master`
  unbranched.
- **Never finish a ticket on a single-scope build.** A single-scope build rewrites the tracked
  `neo.tsconfig.json` for that scope alone, silently dropping the other scope's entries. Most
  provocation checks use a single-scope `front` build because it is faster; every ticket must end
  with a full `ddev npm run deploy` before anything is committed.
- **01 is first for a mechanical reason.** The compiled-versions record lags three installed
  packages (the contract names them), so the first build of the run rewrites far more than any
  ticket's own change. 01 absorbs that once, so 02's commit is its own diff and 04 can assert "the
  stamp did not happen" without competing with a moving baseline. Nothing may be reordered ahead
  of it.
- **Provocation is part of the deliverable.** Every check works by breaking something on purpose.
  Each ticket names its restore step; restore before the next check begins, and let the run's
  pre-flight snapshot be the net if one is missed.
- **Every ticket is `lint` tier and this is the plan's known weak point.** Node code has no test
  tier on this site — the contract's four tiers are all PHP or browser tiers — and introducing a
  Node runner into a package shared by ~30 sites was considered and declined. The acceptance
  criteria are scripted build-gate checks that provoke a real failure and assert the exit status.
  After they pass, nothing regression-guards the behaviour.
- **04 carries an `## Expected config objects` list on a `lint` ticket.** That is intentional: the
  behaviour under test is that `neo_build.info` must *not* change on a failed build, which a
  config scope gate would read backwards. The list is there so the run knows which object is in
  play.
- **02 deliberately leaves the dev server's status unread**, so Ctrl-C keeps working while 02 is
  in flight. 03 owns that half. Do not pull it forward.
- **Two traps worth knowing before writing a check.** A blanket failing `drush` stub on `PATH`
  aborts at the scopes read, which is already fatal, so the dev-toggle check needs a shim that
  forwards everything except the one command. And occupying the dev server port with anything
  that answers HTTP makes the CLI print "leaving it alone" and exit 0 — a different code path
  than the one ticket 03 is testing.
- **The package's `version:` field is never touched**; release tooling owns it. Cutting the
  release is out of scope — this plan ends at a committed, unpushed change with its release note
  written.
