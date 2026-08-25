# 01 — Font fixtures, and discovery over them

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The harness the rest of this plan and every later `neo_font` plan hangs off: a **font fixture
module** and a companion test theme, plus the first kernel test that discovers what they declare.

Nothing in `neo_font` can exercise discovery today, because discovery is about what *extensions*
declared and no extension under the module's control declares anything. The fixtures fix that. The
module is hidden and marked as a testing package, following the fixture convention the sibling Neo
packages already use; the theme exists because local-font processing resolves a provider that may be
either a module or a theme, and a theme declaring fonts is the real case on this site.

Between them the fixtures declare: a generic font carrying a raw fallback stack; a Google font with
a `spec`; a local font provided by the module; a local font provided by the theme; and at least one
font whose `generic` names the fixture generic rather than one of `neo_font`'s own. Labels are
chosen so the natural-order sort has something to prove — a set that sorts differently by label than
by declaration order, with at least one pair whose ordering only natural comparison gets right.

Every declared font must survive **definition processing**, because one bad declaration throws out
of the whole discovery pass and would break every other kernel test in the module. The refusal paths
belong to tickets 02 and 03, which reach them by calling definition processing directly.

The local faces point at files that must exist on disk — the module checks existence, not
parseability, so an empty placeholder carrying the right extension is the fixture; do not commit a
real font binary.

The kernel test asserts what discovery produces. Its module list is the smallest set that lets
`neo_font`'s container compile, which is wider than the module's own dependency line: the settings
repository service inherits from `neo_settings`, and both build subscribers name `neo_build` classes
from a static method the container calls at compile time even though the info file declares no
dependency on `neo_build`. That undeclared dependency is a finding for the backlog, not something to
fix here.

Follow the test conventions the module's other plans establish — `tests/src/Kernel/`, a group
attribute naming the module, one test method per criterion with the criterion in its docblock — and
run by path. The site's PHPUnit configuration declares no suite for this module and is not edited.

## Acceptance criteria

- [x] it discovers every font a fixture module declares
- [x] it discovers every font a fixture theme declares
- [x] it replaces a non-generic font's named generic with that generic's fallback stack
- [x] it leaves a generic font's own fallback stack untouched
- [x] it returns definitions in natural label order

## Red evidence

Every red below was observed by running the tier's gate by path against this ticket's own class:

```
ddev phpunit --filter <method> web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php
```

The "implementation" this ticket goes green with is the two fixture extensions and what they
declare — the spec's own rule is that this plan has no production diff, so the fixtures *are* the
implementation. Each criterion's red is therefore the failure its test gives while the fixture data
that criterion needs does not yet exist, and each was reproduced against a fixture tree rolled back
to exactly that state. Removing `tests/modules/neo_font_test/` and
`tests/themes/neo_font_test_theme/` brings all five back.

### it discovers every font a fixture module declares

`Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testDiscoversEveryFontDeclaredByTheFixtureModule`

Red with no fixture extensions on disk at all.

```
There was 1 error:

1) Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testDiscoversEveryFontDeclaredByTheFixtureModule
PHPUnit\Framework\Exception: Unavailable module: 'neo_font_test'. If this module needs to be downloaded for testing, include it in the 'require-dev' section of your composer.json file.

/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:501
/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:349
/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:232

ERRORS!
Tests: 1, Assertions: 0, Errors: 1.
```

Green after `tests/modules/neo_font_test/` declares the fixture fonts.

### it discovers every font a fixture theme declares

`Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testDiscoversEveryFontDeclaredByTheFixtureTheme`

Red with the fixture module present and the fixture theme still missing. A theme only reaches
discovery once it is installed, so this is the install refusing rather than an empty result.

```
There was 1 error:

1) Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testDiscoversEveryFontDeclaredByTheFixtureTheme
Drupal\Core\Extension\Exception\UnknownExtensionException: Unknown themes: neo_font_test_theme.

/var/www/html/web/core/lib/Drupal/Core/Extension/ThemeInstaller.php:67
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:198
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:66

ERRORS!
Tests: 1, Assertions: 0, Errors: 1.
```

Green after `tests/themes/neo_font_test_theme/` declares `fixture_theme_local`.

### it replaces a non-generic font's named generic with that generic's fallback stack

`Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testReplacesNamedGenericWithThatGenericsFallbackStack`

### it leaves a generic font's own fallback stack untouched

`Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testLeavesGenericFontsOwnFallbackStackUntouched`

These two are one red, because they are one missing fixture: with no generic of the fixtures' own,
`fixture_google` named `sans` and there was nothing whose stack only the fixtures could have
supplied.

```
There were 2 failures:

1) Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testReplacesNamedGenericWithThatGenericsFallbackStack
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'fixture_generic'
+'sans'

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:81

2) Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testLeavesGenericFontsOwnFallbackStackUntouched
The fixture module declares the font fixture_generic.
Failed asserting that an array has the key 'fixture_generic'.

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:184
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:102

FAILURES!
Tests: 2, Assertions: 3, Failures: 2.
```

Green after the fixture module declares `fixture_generic` with a stack belonging to nothing else,
and `fixture_google` names it.

### it returns definitions in natural label order

`Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testReturnsDefinitionsInNaturalLabelOrder`

Red with both fixtures complete but declaring no `label` of their own, so every label fell back to
the family and the set had nothing to prove about the sort.

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\FontDiscoveryTest::testReturnsDefinitionsInNaturalLabelOrder
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    'fixture_local' => 'Fixture Alpha 1',
-    'fixture_generic' => 'Fixture Alpha 2',
-    'fixture_theme_local' => 'Fixture Alpha 3',
-    'fixture_google' => 'Fixture Alpha 10',
+    'fixture_generic' => 'Fixture Generic',
+    'fixture_google' => 'Fixture Google',
+    'fixture_local' => 'Fixture Local',
+    'fixture_theme_local' => 'Fixture Theme Local',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDiscoveryTest.php:118

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Green after the four fixture fonts take the `Fixture Alpha …` labels, whose 2-before-10 pair only
natural comparison orders correctly.

## Green

```
ddev phpunit web/modules/contrib/neo_font/tests/src
OK (24 tests, 78 assertions)
```

The whole module's suite, not just this class: the fixture module is now discoverable by every
`neo_font` test, so the sibling plans' unit tests are re-run to prove it changed nothing for them.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 01
CHANGED web/modules/contrib/neo_font: tests/src/Kernel/FontDiscoveryTest.php tests/modules/neo_font_test/neo_font_test.info.yml tests/modules/neo_font_test/neo_font_test.neo.font.yml tests/modules/neo_font_test/fonts/fixture-local.woff2 tests/themes/neo_font_test_theme/neo_font_test_theme.info.yml tests/themes/neo_font_test_theme/neo_font_test_theme.neo.font.yml tests/themes/neo_font_test_theme/fonts/fixture-theme-local.woff2
MESSAGE web/modules/contrib/neo_font: ✅ test(font): add font fixture extensions and cover discovery over them
NOTES: Font fixture module and theme now exist and discovery is covered; the kernel test confirms neo_font's container needs neo_build and neo_settings despite declaring neither — backlog finding, untouched.
```

### Attempt 1 — verifier

```
VERIFIED 01: GATE lint: PASS · GATE unit: PASS — 5 requirements, each observed red then green · PRECOMMIT: ok
```

Log: `.verify/01-1.log`
