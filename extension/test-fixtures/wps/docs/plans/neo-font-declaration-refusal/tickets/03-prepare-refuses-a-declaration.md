# 03 — Prepare refuses a declaration it cannot build

**Blocked by:** 01 (A refused declaration drops the font, not the page), 02 (A local font's problems
drop it too)
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The other half of the trade. Tickets 01 and 02 made a bad declaration quiet at runtime; this one
makes it loud where the author is standing.

The **font declaration check**: a public method on the font plugin manager that runs the same
internal pass over the **declaration files themselves** and returns every **font declaration
problem** it finds, across every extension, without logging and without dropping anything. It reads
the files rather than the cached definition set on purpose, and this is not an optimisation
detail — a refusal removes the definition from that set, so a cache-served set cannot report what is
missing from it. The extra YAML pass and the `file_exists()` per declared face cost a step a human
triggered.

A **new event subscriber on the build event**, in `neo_font`, holding the plugin manager and nothing
else, registered ahead of the emitting subscriber so a refusal happens before anything reaches the
**collection**. It runs the check and, when any problem is a **font declaration refusal**, throws
one `\InvalidArgumentException` listing **every** refusal — each naming the declaring extension, the
font key and the reason. Not the first: all of them, because a theme that got three face paths wrong
should learn all three in one build. `\InvalidArgumentException` rather than `PluginException`,
matching the shape prepare already refuses declarations with and which the **build CLI** reports as
a failed fatal step.

It must be a **separate class** from the subscriber that emits Tailwind theme data. The
`neo-font-role-resolver` plan decided that the emitting subscribers inject the **role resolver** and
nothing else; putting the check into one of them would undo that.

A **font declaration report** does not fail prepare and is not surfaced through the prepare result.
The prepare result is `neo_build`'s and carries no severity by design; adding to it would mean
widening the build-event surface, which every `neo_build` plan's Out of Scope forbids and which is
unnecessary, because a report is already logged at discovery.

`neo_font.info.yml` declares `neo` only, while both existing build subscribers name `neo_build`
classes from a static method the container calls at compile time. This ticket adds a third such
class, which is what makes the omission load-bearing rather than merely true, so **declare the
`neo_build` dependency here**. It cannot cycle: `neo_font` depends on `neo`, and `neo` already
depends on `neo_build`.

Two test layers. The subscriber is a unit test against a mocked plugin manager returning a problem
list. The check is a kernel test, because it reads the real declaration files over the real
extension list — so this ticket adds a **broken-declaration fixture**: a hidden test module whose
`*.neo.font.yml` declares fonts that fail on purpose, one per refusal. It is deliberately a
*second* fixture, separate from the clean **font fixture module**; tests written before this plan
assume every font that one declares survives processing, and the two must never be enabled together
in such a test. That a broken declaration no longer breaks the discovery pass is itself one of the
things this fixture proves.

Tests run by path; the site's `phpunit.xml` is not edited. Array shapes and return types are
annotated on every file this ticket adds or changes.

## Acceptance criteria

- [x] it reports every problem across every declared font, not only the first
- [x] it reads the declaration files rather than the cached definitions, so a dropped font is still
      reported
- [x] it reports nothing when every declared font is sound
- [x] it fails the build event when any problem is a refusal, naming the extension, the font key and
      the reason for each
- [x] it lets the build event proceed when the only problems are reports
- [x] it discovers the other fonts normally while a broken-declaration fixture is enabled
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket adds or changes

## Red evidence

Every criterion's test was written before any of this ticket's implementation existed and run
against that state: `checkDeclarations()` absent from the manager and its interface, no
`NeoBuildDeclarationEventSubscriber` and no service entry for one, and no broken-declaration
fixture module. The fixture is implementation this ticket adds, not scaffolding that predates it,
so a test needing it is red without it — which is what makes criteria 1, 2 and 6 red for the
reason they are.

