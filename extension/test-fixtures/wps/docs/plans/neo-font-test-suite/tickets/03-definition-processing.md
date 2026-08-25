# 03 — Definition processing refuses and derives

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

Unit coverage of **definition processing** — everything it does before the local branch, and
everything the sibling `neo-font-selector-collision` plan does not already pin.

That plan's own ticket covers the new **selector–role collision** report and, beside it, the
existing refusal of a definition whose derived id equals a **font role** name. This ticket covers
the rest: the three refusals that come first, the three derivations that follow, and the branch that
returns a generic font before any local processing happens. Do not re-assert the id refusal or the
collision report here.

If a test class covering definition processing already exists from that plan, these criteria join
it; otherwise this ticket creates it.

The derivations are where the module's history has already cost something. The definition id is the
plugin id with underscores replaced by hyphens — the split between the two that a past bug fix had
to correct. The label falls back to the family when none is declared. The **font selector** falls
back to the definition id when none is declared, which is what makes a **selector–role collision**
reachable only from an explicitly written selector.

No container and no database. Definition processing is public and takes the definition by reference,
so it is called directly on a constructed manager; the class is `final`, so there is no test
subclass and none is needed. Its two constant lists reach the translation service, so the test
supplies a translation stub.

Follow the module's test conventions and run by path; the site's PHPUnit configuration declares no
suite for this module and is not edited.

## Acceptance criteria

- [x] it refuses a definition that declares no family
- [x] it refuses a definition that declares no font type
- [x] it refuses a definition whose font type is not one of the supported types
- [x] it derives the definition id from the plugin id by replacing underscores with hyphens
- [x] it falls back to the family when a definition declares no label
- [x] it falls back to the definition id when a definition declares no font selector
- [x] it returns a generic font without running local processing

## Red evidence

This plan changes no production code, so there is no implementation to precede these
tests: `processDefinition()` already satisfies every criterion. Each criterion's red was
reproduced instead by mutating the production line that criterion pins, running the test
against the mutation, and restoring `src/` immediately afterwards. `git diff HEAD` over
`src/` is empty; the mutation diffs below are recorded, not applied.

The criteria joined the existing `FontPluginManagerSelectorCollisionTest`, per this
ticket and the spec's Further Notes — the sibling `neo-font-selector-collision` plan
already opened a unit class over this same seam, and a second class constructing the same
manager would be two classes over one method. The file keeps its name so that plan's
ticket still points at a path that exists; its docblock is broadened to say what the class
now covers.

Run: `ddev phpunit web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php --filter=<test>`

### it refuses a definition that declares no family

`testRefusesDefinitionThatDeclaresNoFamily`

Mutation — `src/FontPluginManager.php`:

```diff
-    if (empty($definition['family'])) {
+    if (FALSE) {
       throw new PluginException(sprintf('Style font plugin property (%s) definition "family" is required.', $plugin_id));
     }
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testRefusesDefinitionThatDeclaresNoFamily
A font declaring no family is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:209
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:239

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 4 assertions)`.

### it refuses a definition that declares no font type

`testRefusesDefinitionThatDeclaresNoFontType`

Mutation — `src/FontPluginManager.php`:

```diff
-    if (empty($definition['type'])) {
+    if (FALSE) {
       throw new PluginException(sprintf('Style font plugin property (%s) definition "type" is required.', $plugin_id));
     }
```

The failure is the reason this criterion asserts the message and not the exception class:
with the guard off, the definition falls straight into the unsupported-type guard and is
still refused, just for the wrong reason.

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testRefusesDefinitionThatDeclaresNoFontType
A font declaring no font type is refused.
Failed asserting that 'Style font plugin property (brand_sans) definition "type" is not supported.' [ASCII](length: 75) contains "definition "type" is required" [ASCII](length: 29).

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:205
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:260

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

### it refuses a definition whose font type is not one of the supported types

`testRefusesFontTypeThatIsNotOneOfTheSupportedTypes`

Mutation — `src/FontPluginManager.php`:

