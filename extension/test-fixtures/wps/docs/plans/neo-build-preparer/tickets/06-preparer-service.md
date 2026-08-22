# 06 — The preparer and the prepare result; the collection goes pure; `neo:build` becomes a shell

**Blocked by:** 04 (Artifact generators), 05 (`neo_build_test` becomes the kernel fixture)
**Target:** neo_build
**Tier:** unit
**Status:** complete

## What to build

**Context.** With the four generators in place (01, 04) and a fixture to prepare against (05),
the command body that still gathers, dispatches and writes moves behind a service. This is the
candidate's core, and it is one atomic swap: the preparer replaces the body and the command
delegates, in the same change, landing green.

**The preparer** — service `neo_build.preparer`, one operation: prepare a named scope and
return a **prepare result** (the artifact paths written, and the notices gathered). It owns
every side effect of today's command body, in today's order:

1. reject an unknown scope (the command no longer validates);
2. reset the module and theme extension information;
3. record the scope in Neo state, through injected state;
4. clear cached library definitions (the mechanism 01 chose);
5. suspend the render-time library rewrite for the duration;
6. build the collection from settings and state: host through the existing `NeoBuild` helper —
   tolerate the absence of a server name (as under PHPUnit) with a sensible default rather than
   a type error; port; https; the dev flag; project root and docroot from a new, replaceable
   **project-root service** (project root + docroot; an explicit failure when no root can be
   found, not a `false` where a string was promised); the module root;
7. add every Neo extension to the analysed set (via the resolver) and, for every *scoped* Neo
   extension, its contributions — Tailwind sources and imports, Vite entrypoints with the
   existence checks that produce "missing entrypoint" notices, TS includes, stylelint globs,
   primary-file detection — logic that moves **out of the collection** into the preparer;
8. dispatch the build event — same class, same name, same payload (collection + scoped
   extensions);
9. resume the rewrite and clear library definitions again;
10. run the four generators and write their artifacts, creating a destination directory when it
    is missing (a temporary root in tests has none);
