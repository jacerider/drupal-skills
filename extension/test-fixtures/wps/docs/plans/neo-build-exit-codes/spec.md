# Spec: Neo Build — the build CLI tells the truth about failure

**Plan:** `neo-build-exit-codes`
**Created:** 2026-08-22
**Status:** ready
**Source:** `docs/improvements/neo_build.md`, scan 2026-08-21, candidate #4 ("The build CLI
reports success whatever Vite did"), absorbing the `getNeoStatus()` blind spot named in
candidate #4's neighbourhood. Two interview rounds.

## Problem Statement

The build CLI exits 0 no matter what happened. `runViteProd()` loops the scopes calling `cli()`
without awaiting; because the child processes run synchronously the scopes do get built, but the
success line prints unconditionally, build cleanup runs unconditionally, and the first scope's
queued continuation calls `process.exit(0)` before anything could have reported otherwise. A
failed Vite or esbuild transform therefore leaves a stale `dist/`, prints "All builds completed
successfully", and exits 0.

`execAndShow()` already returns a boolean; the defect is entirely in its callers. Six build steps
have their status discarded — the dev-mode toggle, prepare, the compile, the type check, build
cleanup, and the status read behind the browser-test guard.

Three consequences, in rising order of damage:

- **The contract's build gate is not a gate.** `ddev npm run deploy` is what this site's contract
  names as its build gate, and it cannot fail.
- **A prepare failure silently compiles the wrong scope.** Prepare writes `neo.json` for the scope
  it was given. If it throws, `neo.json` still holds the previous scope's configuration, and the
  compile that follows builds *that* scope's entrypoints under this scope's name.
- **A failed build stamps the compiled-versions record.** Build cleanup deletes `_neo.lock` and
  then writes `versions.*` into `config/neo_build.info.yml` — a file committed and shared with the
  team. Today a broken build records "these versions are compiled" when they are not, and the next
  developer inherits that claim through git.

The browser-test runner is void for the same reason twice over: its "never test stale assets"
guard checks `npm run deploy`'s exit status, which is always 0, and the dev-mode guard it runs
first reads `drush neo-status` through a helper that returns an empty object when the command
fails — so an unreadable status waves the run through instead of refusing it.

The user's own package tooling already assumes the contract this spec delivers. `pkg`'s
`site_post_update()` carries the comment *"neo-cli exits 0 on a successful prod build and 1 with a
'Build failed:' message otherwise, so the status is meaningful — treat it as such"*, and prints
"build complete" after a broken build on the strength of it.

## Solution

The build CLI owns its exit status honestly. Every build step's status is read. The four **fatal
steps** — the dev-mode toggle, prepare, the compile and the type check — end the run non-zero when
they fail; the run stops at the first failing scope. A **signal exit** is not a failure, so
quitting the dev server with Ctrl-C still proceeds to the prod rebuild exactly as it does today,
while a dev server that genuinely fails to start reports that instead of silently triggering a
full rebuild of every scope.

On failure the CLI prints a **failure report** naming the scope, the step, and whether `dist/` was
written — because a type check can fail after the compile has already produced good assets, and
telling someone their assets are stale when they are not is its own bug. The success line prints
only when every scope succeeded.

Build cleanup is split at the seam that matters: it always unlocks, so nobody is left with a
`_neo.lock` and a pre-commit hook they did not ask for, but the compiled-versions stamp happens
only when the build succeeded. That requires a small addition to the Drush side, where the stamp
lives.

Finally the browser-test guard stops treating an unreadable status as a clean one: if
`drush neo-status` fails, the run is refused with that reason rather than permitted.

No opt-out flag ships. An escape hatch would be pasted into a deploy script somewhere and the gate
would be dead again wherever it landed. What ships instead is documentation — the README, the
`neo-build` skill in both its copies, and a release note saying plainly that a build which used to
"pass" may now fail, and that this is the point.

## User Stories

1. As a developer running `ddev npm run deploy`, I want a failed build to exit non-zero, so that I
   find out from the command rather than from a stale page.
2. As a developer, I want the failure to name the scope and the step, so that I know whether to
   look at my CSS, my TypeScript types, or a Drupal-side prepare error.
3. As a developer whose type check failed but whose compile succeeded, I want to be told that
   `dist/` *was* written, so that I do not go hunting for a stale-asset problem I do not have.
4. As a developer quitting a dev session with Ctrl-C, I want the prod rebuild to run exactly as it
   always has, so that the honest-exit-code change costs me nothing in daily work.
5. As a developer whose dev server could not start, I want to be told that, so that I am not
   surprised by a full production rebuild of every scope I did not ask for.
6. As a team member pulling `config/neo_build.info.yml`, I want the compiled-versions stamp to
   mean a build actually succeeded, so that the record is evidence rather than decoration.
7. As a developer whose build failed, I want `_neo.lock` and the pre-commit hook removed anyway,
   so that a failure does not also leave my checkout locked.
