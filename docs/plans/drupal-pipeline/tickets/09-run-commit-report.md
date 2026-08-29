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

- [x] Stages and commits inside each target repository separately.
- [x] Never runs `git add -A` at the site root.
- [x] Messages follow Conventional Commits with a gitmoji and respect the 100-character limit.
- [x] A rejecting pre-commit hook halts the run and surfaces the hook's own output.
- [x] Nothing is pushed, and the report says so explicitly.
- [x] The report lists every commit: repository, subject line, and the ticket it came from.
- [x] The report names the snapshot and branches, and repeats the rollback command.
- [x] On a halted run the report additionally names the failing ticket, gate, and output.
- [x] Runs the `post-run` phase before emitting the report.

## Implementation notes

- The multi-repo two-commit test runs live in ticket 10. Message format is restated inline
  (standalone rule) and matches the user's commit-message skill; hooks are never bypassed.
- **Trial finding (wps, neo-build-preparer):** the first live run correctly left the
  feature branch checked out and un-merged — but the skill had never *said* that was the
  end state, and the user had to ask whether it was intended. Now specified: the run's
  last git action in each repository is its final ticket commit; every target repo is left
  on `feature/{plan}` (the checkout is the running code, so review sees the result live);
  merging into `develop` is the user's review verdict, handed to them as ff-only commands
  in the report. Adoption is publishing-adjacent — `pkg push` ships `develop` everywhere —
  so the run never does it.
- **Refinement (user request, wps trial):** a completed run now offers adoption
  interactively after the report — merge into the prior branch and switch (ff-only,
  pre-checked across all repositories so nothing half-adopts), keep-branch variant, or
  stay for review. The run still never merges uninvited, and a halted run never gets the
  offer.
- **Trial finding (wps, neo-build-tailwind-stylesheet):** a completed run ended at the
  report — no adoption ask, no pointer to `/drupal-review`. The offer section preceded the
  report section in the skill, so a sequential reader treated it as done; it now follows
  the report, titled "The last act", the Done-when requires the question answered, and the
  report's review line names `/drupal-review {plan}`.
- **Trial finding (wps, neo-build-tailwind-stylesheet):** ticket 08's deliverable lived
  under `.claude/` in the site repo, which the workspace exclusion refused to stage — the
  plan finished "complete" with an uncommitted deliverable. Exception added: a path the
  ticket names as its deliverable is ticket work wherever it lives; gitignored paths are
  reported as delivered-untracked rather than claimed as committed.
- **Trial finding (wps, 2026-08-28, "why does a run take hours"):** the three 3-ticket runs
  measured 63, 48 and 43 minutes of work; the one that read as eight hours had waited 432
  minutes on the adoption question after finishing. The orchestration is 4–5 minutes of
  that; implementers 9–17 and verifiers 4–8 minutes per ticket, each implementer ending at
  127K–195K tokens — which settled the proposed no-subagent `--speed` mode (spec, "do not
  take"). The Run record now carries `**Started:**`, every Run log heading its wall-clock
  span, and the report a `## Timing` block with a `finished` stamp.
- **Trial finding (wps, 2026-08-29):** every adopted plan left its package dirty — the
  spec's `CONTEXT.md` edits and ADRs, which the run never staged by design. Adoption is the
  review that rule was protecting, so a merge answer now commits the plan's documentation
  first (CONTEXT.md, and the ADRs whose `Issue:` is this plan's; another plan's ADR is named
  and left), through `site-refs.sh`, as its own docs commit on the feature branch.
- **User rule (2026-08-29): a package never names a site.** An audit of every `jacerider/*`
  checkout on wps and coss found the pipeline's own doing (`**Plan:** … on wps` in 17
  ADRs, seven site names in `neo_build` ADR 0001) beside older leaks (`wps.ddev.site` as a
  test fixture URL in `neo_build`, a `/Users/*/Sites/*/*` comment) and ~130 "this site"
  phrasings, most of them legitimate runtime strings. `site-refs.sh` now runs on every
  package commit's added lines before the commit (DDEV project, directory names, site
  path, host paths; `--tree --soft` audits a package), the implementer brief carries the
  rule, and the ADR shape carries `Issue:` alone.
