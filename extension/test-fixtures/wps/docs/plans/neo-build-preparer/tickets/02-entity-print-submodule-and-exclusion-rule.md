# 02 — `neo_build_entity_print` submodule and the exclusion rule

**Blocked by:** 01 (PHPStan artifact: corrected rules and its generator; the site gate comes alive)
**Target:** neo_build, wps
**Tier:** unit
**Status:** complete

## What to build

**Context.** Since 01, `neo_build` is an analysed extension. Its dev-mode `entity_print`
asset-renderer shim — a class extending `entity_print`'s renderer, swapped in by the module's
service provider whenever the `entity_print.asset_renderer` service exists — makes PHPStan fail
on every site without `entity_print` with errors it *refuses to ignore* ("use excludePaths
instead", verified). The shim is a wanted feature wherever `entity_print` is enabled. The spec's
answer is a submodule plus a generic rule, not a one-file special case.

**The submodule.** `neo_build_entity_print`, `package: Neo`, depending on `entity_print` and
`neo_build`, carrying the renderer and its own service-provider alter. Behaviour unchanged:
dev-mode only, swaps the renderer so prints pick up Neo's CSS-as-JS assets. Remove the old
service provider from `neo_build` in the same change — the feature is dev-mode only, so the gap
between code update and `updatedb` costs nothing a site would notice.

**The update hook.** The module's first update hook (follow core's `hook_update_N` numbering):
enable the submodule when `entity_print` is enabled, do nothing otherwise. Put the decision in a
small class or service the hook delegates to, so a kernel test can fake the "entity_print is
enabled" answer — `entity_print` is not installed on this site.

**The exclusion rule.** In the resolver from 01: within each analysed extension's directory, any
*nested* extension (a module or theme whose own info file lives below that directory) whose
declared dependencies are not all installed on disk is listed under `excludePaths`.
Installed-but-disabled nested extensions stay analysed. The generator renders `excludePaths`,
omitted when empty. A rule about resolvability — never a list of files.

**The site.** Prepare `front` then `back` and commit the regenerated `phpstan.neon` in the site
repo: it now carries the submodule under `excludePaths` (this site has no `entity_print`). After
this ticket a whole-tree level-1 run over `neo_build` reports only the two `NeoExtensionList`
findings ticket 03 removes. Add a release-note line: sites with `entity_print` get
`neo_build_entity_print` enabled by `updatedb`.

## Acceptance criteria

- [x] it excludes a nested extension whose declared dependency is not installed on disk
- [x] it keeps a nested extension that is installed but not enabled
- [x] it installs neo_build_entity_print on update when entity_print is enabled
- [x] it leaves the module list unchanged on update when entity_print is absent
- [x] it excludes neo_build_entity_print from neo_build's analysed path when entity_print is not installed

## Red evidence

Observed with `ddev phpunit web/modules/contrib/neo_build/tests/src` on 2026-08-22, before any of
this ticket's implementation existed (`Tests: 12, Assertions: 23, Errors: 5, Failures: 1.`):

- Criterion 1 — `AnalysedExtensionResolverTest::testExcludesNestedExtensionWhoseDependencyIsNotOnDisk`:
  `Error: Call to undefined method Drupal\neo_build\AnalysedExtensionResolver::resolveExcluded()`
- Criterion 2 — `AnalysedExtensionResolverTest::testKeepsNestedExtensionThatIsOnDiskButNotEnabled`:
  `Error: Call to undefined method Drupal\neo_build\AnalysedExtensionResolver::resolveExcluded()`
- Criterion 3 — `EntityPrintSubmoduleInstallerTest::testInstallsTheSubmoduleWhenEntityPrintIsEnabled`:
  `Error: Class "Drupal\neo_build\EntityPrintSubmoduleInstaller" not found`
- Criterion 4 — `EntityPrintSubmoduleInstallerTest::testLeavesTheModuleListUnchangedWhenEntityPrintIsAbsent`:
  `Error: Call to undefined function Drupal\Tests\neo_build\Kernel\neo_build_update_11001()`
- Criterion 5 — `AnalysedExtensionResolverTest::testExcludesTheEntityPrintSubmoduleWhenEntityPrintIsNotOnDisk`:
  `Error: Call to undefined method Drupal\neo_build\AnalysedExtensionResolver::resolveExcluded()`
- Generator renders `excludePaths` — `PhpstanGeneratorTest::testRendersExcludePathsWhenThereAreAny`:
  failed (the key set was `level, paths, fileExtensions, ignoreErrors`; no `excludePaths` rendered)

## Run notes (2026-08-22)

- **Green:** `ddev phpunit web/modules/contrib/neo_build/tests/src` → OK (12 tests, 36 assertions).
  Unit gate mechanical check: implementation stashed (tests and fixtures kept) → 5 errors,
  1 failure; restored → OK.
- **Byte-identity:** front-then-back prepare reproduced `neo.json`, `neo.tsconfig.json` and both
  `tailwind.neo.css` files byte-for-byte against the pre-01 baseline. `phpstan.neon` differs from
  01's output by exactly one block: `excludePaths: [./web/modules/contrib/neo_build/modules/neo_build_entity_print]`.
  No other nested extension on this site fails the rule.
- **Whole-tree phpstan over neo_build:** the two `NeoExtensionList` findings only (lines 65 and 88;
  ticket 03). PHPStan also prints three "Ignored error pattern … was not matched" notices — an
  artefact of analysing a subset of the configured paths, not code findings.
- **Update hook:** `neo_build_update_11001()` delegates to `EntityPrintSubmoduleInstaller`.
  Numbering follows the sibling packages (`neo_alchemist_update_11001`, `neo_modal_update_11001`).
- **Release-note line** (the package has no changelog file; the update hook's description is what
  `updatedb` prints): *Sites with `entity_print` enabled get `neo_build_entity_print` enabled by
  `drush updatedb`; the dev-mode print-asset shim now lives there. Sites without `entity_print`
  are untouched.* Ticket 08's README section repeats it.
- **Lint:** the moved shim `modules/neo_build_entity_print/src/Asset/EntityPrintAssetRenderer.php`
  is under `excludePaths` on this site (entity_print absent), so phpstan skipped it by design;
  phpcs on it is clean. The 4 pre-existing `\Drupal calls` warnings in `DrushCommands.php` remain
  (ticket 07).