8. As someone running `npm start test`, I want the run refused when the build that precedes it
   failed, so that browser tests never run against assets that were not rebuilt.
9. As someone running `npm start test` when `drush neo-status` cannot be read, I want the run
   refused with that reason, so that an unreadable guard is not a passed guard.
10. As the maintainer of `pkg update`, I want `ddev npm run deploy`'s status to be meaningful, so
    that the "build FAILED — assets are stale, do not deploy this" branch that already exists can
    actually fire.
11. As a `/drupal-run` operator, I want the contract's build gate to be capable of failing, so
    that a ticket cannot pass a gate that never says no.
12. As a maintainer of the other ~30 sites, I want the behaviour change documented and released
    deliberately, so that a newly-failing build is understood as the fix rather than a regression.

## Implementation Decisions

**Repository.** Everything lands in `web/modules/contrib/neo_build` — `tools/neo-cli.cjs`, the
Drush command that performs the compiled-versions stamp, `README.md`, and
`install/skills/neo-build/SKILL.md`. The one exception is the installed skill copy at
`.claude/skills/neo-build/SKILL.md`, which is **tracked in the site repo** and must be updated to
stay byte-identical to the package's source copy.

**The fatal step set.** The dev-mode toggle (`drush neo-dev-enable|disable`), prepare
(`drush neo <scope>`), the compile (`vite build`) and the type check (`tsc`) are fatal. Build
cleanup is not — a cleanup failure after a good build must not be reported as a build failure. The
scopes read (`drush neo-scopes`) is already fatal and stays as it is.

**Prepare is fatal because it corrupts, not because it is noisy.** It writes `neo.json` for the
scope it was given; a failure leaves the previous scope's file in place and the compile then
builds the wrong entrypoints under this scope's name. It must abort before Vite runs.

**The type check is fatal, and reported distinctly.** `vite build && tsc` means a type error today
blocks nothing anywhere, and esbuild strips types without checking them, so the type check is the
only type gate the stack has. It runs after the compile, so when only the type check fails the
scope's `dist/` has already been written correctly — the failure report says so, and does not
claim stale assets. Verified during the interview: the type check passes cleanly on this site
today, so this site's builds are unaffected on day one.

**Signal exits are not failures.** A child ended by a signal reports `status: null` with a signal
name. Ctrl-C on the dev server is the everyday case and must keep behaving as it does: the dev
session ends and the prod rebuild follows. Only a genuine non-zero *status* from the dev server
aborts the run and skips the rebuild.

**Stop at the first failing scope.** A failure has already left `neo.json` and
`neo.tsconfig.json` rewritten for that scope, so continuing would build the remaining scopes on a
known-bad footing and end in a summary nobody can act on cleanly.

**The exit status.** The CLI exits with the failing child's status when it is an integer in 1–255,
and 1 otherwise (signal termination of a fatal step, or a status it cannot read).

**Build cleanup splits at the stamp.** `drush neo:build:dev:cleanup` gains an option that
suppresses the compiled-versions stamp; its default behaviour is unchanged, so a human typing
`drush neo-dev-cleanup` gets exactly what they get today. The CLI passes the suppressing option
when any scope failed. Cleanup still runs on failure, so the unlock always happens.

**The unlock always happens.** `_neo.lock` and the generated pre-commit hook are removed whether
the build succeeded or not. A failed build must not also leave the checkout unable to commit.

**The success line is conditional.** "All builds completed successfully" prints only after every
scope has succeeded. Its wording, and the wording of every other line the CLI prints on the happy
path, is unchanged.

**The browser-test guard stops trusting an empty status.** The helper that reads
`drush neo-status` distinguishes "the command failed" from "the command reported nothing", and the
guard refuses the run in the former case with that reason named. The build-before-test step
already inspects its child's status; it becomes meaningful for free once the build propagates one.

**No escape hatch.** No `--keep-going`, no environment override. `--force`'s existing meaning
(override the dev-server guards) is untouched and does not extend to failures.

**Command surface is unchanged.** `npm start`, `npm run deploy`, `npm run build:front`,
`npm run build:back`, `npm start test [tag]`, `ddev nightwatch [tag]` and every Drush alias keep
their names, arguments and their behaviour on success. `drush neo-scopes --format=json`'s shape,
which the CLI consumes, is untouched.

**Rollout.** The README's build section, the `neo-build` skill (both copies) and a release note
state that a build which used to pass may now fail. Cutting the release itself is not part of this
plan.

## Testing Decisions

Node code has no test tier on this site: the contract offers `unit`, `config`, `visual` and
`lint`, and all four are PHP or browser tiers. `neo_build` has no `package.json` and no Node test
runner, and introducing one — a fifth runner in a package shared by ~30 sites, unknown to the
contract and to `/drupal-run` — was considered and declined. **Every ticket in this plan is
therefore `lint` tier, with acceptance criteria written as scripted build-gate checks that
provoke a real failure and assert the exit status.** This is stated plainly because it is the
plan's weak point: after the checks pass, nothing regression-guards the behaviour.