Full run in that state: `ddev phpunit web/modules/contrib/neo_font/tests/src`
→ `Tests: 65, Assertions: 291, Errors: 7, Warnings: 1.`
(Green afterwards: `Tests: 65, Assertions: 328` — the 58 tests tickets 01 and 02 left, plus this
ticket's 7.)

### it reports every problem across every declared font, not only the first

`Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReportsEveryProblemAcrossEveryDeclaredFont`

```
1) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReportsEveryProblemAcrossEveryDeclaredFont
RuntimeException: neo_font_test_broken module is not installed after installing it.

/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:873
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:197
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:71
```

Run earlier against a state where the fixture existed but the check did not, which is the same
criterion failing one layer further in:

```
1) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReportsEveryProblemAcrossEveryDeclaredFont
Error: Call to undefined method Drupal\neo_font\FontPluginManager::checkDeclarations()

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:166
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:73
```

### it reads the declaration files rather than the cached definitions, so a dropped font is still reported

`Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReadsTheDeclarationFilesRatherThanTheCachedDefinitions`

```
2) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReadsTheDeclarationFilesRatherThanTheCachedDefinitions
RuntimeException: neo_font_test_broken module is not installed after installing it.

/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:873
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:197
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:103
```

And, with the fixture present and the check still missing:

```
1) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReadsTheDeclarationFilesRatherThanTheCachedDefinitions
Error: Call to undefined method Drupal\neo_font\FontPluginManager::checkDeclarations()

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:107
```

### it reports nothing when every declared font is sound

`Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReportsNothingWhenEveryDeclaredFontIsSound`

The one criterion that never installs the broken fixture, so its red is the missing check itself
either way:

```
3) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testReportsNothingWhenEveryDeclaredFontIsSound
Error: Call to undefined method Drupal\neo_font\FontPluginManager::checkDeclarations()

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:219
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:131
```

### it fails the build event when any problem is a refusal, naming the extension, the font key and the reason for each

`Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testFailsTheBuildOnRefusalNamingEveryExtensionFontAndReason`

```
5) Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testFailsTheBuildOnRefusalNamingEveryExtensionFontAndReason
PHPUnit\Framework\MockObject\MethodCannotBeConfiguredException: Trying to configure method "checkDeclarations" which cannot be configured because it does not exist, has not been specified, is final, or is static

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:170
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:46
```

The mock is built against `FontPluginManagerInterface`, so the interface not yet carrying the
check is what stops the test before the subscriber — which did not exist either — is ever
constructed.

### it lets the build event proceed when the only problems are reports

`Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testLetsTheBuildProceedWhenTheOnlyProblemsAreReports`

```
6) Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testLetsTheBuildProceedWhenTheOnlyProblemsAreReports
PHPUnit\Framework\MockObject\MethodCannotBeConfiguredException: Trying to configure method "checkDeclarations" which cannot be configured because it does not exist, has not been specified, is final, or is static

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:170
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:94
```

### it discovers the other fonts normally while a broken-declaration fixture is enabled

`Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testDiscoversTheOtherFontsNormallyWhileTheBrokenFixtureIsEnabled`

```
4) Drupal\Tests\neo_font\Kernel\FontDeclarationCheckTest::testDiscoversTheOtherFontsNormallyWhileTheBrokenFixtureIsEnabled
RuntimeException: neo_font_test_broken module is not installed after installing it.

/var/www/html/web/core/tests/Drupal/KernelTests/KernelTestBase.php:873
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:197
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php:160
```

Tickets 01 and 02 made the drop work; this criterion is the first thing that can prove it over a
real file full of refused declarations, which is exactly what the fixture this ticket adds is for.

### one further test, guarding a decision rather than a criterion

`Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testItRefusesAheadOfTheSubscribersThatEmit`

Not a criterion, but "a separate class, registered ahead of the emitting subscriber" is a decision
the plan makes twice and nothing else would catch. It dispatches both subscribers through a real
`EventDispatcher` and asserts the collection is untouched when the refusal fires.

```
7) Drupal\Tests\neo_font\Unit\NeoBuildDeclarationEventSubscriberTest::testItRefusesAheadOfTheSubscribersThatEmit
PHPUnit\Framework\MockObject\MethodCannotBeConfiguredException: Trying to configure method "checkDeclarations" which cannot be configured because it does not exist, has not been specified, is final, or is static

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:170
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php:130
```

### PHPStan at level 6

Run from the command line over the files this ticket adds or changes, without editing
`phpstan.neon`:

```
ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon --level=6 --no-progress \
  web/modules/contrib/neo_font/src/FontPluginManager.php \
  web/modules/contrib/neo_font/src/FontPluginManagerInterface.php \
  web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildDeclarationEventSubscriber.php \
  web/modules/contrib/neo_font/tests/src/Kernel/FontDeclarationCheckTest.php \
  web/modules/contrib/neo_font/tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php
```

Missing-type findings: **0**. The two `missingType.iterableValue` findings that were on
`FontPluginManagerInterface::getSupportedTypes()` and `getSettingTypes()` are annotated away in
this ticket, since it changes that file.

Three findings remain, none of them a missing type and none introduced here:

- `isset.property` on `FontPluginManager::$discovery`, inside `getDiscovery()` — untouched by this
  ticket. Making the `@var` nullable trades it for a `property.phpDocType` covariance finding
  against `PluginManagerBase`, so it is left alone.
- `function.alreadyNarrowedType` and `instanceof.alwaysTrue` on the kernel test's
  `assert($manager instanceof FontPluginManagerInterface)`. The identical pair is reported for
  `FontDiscoveryTest` at the same level, so this is the module's established way of narrowing a
  container fetch rather than anything new.

Also clean at the site's phpcs standard: `ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice
web/modules/contrib/neo_font/src web/modules/contrib/neo_font/tests/src` → no output.

## Implementation notes

- The `neo_build` dependency this ticket was to add to `neo_font.info.yml` was already declared on
  this branch, by commit `10e6384` ahead of ticket 01. Nothing to do; the line is there and names
  `neo_settings` alongside it.
- The broken fixture triggers the provider refusal by declaring `provider:` in its own YAML. Core's
  plugin YAML discovery adds the file's extension as the provider with `+`, so a declared one wins
  — the only way an installed extension can declare a font whose provider does not exist.
- Its `broken_missing_source` font declares two absent faces rather than one, so "every problem,
  not only the first" is checkable inside a single declaration as well as across the set.
- Verified against the live site as well: `checkDeclarations()` returns zero problems here, so
  prepare stays silent on this site exactly as the spec requires.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 03
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/FontPluginManager.php src/FontPluginManagerInterface.php src/EventSubscriber/NeoBuildDeclarationEventSubscriber.php tests/modules/neo_font_test_broken/neo_font_test_broken.info.yml tests/modules/neo_font_test_broken/neo_font_test_broken.neo.font.yml tests/src/Kernel/FontDeclarationCheckTest.php tests/src/Unit/NeoBuildDeclarationEventSubscriberTest.php
MESSAGE web/modules/contrib/neo_font: ✨ feat(font): refuse at prepare a declaration that cannot build a font
NOTES: Prepare now fails with one \InvalidArgumentException listing every unbuildable font declaration; the ticket's neo_build info.yml dependency was already landed by commit 10e6384, so only the check, the subscriber and the broken fixture were needed.
```

### Attempt 1 — verifier

```
VERIFIED 03: GATE lint: PASS · GATE unit: PASS — 6 criteria red-then-green over 7 tests, full suite 65/328 green, phpstan level 6 free of missing types · PRECOMMIT: ok
```
