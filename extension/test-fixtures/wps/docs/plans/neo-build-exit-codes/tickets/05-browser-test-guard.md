# 05 — The browser-test guard refuses an unreadable status

**Blocked by:** 02 (Fatal steps end the prod build non-zero, with a failure report)
**Target:** neo_build, wps (site)
**Tier:** lint
**Status:** pending

## What to build

**Context.** The browser-test runner has a guard whose job is "never test stale assets". It is
void twice over. The Drupal-side status it consults is read through a helper that returns an
empty object when the command *fails*, indistinguishable from a command that succeeded and
reported nothing — so an unreadable guard reads as a passed guard and waves the run through. And
the build it runs first has, until ticket 02, always exited 0, so the "build failed, not running
tests against stale assets" branch could never fire.

**What ships.**

- The status read **distinguishes "the command failed" from "the command reported nothing"**.
- The guard **refuses the run** when the status could not be read, naming that reason — an
  unreadable status is not a clean one.
- A status that was read successfully but is empty keeps behaving exactly as it does today.
- The build-before-test refusal becomes real for free, because ticket 02 made the build propagate
  a status. Confirm it, do not rewrite it.
- `--force` keeps its existing meaning and still bypasses the dev-server guards.

This is the only silent-failure fix in scope. The other callers of the same swallow-and-return-null
helper, including the dev server port read, are explicitly out of scope.

**Verifying this.** Prepend a directory containing a `drush` stub that exits non-zero to `PATH`
and run the CLI's test path with the no-build flag. The test path returns before the scopes read,
so the stub is reached. Then swap the stub for one that succeeds and prints an empty JSON object,
and confirm the run is *not* refused.

For the build-before-test check, break one scope's compile the way ticket 02 did and run the test
path **without** the no-build flag: the run must be refused before Nightwatch starts. Restore it,
then finish with a full prod build before committing.

## Acceptance criteria

- [ ] with a status command that exits non-zero, the test run is refused and the message names the unreadable status
- [ ] a status command that succeeds but reports nothing does not refuse the run — today's behaviour, unchanged
- [ ] a test run whose preceding build failed is refused before Nightwatch starts
- [ ] `--force` still bypasses the dev-server guards exactly as it does today
