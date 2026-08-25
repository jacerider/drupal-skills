# 02 — A local font's problems drop it too

**Blocked by:** 01 (A refused declaration drops the font, not the page)
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The remaining four checks, in **definition processing**'s local branch, converted to **font
declaration refusals** through the pass ticket 01 built: a provider that is neither an installed
module nor an installed theme; a local font declaring no **font faces**; a face declaring no source;
and a source that does not exist on disk.

The last of those is the one a theme author actually trips, and it is the reported friction in
full — a single mistyped path in one theme's `*.neo.font.yml` is what returns a plugin exception on
every page render today. Its message must name the path it looked for, because "a font file does
not exist" without the path is a message that costs the author a grep.

Nothing else about the branch changes. A local font whose faces are all sound is processed exactly
as before: the provider resolves to the declaring extension's path, and each face's source is
rewritten to a site-root path. This ticket converts refusals; it does not touch the rewrite.

A note on why these are unit tests and the sibling plan's coverage of the same method is a kernel
test: the rewrite calls `base_path()`, which is bootstrap global state, and the refusal paths never
reach it — they end before the rewrite. Provider resolution asks the module and theme handlers,
both interfaces, and the file-existence check reads the app root, which is a constructor string a
test can point at a directory it owns. So the refusals need no container and no database, even
though the success path does.

Tests join the class ticket 01 created and run by path. Array shapes and return types are annotated
on the files this ticket changes.

## Acceptance criteria

- [x] it drops a local font whose provider is neither an installed module nor an installed theme
- [x] it drops a local font that declares no faces
- [x] it drops a local font with a face that declares no source
- [x] it drops a local font with a face whose source is not on disk, naming the path it looked for
- [x] it still resolves the provider and rewrites the source of a local font whose faces are sound
- [x] it throws nothing out of the local branch for any declaration, however malformed
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket changes

## Red evidence

Each criterion's test was written first and run against the unconverted local branch —
`src/FontPluginManager.php` exactly as ticket 01 left it, where `processDefinitionLocal()` still
raises a `PluginException` for all four checks. Every red below is that same throw, reached from a
different angle.

Full run in that state: `ddev phpunit web/modules/contrib/neo_font/tests/src`
→ `Tests: 58, Assertions: 233, Errors: 7.`

### it drops a local font whose provider is neither an installed module nor an installed theme

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWhoseProviderIsNeitherInstalledModuleNorInstalledTheme`

```
2) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWhoseProviderIsNeitherInstalledModuleNorInstalledTheme
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_local) could not determine provider location.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:347
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:509
```

The same refusal, reached as the control in the generic-branch test a sibling plan wrote — restated
there from "refuses by throwing" to "refuses by logging":

```
7) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testReturnsGenericFontWithoutRunningLocalProcessing
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (system_sans) could not determine provider location.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:347
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:709
```

### it drops a local font that declares no faces

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontThatDeclaresNoFaces`

```
3) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontThatDeclaresNoFaces
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_local) definition "local.faces" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:350
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:563
```

### it drops a local font with a face that declares no source

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWithFaceThatDeclaresNoSource`

```
4) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWithFaceThatDeclaresNoSource
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_local) definition "faces.*.src" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:354
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:588
```

### it drops a local font with a face whose source is not on disk, naming the path it looked for

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWithFaceWhoseSourceIsNotOnDiskNamingThePath`

```
5) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsLocalFontWithFaceWhoseSourceIsNotOnDiskNamingThePath
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_local) references a font file that does not exist. (/tmp/neo-font-declarations-6a8badba28f78/extensions/brand_module/fonts/brand-mistpyed.woff2)

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:363
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:618
```

The reported friction exactly: one mistyped `src:` in one extension's file, thrown out of the whole
discovery pass. The test's second half asserts the drop over the *set* — the mistyped font gone, the
sound font beside it in the same file and the other extension's font both still there — which the
throw above never lets it reach.

### it still resolves the provider and rewrites the source of a local font whose faces are sound

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testStillResolvesProviderAndRewritesSourceOfSoundLocalFont`

```
1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testStillResolvesProviderAndRewritesSourceOfSoundLocalFont
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (fixture_hand_built) could not determine provider location.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:347
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:154
```

This is the criterion's "still": the rewrite itself is unchanged, so what makes it red is the
refused declaration processed on the same manager one line earlier. Before this ticket that throw
ended the pass, and the sound module font and the sound theme font behind it were never processed at
all — which is what a discovery pass does to every font on a site with one bad declaration. It stays
a kernel test because the rewrite calls `base_path()`.

### it throws nothing out of the local branch for any declaration, however malformed

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testThrowsNothingOutOfTheLocalBranchForAnyDeclaration`

```
6) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testThrowsNothingOutOfTheLocalBranchForAnyDeclaration
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_local) could not determine provider location.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:347
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:323
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:233
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:705
```

Twelve declarations, the first of which never let the other eleven run — including the four shapes
the branch was never written for at all: a provider that is not a string, a `faces` value that is not
a list, a face that is not an array, and a face whose `src` is not a string.

### PHPStan at level 6 reports no missing-type findings in the files this ticket changes

Not a test. Run from the command line against this ticket's own files, without editing the generated
configuration — see **Green**.

