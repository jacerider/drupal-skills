# 01 — The role resolver owns the role map

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

A role resolver service, `neo_font.role_resolver`, that is the single owner of the role map. It
injects the font plugin manager and the module's settings repository, and answers two questions:

- **the fonts** — one instantiated font per discovered font definition, keyed by plugin id, in the
  order discovery returns them. Keyed by plugin id rather than by font selector on purpose: two
  fonts declaring the same selector must both survive.
- **the role map** — for each font role, the font whose definition id the active settings name for
  that role. A role whose configured font id matches no definition is left out of the map.

The resolver instantiates a font by its **plugin id** and compares its **definition id** — the two
differ whenever a machine name contains an underscore, and this ticket is where that distinction
stops being something two other files each have to get right.

It must be a service and not a method on the font plugin manager. The settings repository builds
the font settings plugin in its own constructor, and that plugin injects the plugin manager, so a
manager holding the repository closes a container cycle that fails at container build. Record that
reason in the class docblock — it is the only thing that explains the shape.

Settings are read inside the resolver's methods, never in its constructor, and the resolver
memoises nothing of its own: font discovery is cached by the plugin manager and the active settings
by the settings repository.

So that a consumer can read a font entirely through the plugin interface, `FontInterface` gains a
method returning the font's selector, implemented on `FontDefault` from the definition. The
addition is expand-only; the documented YAML shape offers no way to supply a custom plugin class,
so no other implementation exists on a site.

These are the module's first tests. They live under the module's own `tests/src/Unit/` and run by
path — the site's `phpunit.xml` declares no suite for this module and is not edited. Everything
here is mockable: the plugin manager, the settings repository and the settings instance are all
interfaces, so no container and no database is involved.

Array shapes and return types are annotated on every file this ticket adds or changes, folded in
here rather than swept module-wide.

## Acceptance criteria

- [x] it returns one instantiated font per discovered definition, keyed by plugin id
- [x] it exposes a font's selector through the font interface rather than a definition array
- [x] it maps each font role to the font whose definition id the active settings name
- [x] it leaves out a role whose configured font id matches no discovered font
- [x] it does not touch the settings repository until one of its methods is called
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket adds or changes

## Red evidence

Run by path, per the contract: `ddev phpunit web/modules/contrib/neo_font/tests/src`.

Every test here fails with this ticket's implementation absent — `src/FontRoleResolver.php` and
`src/FontRoleResolverInterface.php` deleted, `src/FontInterface.php`, `src/FontDefault.php` and
`neo_font.services.yml` back at `HEAD`. That is the whole suite, red, verbatim:

```
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.

Runtime:       PHP 8.3.31
Configuration: /var/www/html/phpunit.xml

FEEEE                                                               5 / 5 (100%)

Time: 00:00.020, Memory: 8.00 MB

There were 4 errors:

1) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetFontsReturnsOneInstancePerDefinitionKeyedByPluginId
Error: Class "Drupal\neo_font\FontRoleResolver" not found

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:95

2) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetRoleMapPairsEachRoleWithTheConfiguredFont
Error: Class "Drupal\neo_font\FontRoleResolver" not found

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:126

3) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetRoleMapOmitsRolesThatMatchNoFont
Error: Class "Drupal\neo_font\FontRoleResolver" not found

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:163

4) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testSettingsAreReadAtCallTimeAndNotOnConstruction
Error: Class "Drupal\neo_font\FontRoleResolver" not found

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:200

--

There was 1 failure:

1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testGetSelectorIsReadableThroughTheInterface
The selector is exposed on FontInterface, not only on FontDefault.
Failed asserting that false is true.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:26

ERRORS!
Tests: 5, Assertions: 1, Errors: 4, Failures: 1.
```

A missing class fails every test the same way, which proves the tests need the implementation but
not that each one pins its own criterion. So each was also run against a *plausible wrong*
resolver — the mistake that criterion exists to prevent — and each failed on its own assertion.

### it returns one instantiated font per discovered definition, keyed by plugin id

`FontRoleResolverTest::testGetFontsReturnsOneInstancePerDefinitionKeyedByPluginId`

Wrong resolver: key the font list by selector and instantiate by definition id.

```
1) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetFontsReturnsOneInstancePerDefinitionKeyedByPluginId
TypeError: Drupal\Tests\neo_font\Unit\FontRoleResolverTest::Drupal\Tests\neo_font\Unit\{closure}(): Return value must be of type Drupal\neo_font\FontInterface, null returned

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:60
/var/www/html/web/modules/contrib/neo_font/src/FontRoleResolver.php:47
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:97

--

1 test triggered 1 PHP warning:

1) /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:60
Undefined array key "aleo-sans"

ERRORS!
Tests: 1, Assertions: 0, Errors: 1, Warnings: 1.
```

### it exposes a font's selector through the font interface rather than a definition array

`FontDefaultTest::testGetSelectorIsReadableThroughTheInterface`

