# 01 — Discovery reports a selector that claims a role name

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The font plugin manager already refuses a font definition whose derived id equals a font role name.
It applies no such check to the font selector, even though the selector is the half of a definition
that reaches CSS and shares its keyspace with the roles. Give it one.

Where: in the manager's definition processing, immediately beside the existing id guard and after
the selector has been derived. That is the only place holding both the derived selector and the role
list, and putting the two checks side by side is the point.

What it does: reports a **selector–role collision** as a logged warning, naming the font, its
selector, and the role name the selector collides with, and telling the author to rename the
selector. The manager gains a `neo_font` logger channel as an injected dependency — not a
`\Drupal::logger()` call, which the site's Standards axis treats as a finding. Definition processing
runs during discovery and discovery is cached, so the warning is emitted on a cache rebuild rather
than on every request.

What it must not do:

- It must not refuse. The definition is still returned, still instantiated, and still emitted
  exactly as today. This check becomes a refusal in a **later release**, never in the same working
  tree as the report — a site that already declares a colliding selector has to get one released
  version that warns before any version that fails.
- It must not say which of the two entries wins the collision. That is what the
  `neo-font-role-resolver` plan turns from an accident of label sort order into a guarantee, and this
  message has to stay true either side of it.
- It must not touch the existing id guard, the role list, or anything the build emits.

The collision is narrower than it looks, and the tests should pin that down: a definition that
declares no selector takes its id as its selector, and an id equal to a role name is already refused
before the selector is consulted — so only an explicitly declared selector can ever collide.

These tests live in the module's own unit test directory and run by path; the site's PHPUnit
configuration declares no suite for this module and is not edited. Everything needed is mockable —
the module handler, theme handler, file system, file URL generator, cache backend and logger channel
are all interfaces — so no container and no database is involved. If `neo-font-role-resolver` landed
first, these join the suite it created.

Array shapes and return types are annotated on the files this ticket changes, folded in here rather
than swept module-wide.

## Acceptance criteria

- [x] it warns when a font definition declares a selector equal to a font role name
- [x] it names the font, the selector and the colliding role in the warning
- [x] it does not warn for a font whose selector matches no role name
- [x] it still returns the colliding definition from processing, unchanged and unrefused
- [x] it still refuses a definition whose derived id equals a role name, so a defaulted selector can
      never reach the new check
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket adds or changes

## Red evidence

Tests: `web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php`,
run with `ddev phpunit web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php --filter <test>`
against the tree **before** the check existed.

### 1 — it warns when a font definition declares a selector equal to a font role name

`FontPluginManagerSelectorCollisionTest::testDeclaredSelectorMatchingRoleNameIsReported`

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDeclaredSelectorMatchingRoleNameIsReported
Processing a font whose selector claims the "ui" role logs exactly one message.
Failed asserting that actual size 0 matches expected size 1.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:153

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### 2 — it names the font, the selector and the colliding role in the warning

`FontPluginManagerSelectorCollisionTest::testTheReportNamesTheFontSelectorAndRole`

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testTheReportNamesTheFontSelectorAndRole
Failed asserting that actual size 0 matches expected size 1.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:173

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### 3 — it does not warn for a font whose selector matches no role name

`FontPluginManagerSelectorCollisionTest::testSelectorMatchingNoRoleNameIsNotReported`

Green before the implementation, and stated so honestly rather than manufactured red: this
criterion pins the **absence** of a report, so nothing about it can fail on a tree that never
reports at all. Its value is as a regression pin — a red here after the change would mean the new
check fires on a selector that collides with nothing.

```
.                                                                   1 / 1 (100%)

OK (1 test, 3 assertions)
```

### 4 — it still returns the colliding definition from processing, unchanged and unrefused

`FontPluginManagerSelectorCollisionTest::testTheCollidingDefinitionIsReportedNotRefused`

Red because "unrefused" is only meaningful alongside the report: the test asserts the collision is
reported **and** that processing still returns the definition byte-for-byte as it does today.

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testTheCollidingDefinitionIsReportedNotRefused
The collision is reported.
Failed asserting that actual size 0 matches expected size 1.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:224

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### 5 — it still refuses a definition whose derived id equals a role name

`FontPluginManagerSelectorCollisionTest::testDefinitionWhoseIdIsRoleNameIsStillRefused`

Green before the implementation, for the same honest reason as criterion 3: the id guard is
existing behaviour this ticket must not disturb, and the "so a defaulted selector never reaches the
new check" half asserts that nothing was reported — which is trivially true when nothing reports.
It is a regression pin on the guard and on the order of the two checks.

```
.                                                                   1 / 1 (100%)

OK (1 test, 2 assertions)
```

### 6 — PHPStan level 6 reports no missing-type findings in the changed files

`ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon --level=6 web/modules/contrib/neo_font/src/FontPluginManager.php`
before the change reported 13 errors, 11 of them `missingType.*`:

```
  75     Property Drupal\neo_font\FontPluginManager::$defaults type has no value type specified in iterable type array.
  110    Property Drupal\neo_font\FontPluginManager::$discovery (Drupal\Core\Plugin\Discovery\YamlDiscovery) in isset() is not nullable.
  121    Method Drupal\neo_font\FontPluginManager::providerExists() has parameter $provider with no type specified.
  128    Method Drupal\neo_font\FontPluginManager::findDefinitions() return type has no value type specified in iterable type array.
  132    Variable $file_system in PHPDoc tag @var does not match assigned variable $definitions.
  147    Method Drupal\neo_font\FontPluginManager::processDefinition() has no return type specified.
  147    Method Drupal\neo_font\FontPluginManager::processDefinition() has parameter $definition with no type specified.
  147    Method Drupal\neo_font\FontPluginManager::processDefinition() has parameter $plugin_id with no type specified.
  185    Method Drupal\neo_font\FontPluginManager::processDefinitionLocal() has no return type specified.
  185    Method Drupal\neo_font\FontPluginManager::processDefinitionLocal() has parameter $definition with no type specified.
  185    Method Drupal\neo_font\FontPluginManager::processDefinitionLocal() has parameter $plugin_id with no type specified.
  236    Method Drupal\neo_font\FontPluginManager::getSupportedTypes() return type has no value type specified in iterable type array.
  247    Method Drupal\neo_font\FontPluginManager::getSettingTypes() return type has no value type specified in iterable type array.

 [ERROR] Found 13 errors
```

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 01
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/FontPluginManager.php tests/src/Unit/FontPluginManagerSelectorCollisionTest.php
MESSAGE web/modules/contrib/neo_font: ✨ feat(font): report a font selector that claims a font role's name
NOTES: neo_font now warns on a selector–role collision via an injected logger channel without refusing; interface-level return annotations in FontPluginManagerInterface were deliberately left for a later sweep, and the site repo has no tracked change because `docs/` is gitignored there.
```

### Attempt 1 — verifier

```
VERIFIED 01: GATE lint: PASS · GATE unit: PASS — 3 requirements red→green, 2 stated regression pins, neo_font suite 19/19 green; lint's only phpcs warning is pre-existing and phpstan level 6 leaves no missing-type findings · PRECOMMIT: ok
```
