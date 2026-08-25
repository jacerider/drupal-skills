# 04 — The font plugin's stack, faces and preview

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

Unit coverage of the three things a font plugin does with its own definition: build the **font
stack**, merge its **font faces**, and render the admin preview.

The plugin is constructed directly from a definition array — no container, no database, no
discovery. Nothing here depends on either sibling `neo_font` plan.

**The font stack** is the quoted family followed by the generic's fallback stack. A family may carry
a colon-separated suffix, and only the part before the colon belongs in the stack; a missing family
or a missing generic drops its half rather than emitting an empty entry.

**Face merging** is the part with a shipped bug in its history. Faces are merged on a five-part key
— family, weight, style, display and unicode range — and faces agreeing on all five become one rule
whose sources are concatenated. `display` reads the face's `display` key, falls back to a legacy
`swap` key as an alias, and falls back to `swap` as a value when neither is declared; ignoring the
`display` key is exactly the regression a past fix had to correct, so it gets its own criterion.
Properties that end up empty are dropped from the rule rather than emitted blank.

Two behaviours are **characterised, not fixed**. The three override properties — ascent, descent and
line-gap — sit outside the merge key, so two faces differing only in an override merge and the first
one's overrides win. Assert what happens today; if it is wrong, it is a backlog candidate, not an
edit in this ticket.

**The preview** is the only place a **font selector** reaches an admin-facing render array. One
criterion: the preview carries the font's selector in the class that applies it.

Follow the module's test conventions and run by path; the site's PHPUnit configuration declares no
suite for this module and is not edited.

## Acceptance criteria

- [x] it builds a font stack from the quoted family followed by the generic's fallback stack
- [x] it takes only the part of a family before a colon into the stack
- [x] it merges faces agreeing on family, weight, style, display and unicode range into one rule
      with both sources
- [x] it reads a face's display key, falling back to the legacy swap key and then to swap
- [x] it drops properties that resolve to empty from a face rule
- [x] it merges two faces that differ only in an override property, keeping the first one's
      overrides
- [x] it renders a preview carrying the font's selector in the applying class


## Red evidence

This plan changes no production code, so there is no implementation to precede these tests:
`FontDefault` already satisfies every criterion. Each criterion's red was reproduced instead by
mutating the production line that criterion pins, running the test against the mutation, and
restoring `src/` immediately afterwards. `git diff HEAD` over `src/` is empty; the mutation diffs
below are recorded, not applied.

The criteria joined the existing `FontDefaultTest`, which the sibling `neo-font-role-resolver` plan
opened over this same class for `getSelector()`. A second unit class constructing the same plugin
would be two classes over one seam; the file keeps its name so that plan's ticket still points at a
path that exists, and its docblock is broadened to say what the class now covers.

Every failure below was captured against the final state of the test file, so the line numbers are
the ones a verifier re-applying these mutations will see.

Run: `ddev phpunit web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php --filter=<test>`

### it builds a font stack from the quoted family followed by the generic's fallback stack

`testBuildsFontStackFromQuotedFamilyThenGenericFallbackStack`

Mutation — `src/FontDefault.php`:

```diff
     if (!empty($family)) {
       [$name] = explode(':', $family);
-      $values[] = "'" . $name . "'";
+      $values[] = $name;
     }
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testBuildsFontStackFromQuotedFamilyThenGenericFallbackStack
The stack is the quoted family followed by the generic fallback stack.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-''Aleo Sans', ui-sans-serif, system-ui, sans-serif'
+'Aleo Sans, ui-sans-serif, system-ui, sans-serif'

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:104

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 4 assertions)`.

### it takes only the part of a family before a colon into the stack

`testTakesOnlyTheFamilyPartBeforeTheColonIntoTheStack`

Mutation — `src/FontDefault.php`:

```diff
     if (!empty($family)) {
-      [$name] = explode(':', $family);
+      $name = $family;
       $values[] = "'" . $name . "'";
     }
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testTakesOnlyTheFamilyPartBeforeTheColonIntoTheStack
Only the family name before the colon reaches the stack.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-''Inter', ui-sans-serif, system-ui, sans-serif'
+''Inter:ital,opsz,wght@0,14..32,100..900;1,14..32,100..900', ui-sans-serif, system-ui, sans-serif'

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:143

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 4 assertions)`.

### it merges faces agreeing on family, weight, style, display and unicode range into one rule with both sources

`testMergesFacesAgreeingOnAllFiveKeyPartsIntoOneRuleWithBothSources`

Mutation — `src/FontDefault.php`:

```diff
       $key = $family . '-' . $weight . '-' . $style . '-' . $display . '-' . $range;
-      if (isset($faces[$key])) {
+      if (FALSE) {
         $faces[$key]['src'] .= ",\nurl('" . $face['src'] . "')" . ($face['format'] ?? '' ? " format('" . $face['format'] . "')" : '');
         continue;
```

Worth recording what this mutation does *not* break: the rule count stays 1, because the second
face simply overwrites the first at the same key. The merge's observable product is the
concatenated source, which is what the assertion pins.

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testMergesFacesAgreeingOnAllFiveKeyPartsIntoOneRuleWithBothSources
The merged rule carries both sources, in declaration order.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'url('/fonts/aleo-latin.woff2') format('woff2'),
-url('/fonts/aleo-latin.woff') format('woff')'
+'url('/fonts/aleo-latin.woff') format('woff')'

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:181