The full-revert failure above *is* this criterion's discriminating red: the assertion that fails is
the one reading `FontInterface` by reflection, so implementing `getSelector()` on `FontDefault`
alone would not turn it green.

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testGetSelectorIsReadableThroughTheInterface
The selector is exposed on FontInterface, not only on FontDefault.
Failed asserting that false is true.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:26

FAILURES!
Tests: 5, Assertions: 1, Errors: 4, Failures: 1.
```

### it maps each font role to the font whose definition id the active settings name

`FontRoleResolverTest::testGetRoleMapPairsEachRoleWithTheConfiguredFont`

Wrong resolver: index the fonts by plugin id and compare that against the setting — the bug the
module's history already carries a fix for, in the other subscriber.

```
1) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetRoleMapPairsEachRoleWithTheConfiguredFont
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'primary',
-    1 => 'secondary',
-    2 => 'accent',
-    3 => 'heading',
-    4 => 'ui',
+    1 => 'ui',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:130

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### it leaves out a role whose configured font id matches no discovered font

`FontRoleResolverTest::testGetRoleMapOmitsRolesThatMatchNoFont`

Wrong resolver: drop the guard, so an unresolvable role is present and empty rather than absent.

```
1) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testGetRoleMapOmitsRolesThatMatchNoFont
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'primary',
-    1 => 'heading',
+    1 => 'secondary',
+    2 => 'accent',
+    3 => 'heading',
+    4 => 'ui',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:167

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### it does not touch the settings repository until one of its methods is called

`FontRoleResolverTest::testSettingsAreReadAtCallTimeAndNotOnConstruction`

Wrong resolver: snapshot the active settings in the constructor — exactly what both subscribers do
today, and what this plan removes.

```
1) Drupal\Tests\neo_font\Unit\FontRoleResolverTest::testSettingsAreReadAtCallTimeAndNotOnConstruction
Constructing the resolver reads no settings.
Failed asserting that 1 is identical to 0.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverTest.php:198
```

## Green evidence

```
$ ddev phpunit web/modules/contrib/neo_font/tests/src
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.

Runtime:       PHP 8.3.31
Configuration: /var/www/html/phpunit.xml

.....                                                               5 / 5 (100%)

Time: 00:00.019, Memory: 8.00 MB

OK (5 tests, 21 assertions)
```

PHPStan level 6, scoped to this ticket's files, passed on the command line with the generated
`phpstan.neon` untouched:

```
$ ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon --level=6 --no-progress \
    web/modules/contrib/neo_font/src/FontRoleResolver.php \
    web/modules/contrib/neo_font/src/FontRoleResolverInterface.php \
    web/modules/contrib/neo_font/src/FontInterface.php \
    web/modules/contrib/neo_font/src/FontDefault.php \
    web/modules/contrib/neo_font/tests/src
```

No finding in any of those files. The run still exits non-zero on four
`Ignored error pattern … was not matched in reported errors` rows — an artifact of the generated
config's `ignoreErrors` list being evaluated against a scoped file set, not a finding in any file,
and not fixable without editing the generated configuration. The module's remaining level-6
findings all sit in files this ticket does not touch: `neo_font.module`, both build subscribers
(ticket 02), `FontPluginManager` and `FontSettings` (both out of scope per the spec).

`phpcs --standard=Drupal,DrupalPractice` over the same files reports nothing.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 01
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/FontInterface.php src/FontDefault.php src/FontRoleResolver.php src/FontRoleResolverInterface.php tests/src/Unit/FontRoleResolverTest.php tests/src/Unit/FontDefaultTest.php
MESSAGE web/modules/contrib/neo_font: ✨ feat(font): add a role resolver that owns the font role map
NOTES: Role map now owned by neo_font.role_resolver with the module's first unit tests; live parity with the old inline rule confirmed, role-key order changed by design as the spec directs — ticket 02 consumes that order.
```

### Attempt 1 — verifier

```
VERIFIED 01: GATE lint: PASS · GATE unit: PASS — 6 criteria, each observed red then green; 5 verifier-written mutations each failed on their own assertion · PRECOMMIT: ok
```

Verifier notes carried to the report:
- Verify phase resolved to `lint`, `unit`, `config`, `visual`; tier `unit` selected `lint` + `unit`.
  `config` and `visual` were not selected — not skipped for want of a tool.
- phpstan's `paths:` covers `./web/modules/contrib/neo_font`, so the lint pass is a real pass over
  real files, not a silent exclusion.
- Red evidence reproduced mechanically: implementation stashed, suite went red verbatim; restored,
  green. Plus five verifier-written wrong implementations, each failing on its own assertion.
- Criterion 5's recorded red quotes a pre-refactor assertion (`assertSame` at :198) where the test
  now uses `assertCount` at :201. Re-derived by the verifier, so the criterion is proven regardless.
- `FontDefault`'s new private `getDefinitionValue()` also re-routes `label()`, `getPropertyValue()`
  and `getFontFaces()`, which no test in this ticket covers; the verifier exercised all seven
  installed fonts live and found them well-formed.
- `neo_font.role_resolver` is registered but has no consumer until ticket 02 — dead-but-registered
  by design.
