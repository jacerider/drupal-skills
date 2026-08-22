# 07 — /drupal-run pre-flight

**Blocked by:** 01 (site contract format), 03 (/drupal-setup)
**Target:** aro (this repo)
**Verification:** Run against a real plan on a live site; confirm the snapshot exists, every branch exists, and the recorded state is sufficient to roll back by hand.
**Prior art:** `reference/hcf/skills/plan-orchestrate/SKILL.md` — the Prerequisites section and Step 2. Its three-state fingerprint table (present-and-parseable / missing / present-but-unparseable, each handled differently) is well reasoned and worth porting exactly; the mistake it warns against — silently recapturing rather than halting — is one we would otherwise make.

The snapshot and multi-repo branch fan-out are ours. HCF creates a single feature branch and has no database safety net at all.

## What to build

Everything that must be true before ticket one runs, and the record that makes an overnight
run recoverable.

A DDEV snapshot restores the **database only**. It does not restore exported config, built
assets, or the git state of the package checkouts. Pre-flight therefore covers all four legs:
take a named snapshot, and create the same feature branch in the site repo and in every
package repository the plan declares it will touch.

Both the snapshot name and the full repository-and-branch list are written into the plan
file. Rollback has to be scriptable from that record alone — not reconstructed from memory in
the morning.

It also refuses to start on a tree that is not clean, because a run that begins with
uncommitted changes cannot tell its own work from yours.

## Acceptance criteria

- [x] Takes a named DDEV snapshot and records the name in the plan file.
- [x] Creates the feature branch in every target repository named by the plan's tickets.
- [x] Records the full repo-and-branch list in the plan file.
- [x] Refuses to start if any target repository has uncommitted changes, and names them.
- [x] Refuses to start if Neo DEV mode is active, and says how to exit it.
- [x] Verifies every gate the plan's tiers require is actually available on this site.
- [x] Runs the `pre-run` phase after all of the above succeed.
- [x] Emits a rollback command the user could paste in themselves.

## Implementation notes

- Live verification (snapshot exists, branches exist, hand-rollback works) is ticket 10's
  trial. The rollback block covers all four legs: snapshot, per-repo git state, `drush cim`,
  asset rebuild.
- **Trial finding (wps, neo-build-preparer):** the clean-tree rule as first written
  required the site repo clean unconditionally, which blocked a package-only plan on the
  pipeline's own uncommitted outputs. Returned to this ticket's letter — *target*
  repositories must be clean — with the site repo scoped by role: clean outside the
  pipeline workspace when it is a target, informational listing only when it is not. The
  workspace (`docs/plans/`, `docs/improvements/`, `CONTEXT.md`, `docs/adr/`, `.claude/`)
  stays uncommitted by design, per the user's decision, and is never staged into a ticket
  commit. Pre-flight also now refuses when another plan is `in_progress`.