FAILURES!
Tests: 1, Assertions: 3, Failures: 1.
```

Restored, then green: `OK (1 test, 7 assertions)`.

### it reads a face's display key, falling back to the legacy swap key and then to swap

`testReadsDisplayKeyFallingBackToLegacySwapKeyThenToSwap`

Mutation — `src/FontDefault.php`. This is the shipped regression itself, re-applied: the display
key ignored in favour of the legacy alias.

```diff
-      $display = (string) ($face['display'] ?? $face['swap'] ?? 'swap');
+      $display = (string) ($face['swap'] ?? 'swap');
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testReadsDisplayKeyFallingBackToLegacySwapKeyThenToSwap
A face's display key is what font-display is emitted from.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'block'
+'swap'

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:207

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 4 assertions)`.

### it drops properties that resolve to empty from a face rule

`testDropsPropertiesThatResolveToEmptyFromTheFaceRule`

Mutation — `src/FontDefault.php`:

```diff
-      $faces[$key] = array_filter([
+      $faces[$key] = ([
         'font-family' => "'" . $family . "'",
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testDropsPropertiesThatResolveToEmptyFromTheFaceRule
Only the properties that resolved to something are emitted.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'font-family',
     1 => 'src',
-    2 => 'font-display',
+    2 => 'font-weight',
+    3 => 'font-style',
+    4 => 'font-display',
+    5 => 'ascent-override',
+    6 => 'descent-override',
+    7 => 'line-gap-override',
+    8 => 'unicode-range',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:245

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 8 assertions)`.

### it merges two faces that differ only in an override property, keeping the first one's overrides

`testMergesFacesDifferingOnlyInAnOverrideKeepingTheFirstsOverrides`

Characterised, not fixed. The mutation is therefore the *repair* — putting an override into the
merge key — which is what a future fix would do, and which this test would then have to be changed
on purpose to accept.

Mutation — `src/FontDefault.php`:

```diff
-      $key = $family . '-' . $weight . '-' . $style . '-' . $display . '-' . $range;
+      $key = $family . '-' . $weight . '-' . $style . '-' . $display . '-' . $range . '-' . $ascentOverride;
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testMergesFacesDifferingOnlyInAnOverrideKeepingTheFirstsOverrides
The overrides sit outside the merge key, so faces differing only there merge.
Failed asserting that actual size 2 matches expected size 1.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:310

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

### it renders a preview carrying the font's selector in the applying class

`testRendersPreviewCarryingTheSelectorInTheApplyingClass`

Mutation — `src/FontDefault.php`:

```diff
       '#attributes' => [
-        'class' => ['block text-3xl font-' . $this->getSelector()],
+        'class' => ['block text-3xl'],
       ],
```

```
1) Drupal\Tests\neo_font\Unit\FontDefaultTest::testRendersPreviewCarryingTheSelectorInTheApplyingClass
The preview applies the font through the font-{selector} utility.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    0 => 'block text-3xl font-aleo',
+    0 => 'block text-3xl',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDefaultTest.php:343

FAILURES!
Tests: 1, Assertions: 2, Failures: 1.
```

Restored, then green: `OK (1 test, 5 assertions)`.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 04
CHANGED web/modules/contrib/neo_font: tests/src/Unit/FontDefaultTest.php
MESSAGE web/modules/contrib/neo_font: ✅ test(font): cover the font stack, face merging and the admin preview
NOTES: Seven criteria joined the existing FontDefaultTest per the spec's one-class-per-seam rule; no production diff — and disabling the face-merge branch leaves the rule count at 1, so the concatenated src is the merge's only observable product.
```

### Attempt 1 — verifier

```
VERIFIED 04
GATE lint: PASS — phpcs and phpstan clean on tests/src/Unit/FontDefaultTest.php; neo_font is in
  phpstan.neon's paths, so the pass is over a real file rather than an unanalysed one.
GATE unit: PASS — 7 criteria, each observed red then green.
```

All seven acceptance criteria were proven and stay ticked; none was left unverified.

Because the ticket changes no production code, the gate's revert-the-implementation step was
satisfied by re-applying each recorded mutation to `src/FontDefault.php` independently, running
that criterion's test against it, and restoring `src/` before the next one. All seven reds
returned **exactly as recorded** — same assertion message, same assertion count, same test-file
line number (104, 143, 181, 207, 245, 310, 343). `git status` over `src/` was confirmed empty
after every restore.

Green after restore: the whole module suite, `ddev phpunit web/modules/contrib/neo_font/tests`
— `OK (44 tests, 182 assertions)`. `FontDefaultTest` alone is `OK (8 tests, 39 assertions)`:
the seven new criteria plus the sibling plan's `testGetSelectorIsReadableThroughTheInterface`,
which the diff leaves untouched. The only deletions in the diff are three docblock prose lines,
replaced by the broadened class docblock the ticket describes. `phpunit.xml` is unchanged.

```
VERIFIED 04: GATE lint: PASS · GATE unit: PASS — 7 criteria, each observed red then green via re-applied mutations, module suite 44/44 green · PRECOMMIT: ok
```

Log: `.verify/04-1.log`