11. invalidate `exo_build:build` (the name stays; backlog #5 renames it).

**The collection** loses the console output dependency and every Drush translation helper, and
the extension-walking above; it keeps add/get/clear over its data. The eight methods sibling
subscribers call — `addTailwindTheme`, `addTailwindThemeItem`, `addTailwindBase`,
`addTailwindComponents`, `addTailwindUtility`, `addTailwindUtilities`, `addTailwindVariants`,
`addTailwindSource` — keep their names and signatures; the constructor is free to change.

**The command** calls the preparer and prints: `⟢ [neo] Prepare Scope: <label>`, one
`✓ [neo] Extension added: <label> (<id>)` per added-extension notice, a `⚠ [neo] …` line per
missing-entrypoint or missing-primary-file notice, `⟢ [neo] Prepare Success`, a blank line.
Nothing the preparer could do. The other commands are untouched here (07).

**Byte-identity.** Before changing anything, capture all four artifacts from a `front` then
`back` prepare to a temporary location outside both repositories; after the change the same
sequence reproduces them byte-for-byte and the site repo shows no diff.

## Acceptance criteria

- [x] it prepares a scope into a temporary project root and writes the three root artifacts and the CSS artifact beside the primary file
- [x] it excludes the other scope's libraries and records the prepared scope in state
- [x] it dispatches the build event with the scoped extensions and a subscriber's theme item reaches neo.json
- [x] it returns a notice for each added extension and each missing entrypoint
- [x] it rejects an unknown scope
- [x] it reports the missing primary file and writes nothing to the docroot root when the scope has none
- [x] the eight subscriber-facing collection methods keep their names and signatures

## Red evidence

Observed with `ddev phpunit …/tests/src/Kernel/PreparerTest.php …/tests/src/Unit/NeoBuildCollectionContractTest.php`
on 2026-08-22, before any of this ticket's implementation existed
(`Tests: 7, Assertions: 33, Errors: 5, Failures: 1.`):

- Criterion 1 — `PreparerTest::testPreparesTheScopeIntoTheTemporaryProjectRoot`:
  `Error: Interface "Drupal\neo_build\ProjectRootInterface" not found`
- Criterion 2 — `PreparerTest::testExcludesTheOtherScopesLibrariesAndRecordsTheScopeInState`: same error
- Criterion 3 — `PreparerTest::testDispatchesTheBuildEventWithTheScopedExtensions`: same error
- Criterion 4 — `PreparerTest::testReturnsOneNoticePerAddedExtensionAndPerMissingEntrypoint`: same error
- Criterion 5 — `PreparerTest::testRejectsAnUnknownScope`: failed — the exception was that `Error`,
  not the expected `InvalidArgumentException`
- Criterion 6 — `PreparerTest::testReportsTheMissingPrimaryFileAndWritesNothingToTheDocrootRoot`:
  same `Error`
- Criterion 7 — `NeoBuildCollectionContractTest::testSubscriberFacingMethodsKeepTheirNamesAndSignatures`:
  **passed on its first run.** The eight methods already carry these signatures; this reflection
  test is the regression guard the spec asks for ("so a rename fails loudly"), not TDD evidence —
  recorded honestly per the unit gate.

## Run notes (2026-08-22)

- **Green:** `ddev phpunit --testsuite neo_build` → OK (28 tests, 169 assertions). Unit gate
  mechanical check: the ten implementation files stashed (tests, fixture subscriber and the
  back-only fixture module kept) → 5 errors, 1 failure; restored → OK.
- **Byte-identity:** front-then-back `drush neo` through the preparer reproduced `neo.json`,
  `neo.tsconfig.json` and both `tailwind.neo.css` files byte-for-byte against the pre-01 baseline;
  `phpstan.neon` identical to 02's; site repo clean. Console output is line-for-line what it was
  (`⟢ Prepare Scope`, one `✓ Extension added` per extension, `⟢ Prepare Success`, blank line);
  `drush neo sideways` still says `Scope 'sideways' does not exist.` (now an
  `InvalidArgumentException` from the preparer).
- **Scope filtering is at the extension level, as it always was.** Prepare takes every library
  of each scoped extension; a library's own `neo: { scope }` is not a prepare filter (it drives
  the dev-mode rewrite). Filtering per library would change `neo.json` on this site —
  neo_alchemist's back-only `field-browser` and front-only `read-time`/`share`/`swap` would move
  — and break the byte-identity guarantee, so the criterion "excludes the other scope's
  libraries" is proven with a back-only fixture module (`neo_build_test_back`) that the front
  prepare leaves out. Flagged in the report as a possible follow-up, not changed here.
- **Services:** `neo_build.preparer` (`Preparer::prepare(string $scope): PrepareResult`) and
  `neo_build.project_root` (`ProjectRootInterface`, default `ProjectRoot`; no root → exception).
  The result carries artifacts (paths) and typed notices (`PrepareNotice::EXTENSION_ADDED`,
  `MISSING_ENTRYPOINT`, `MISSING_PRIMARY_FILE`) in the order they arose; the command prints them.
- **Existence checks are absolute now** (`$appRoot . '/' . $path`): the same answers under drush
  (CWD = docroot) and correct under PHPUnit (CWD = site root). The stylelint directory-to-glob
  widening moved out of the collection into the preparer for the same reason.
- **Collection:** constructor drops the console output (no Drush helper remains); the extension
  walk (`addModule`/`addTheme`/`addExtension`/`addTailwindFromExtension`/`addViteLibFromLibrary`/
  `addStylelintFromLibrary`/`isTailwindBaseCss`) moved to the preparer. The eight
  subscriber-facing methods are pinned by `NeoBuildCollectionContractTest` (reflection).
- **NeoBuild::getNeoSetting():** host defaults to `localhost` when `$_SERVER['SERVER_NAME']` is
  unset (PHPUnit) instead of a warning-turned-error.
- **Command:** `neo:build` is a shell; its constructor lost `event_dispatcher`, `theme_handler`,
  `library.discovery` and the resolver and gained the preparer. The other commands are untouched
  (07). The 4 pre-existing `\Drupal calls` phpcs warnings remain there (07).
- **Fixture additions for these tests:** `neo_build_test` gained a build-event subscriber that adds
  a theme item and records the event's extensions in state; `neo_build_test_back` is a back-only
  Neo module with one CSS library.
