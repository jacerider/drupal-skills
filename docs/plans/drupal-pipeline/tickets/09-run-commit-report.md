# 09 — /drupal-run commit fan-out and report

**Blocked by:** 08 (run frontier walk)
**Target:** aro (this repo)
**Verification:** A ticket touching both the site repo and a package repo produces two correct commits, each passing that repo's own pre-commit hook, with nothing pushed.
**Prior art:** `reference/hcf/skills/plan-orchestrate/SKILL.md` Step 4a. Take its **ordering invariant** — nothing is committed until after the full suite passes, and `pre-commit` runs after tests and before the commit — and its test-failure isolation stash, which distinguishes "a gate agent broke this" from "the implementation is broken."

**Do not take its commit itself.** `git add -A` at the project root is the bug this ticket exists to avoid; see the spec's "What we deliberately do not take."

## What to build

The commit stage and the report that closes a run.

One commit per ticket, per repository. A ticket touching the site and two packages produces
three commits, each staged and committed **inside its own repository** — never with a single
`git add -A` at the site root, because `web/modules/contrib/` is gitignored there and such a
commit would capture none of the package work while appearing to succeed. This is the single
most important thing this ticket gets right.

Messages follow Conventional Commits with a leading gitmoji, so pipeline commits are
indistinguishable from hand-written ones. Each repository's own pre-commit hook fires
normally and a rejection halts the run rather than being worked around.

Nothing is ever pushed. The report names every commit made, in which repository, so a commit
to a shared package is never something discovered later.

## Acceptance criteria

- [ ] Stages and commits inside each target repository separately.
- [ ] Never runs `git add -A` at the site root.
- [ ] Messages follow Conventional Commits with a gitmoji and respect the 100-character limit.
- [ ] A rejecting pre-commit hook halts the run and surfaces the hook's own output.
- [ ] Nothing is pushed, and the report says so explicitly.
- [ ] The report lists every commit: repository, subject line, and the ticket it came from.
- [ ] The report names the snapshot and branches, and repeats the rollback command.
- [ ] On a halted run the report additionally names the failing ticket, gate, and output.
- [ ] Runs the `post-run` phase before emitting the report.
