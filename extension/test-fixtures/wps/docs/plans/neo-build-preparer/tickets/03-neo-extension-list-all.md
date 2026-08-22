# 03 — `NeoExtensionList::all()` returns the built list

**Blocked by:** 01 (PHPStan artifact: corrected rules and its generator; the site gate comes alive)
**Target:** neo_build
**Tier:** unit
**Status:** complete

## What to build

**Context.** The Neo extension list caches the built list on first call, but an un-scoped
*second* call returns an undefined local instead of the cache — a confirmed `TypeError`
(return value must be of type array, null returned). It is latent only because every caller
today calls once per process; a status-report page plus any other un-scoped caller in one
request would 500. The same method also reads an undefined `$extensionsToAdd` lookup that does
nothing. Both are level-1 PHPStan findings now that `neo_build` is analysed.

**The fix.** Un-scoped calls return the built cache on every call; the scoped path filters that
cache as today. Remove the undefined lookup. Nothing else in the class changes — the rest of
backlog candidate #6 (static state helpers, the per-call manifest, the dev-server triad) is out
of scope. After this ticket a whole-tree level-1 run over `neo_build` is clean.

## Acceptance criteria

- [x] it returns the same built list on a second un-scoped call
- [x] it filters by scope after an un-scoped call has built the list

## Red evidence

Observed with `ddev phpunit web/modules/contrib/neo_build/tests/src/Kernel/NeoExtensionListTest.php`
on 2026-08-22, before the fix (`Tests: 3, Assertions: 4, Errors: 2, Warnings: 1.`):

- Criterion 1 — `NeoExtensionListTest::testReturnsTheSameBuiltListOnTheSecondUnscopedCall`:
  `TypeError: Drupal\neo_build\NeoExtensionList::all(): Return value must be of type array, null returned`
  (`src/NeoExtensionList.php:88`, plus `Undefined variable $neoExtensions`).
- Same defect, scoped-first order — `NeoExtensionListTest::testReturnsTheBuiltListWhenTheScopedCallCameFirst`:
  the same `TypeError` at `src/NeoExtensionList.php:88`.
- Criterion 2 — `NeoExtensionListTest::testFiltersByScopeAfterAnUnscopedCallHasBuiltTheList`:
  **passed on its first run.** The scoped-after-un-scoped path already worked; this test is a
  regression guard pinning that the fix keeps it working, not TDD evidence — recorded honestly per
  the unit gate.

## Run notes (2026-08-22)

- **Green:** `ddev phpunit web/modules/contrib/neo_build/tests/src` → OK (15 tests, 46 assertions).
  Unit gate mechanical check: `src/NeoExtensionList.php` stashed (test kept) → 2 errors, 1 warning
  (the TypeError); restored → OK.
- **Fix:** un-scoped calls return `$this->neoExtensionsBuilt`; the undefined `$extensionsToAdd`
  lookup is gone. Nothing else in the class changed.
- **Comments elsewhere:** two notes that described this defect were updated — the resolver test's
  "one resolve() per method" docblock paragraph (removed) and `neo:build`'s "must be the first
  call in the process" comment (now describes what is resolved). Comment-only.
- **Whole-tree phpstan over neo_build:** no findings. PHPStan still exits 1 on this subset run,
  solely because three `ignoreErrors` patterns match nothing inside neo_build
  (`reportUnmatchedIgnoredErrors`, default on); on the full configured path set they match.
- **phpcs:** the 4 pre-existing `\Drupal calls` warnings in `DrushCommands.php` remain (ticket
  07); the new test file is clean after two method renames (consecutive capitals) and two docblock
  capitalisations that phpcs flagged on first run.