## Green

```
ddev phpunit web/modules/contrib/neo_font/tests/src
OK (58 tests, 291 assertions)
```

The red reproduces from the implementation alone: with `src/FontPluginManager.php` restored to
`HEAD` and every test file left in place, the run is `Tests: 58, Assertions: 233, Errors: 7` — the
seven recorded above.

PHPStan at level 6, from the command line, against this ticket's own files and without editing the
generated configuration:

```
ddev exec vendor/bin/phpstan analyse --level=6 --configuration=phpstan.neon \
  web/modules/contrib/neo_font/src/FontPluginManager.php \
  web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php \
  web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php \
  web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php
```

No missing-type findings, which is the criterion. Three findings remain and all three are
**pre-existing** — the same run against both files at `HEAD` reports the same three, at the line
numbers this ticket's edits moved them from:

```
src/FontPluginManager.php
  142  Property Drupal\neo_font\FontPluginManager::$discovery
       (Drupal\Core\Plugin\Discovery\YamlDiscovery) in isset() is not nullable.  (isset.property)

tests/src/Kernel/LocalFontProcessingTest.php
  197  Call to function assert() with true will always evaluate to true.   (function.alreadyNarrowedType)
  197  Instanceof between Drupal\neo_font\FontPluginManager and
       Drupal\neo_font\FontPluginManager will always evaluate to true.     (instanceof.alwaysTrue)
```

The first is on `getDiscovery()`, which this ticket does not touch, and ticket 01 already recorded
why documenting the property as nullable trades one finding for another. The other two are on the
kernel class's `manager()` helper, written by a sibling plan and left as it was.

`ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice web/modules/contrib/neo_font/src/ web/modules/contrib/neo_font/tests/src/`
is clean.

## Notes for the verifier

- **The four kernel refusal tests moved rather than being deleted.** The spec's Further Notes said
  four of `LocalFontProcessingTest`'s six criteria describe behaviour this plan replaces. They are
  now unit tests in `FontDeclarationDropTest`, because every one of them ends before the rewrite and
  so needs neither `base_path()` nor a container — which is the ticket's own stated reason for the
  tier. The kernel class keeps the two source-rewrite criteria, untouched, and gains criterion 5's
  guard.
- **One test outside this ticket's own criteria changed**:
  `FontPluginManagerSelectorCollisionTest::testReturnsGenericFontWithoutRunningLocalProcessing`. Its
  control asserted that the same declaration typed `local` *throws* on its provider; it now asserts
  the logged refusal instead. The `assertRefuses()` helper it was the last caller of is gone, and
  the class's note that "the local branch's four checks still throw" is no longer true and no longer
  said.
- **`FontDeclarationProblem::hasRefusal()` and `::render()` are still referenced by nothing** in the
  module. They are ticket 03's prepare-time caller, landed early by ticket 01; unchanged here.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 02
CHANGED web/modules/contrib/neo_font: src/FontPluginManager.php tests/src/Unit/FontDeclarationDropTest.php tests/src/Unit/FontPluginManagerSelectorCollisionTest.php tests/src/Kernel/LocalFontProcessingTest.php
MESSAGE web/modules/contrib/neo_font: 🐛 fix(font): drop a broken local font declaration instead of throwing
NOTES: The local branch's four refusals moved from the kernel class to unit tier (they end before the rewrite, so no container is needed); the kernel class keeps only the two source-rewrite criteria plus criterion 5's guard, and the sibling suite's generic-branch control was restated from "throws" to "logs".
```

### Attempt 1 — verifier

```
VERIFIED 02: GATE lint: PASS · GATE unit: PASS — 7 criteria, each proven; the six behavioural ones observed red then green by reverting src/FontPluginManager.php to HEAD (Tests: 58, Assertions: 233, Errors: 7 — the seven recorded) and restoring it (OK, 58 tests, 291 assertions) · PRECOMMIT: ok
```

Verifier notes:

- phpcs (`Drupal,DrupalPractice`) clean on all four changed files; phpstan at the contract's
  configured level 1 reports no errors, and `./web/modules/contrib/neo_font` is in
  `phpstan.neon`'s `paths:`, so that pass is over real files rather than an empty set.
- The level-6 run reproduces exactly the three findings the ticket records, none of them a
  missing-type finding. The `isset.property` one is confirmed pre-existing: the same level-6 run
  against `src/FontPluginManager.php` at `HEAD` reports it alone.
- Two line numbers in the recorded red have drifted from the current test files — red #6 is at
  `FontDeclarationDropTest.php:730` rather than `:705`, and red #7 reaches
  `FontPluginManagerSelectorCollisionTest.php:709` through `:216`. Test names, messages and the
  totals match exactly; the files were edited after the red was captured.
- No over-implementation found. The four shapes the branch was never written for — a non-string
  provider, a `faces` value that is not a list, a face that is not an array and a non-string
  `src` — are new handling, but criterion 6 names them and its test exercises all twelve
  declarations.

### Attempt 1 — verifier

```
VERIFIED 02: GATE lint: PASS · GATE unit: PASS — 7 criteria, each observed red then green; red line numbers drifted slightly from the record but names, messages and totals match · PRECOMMIT: ok
```