```diff
-    if (!in_array($definition['type'], array_keys($this->getSupportedTypes()))) {
+    if (FALSE) {
       throw new PluginException(sprintf('Style font plugin property (%s) definition "type" is not supported.', $plugin_id));
     }
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testRefusesFontTypeThatIsNotOneOfTheSupportedTypes
A font declaring a type outside the supported list is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:209
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:289

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

### it derives the definition id from the plugin id by replacing underscores with hyphens

`testDerivesDefinitionIdFromPluginIdReplacingUnderscoresWithHyphens`

Mutation — `src/FontPluginManager.php`:

```diff
-    $definition['id'] = str_replace('_', '-', $plugin_id);
+    $definition['id'] = $plugin_id;
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDerivesDefinitionIdFromPluginIdReplacingUnderscoresWithHyphens
Every underscore becomes a hyphen.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'brand-sans-display'
+'brand_sans_display'

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:326

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

### it falls back to the family when a definition declares no label

`testFallsBackToFamilyWhenDefinitionDeclaresNoLabel`

Mutation — `src/FontPluginManager.php`:

```diff
-    $definition['label'] = $definition['label'] ?: (string) $definition['family'];
+    $definition['label'] = (string) $definition['label'];
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testFallsBackToFamilyWhenDefinitionDeclaresNoLabel
A font declaring no label is labelled by its family.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'Source Sans 3'
+''

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:367

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 4 assertions)`.

### it falls back to the definition id when a definition declares no font selector

`testFallsBackToDefinitionIdWhenDefinitionDeclaresNoFontSelector`

Mutation — `src/FontPluginManager.php`:

```diff
-    $definition['selector'] = $definition['selector'] ?: $definition['id'];
+    $definition['selector'] = $definition['selector'];
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testFallsBackToDefinitionIdWhenDefinitionDeclaresNoFontSelector
A font declaring no selector selects on its own id.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'brand-sans'
+''

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:394

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

### it returns a generic font without running local processing

`testReturnsGenericFontWithoutRunningLocalProcessing`

Deleting the generic guard outright does **not** turn this red, and that is worth recording:

```diff
-    // Skip generic font types.
-    if ($definition['type'] === 'generic') {
-      return;
-    }
-
     switch ($definition['type']) {
       case 'local':
```

```
OK (1 test, 8 assertions)
```

The guard is redundant with the switch below it, which carries no `generic` case — a
generic font would reach the end of the method untouched either way. So the mutation that
pins the criterion is the one that makes the generic branch do the thing the criterion
says it does not do:

```diff
     // Skip generic font types.
     if ($definition['type'] === 'generic') {
-      return;
+      $this->processDefinitionLocal($definition, (string) $plugin_id);
     }
```

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testReturnsGenericFontWithoutRunningLocalProcessing
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (system_sans) could not determine provider location.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:250
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:223
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:553

ERRORS!
Tests: 1, Assertions: 0, Errors: 1.
```

Restored, then green: `OK (1 test, 8 assertions)`.

The redundant guard is a characterisation finding, not something this plan fixes: per the
spec, a behaviour that looks wrong is recorded for the next scan of
`docs/improvements/neo_font.md` rather than repaired inside a plan whose value is that it
has no production diff. The test asserts the behaviour as it stands — a generic font comes
back with its faces untouched — which holds whichever of the two constructs is doing the
work.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 03
CHANGED web/modules/contrib/neo_font: tests/src/Unit/FontPluginManagerSelectorCollisionTest.php
MESSAGE web/modules/contrib/neo_font: ✅ test(neo_font): cover definition processing refusals and derivations
NOTES: Seven criteria joined the existing selector-collision unit class per the ticket; no production diff — and the generic-skip guard turns out to be dead code, redundant with the switch below it, recorded as a backlog finding rather than fixed.
```

### Attempt 1 — verifier

```
VERIFIED 03: GATE lint: PASS · GATE unit: PASS — 7 criteria, each observed red then green; reds reproduced by the verifier re-applying the recorded mutations, src/ restored clean after each; full neo_font suite 37/37 · PRECOMMIT: ok
```

Log: `.verify/03-1.log`