Each check restores what it broke and re-runs the build to confirm a clean exit afterwards.

- **Compile failure.** Introduce a syntax error in a `front` scope `.ts` entrypoint; run
  `ddev npm run build:front`; assert a non-zero exit, a failure report naming the `front` scope
  and the compile step, and no success line. Restore, rebuild, assert exit 0.
- **Type check failure.** Introduce a type error that is valid JavaScript (an assignment of the
  wrong type); assert a non-zero exit, a report naming the type check rather than the compile, and
  a report that states `dist/` *was* written. Restore.
- **Prepare failure.** Temporarily raise an exception at the top of `Preparer::prepare()`; run
  `ddev npm run build:front`; assert a non-zero exit, a report naming prepare, and that Vite never
  ran. Restore.
- **Fail-fast across scopes.** With `front` broken, run `ddev npm run deploy`; assert the run stops
  before the `back` scope is compiled.
- **Signal exit.** Start `ddev npm start` in dev on `front`, quit with Ctrl-C, assert the prod
  rebuild runs as it does today and the process exits 0. Then occupy the dev server port and start
  a dev session; assert the run reports the dev server's failure, exits non-zero, and does not
  rebuild.
- **The compiled-versions stamp.** After a provoked failure, `git diff --exit-code
  config/neo_build.info.yml` in the site repo must be clean, while `_neo.lock` and
  `.git/hooks/pre-commit` are gone. After the restoring successful build, the same file is written
  as it is today. **A ticket touching this must carry `config/neo_build.info.yml` in its
  `## Expected config objects` list**, because the site's config export sees it either way.
- **The browser-test guard.** Prepend a directory containing a `drush` stub that exits non-zero to
  `PATH`, run the CLI's test path with `--no-build`, and assert the run is refused naming the
  unreadable status — not permitted. (The test path returns before the scopes read, so the stub is
  reached.)
- **Documentation.** `diff` the package's `install/skills/neo-build/SKILL.md` against the site's
  `.claude/skills/neo-build/SKILL.md` and assert they are identical; phpcs is not involved, so the
  `lint` gate for the docs ticket is that diff plus the contract's phpcs run over any changed PHP.

The Drush-side change (the cleanup option) is PHP behind a real seam and could take `unit`, but
the behaviour worth asserting — "a failed build leaves the record untouched" — is only observable
end to end through the CLI, which no PHP tier can drive. The option's own default is covered by
the stamp check above.

## Out of Scope

- **A Node test runner in `neo_build`.** Considered and declined in favour of scripted build-gate
  checks; revisit only if a second Node behaviour needs covering.
- **A `--keep-going` or environment override.** Declined: an opt-out recreates the bug wherever it
  is pasted.
- **`getDevServerPort()` swallowing a broken `neo.json`**, and the remaining `safeExec` callers. The
  interview scoped the silent-failure fix to the status read behind the browser-test guard; a wider
  audit was offered and declined.
- **Rolling back or preserving `dist/` after a failed build.** A failed build still leaves whatever
  Vite wrote. Saying so in the failure report is in scope; changing it is not.
- **Running the type check once per build instead of once per scope.** Real redundancy, unrelated
  to exit status.
- **The rest of the `neo_build` backlog** — candidate #3 (`NeoCss`), the remainder of #5 (routes,
  the Vite config controller, `vite-dev-client`, the glob plugin, the `exo_build:*` tag rename),
  the remainder of #6 (`NeoExtensionList`/`NeoBuild` hidden state), #7 (the scope plugin type) and
  #8 (DDEV assumptions).
- **Cutting the release.** `pkg release` is the user's call; this plan ends at a committed,
  unpushed change with its release note written.

## Further Notes

**This plan starts from the `neo-build-preparer` branch.** That plan completed and committed
during this interview (`neo_build` is on `feature/neo-build-preparer`, HEAD `77065bd`, clean), and
it rewrote `DrushCommands` — prepare is now the `neo_build.preparer` service, the command is a
shell, and `neoBuildCleanup()` takes its config factory and project root by injection. The cleanup
option this spec adds lands on that shape, not on the pre-refactor one.

**No ADR is warranted.** The three criteria are hard-to-reverse, surprising-without-context, and a
genuine trade-off; the second and third arguably hold for "the type check is fatal" and "no escape
hatch", but the **first fails** — the whole change is a few dozen lines in one CLI file plus a
Drush option, reversible in a patch release. Recording it in the release note is enough.

**The site repo gitignores `/docs` and `/CONTEXT.md`.** This spec and the glossary entries it
added are pipeline workspace on this machine and will not appear in a site commit; the tracked
site-repo change this plan produces is the installed skill copy alone.

**Provocation is part of the deliverable.** Because every check works by breaking something on
purpose, each ticket must state its restore step, and the run's pre-flight snapshot is the safety
net if one is missed.
