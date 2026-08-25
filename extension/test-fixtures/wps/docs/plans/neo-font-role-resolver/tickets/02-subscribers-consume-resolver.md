# 02 — Both build subscribers consume the resolver

**Blocked by:** 01 (The role resolver owns the role map)
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

Both `neo_font` build subscribers become consumers of the role resolver. Each injects the resolver
and nothing else — no font plugin manager, no settings repository — and each loses the eager
settings read in its constructor along with the property holding it. Their service definitions
change to match.

Each subscriber iterates the resolver's font list once to emit its per-font form, then iterates the
role map to emit its per-role form:

- the **build-event** subscriber writes one font-family entry per font under that font's selector,
  then one `var(--font-{role}-family)` entry per resolved role, and hands the whole theme fragment
  to the collection in a single call, as it does today;
- the **inline-event** subscriber writes a `font-family` declaration per font under
  `.font-{selector}`, a `--font-{role}-family` value per resolved role, and one `@font-face` entry
  per face of every font. It keeps adding the settings config cache tag to the event.

Every per-font entry is written before any per-role entry, where today the two are interleaved.
Order is observable only when a font's selector equals a role name, and writing roles last makes
the role token win — the outcome the admin setting exists to produce. Do not add a guard for that
collision here; it belongs to a separate, unplanned candidate.

Nothing a site sees changes: the same `font-{selector}` utilities, the same `font-{role}` tokens,
the same `--font-{role}-family` variables and the same `@font-face` rules come out the other side.
The unit tests are what make that claim checkable — they assert the emitted payloads themselves,
the Tailwind theme fragment on one side and the event's CSS data on the other, against a mocked
resolver. Both events are constructible without a container.

Finish by running a production asset build and confirming the `font-*` utilities still resolve;
that is the run's build gate, not a ticket of its own.

Array shapes and return types are annotated on both subscribers, folded in here.

## Acceptance criteria

- [x] the build subscriber adds one font-family entry per font, keyed by the font's selector
- [x] the build subscriber adds a role token entry for every resolved role, after the per-font
      entries
- [x] the inline subscriber emits a font-family declaration per font under its selector class
- [x] the inline subscriber emits a role family variable for every resolved role, and an
      `@font-face` entry per face of every font
- [x] neither subscriber injects the font plugin manager or the settings repository, and neither
      reads settings in its constructor
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket changes

## Red evidence

Run by path, per the contract: `ddev phpunit web/modules/contrib/neo_font/tests/src`.

Every test this ticket adds fails with its implementation absent — both subscribers and
`neo_font.services.yml` back at `HEAD` (that is, at ticket 01's commit `47f5b8f`, where the
resolver exists but nothing consumes it). Ticket 01's five tests stay green throughout, which is
what the leading `.....` is. The nine new tests, red, verbatim:

```
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.

Runtime:       PHP 8.3.31
Configuration: /var/www/html/phpunit.xml

.....EEEEFEEEF                                                    14 / 14 (100%)

Time: 00:00.036, Memory: 8.00 MB

There were 7 errors:

1) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testEachFontAddsOneFontFamilyEntryKeyedByItsSelector
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php on line 49

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:49
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:76

2) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testEveryResolvedRoleAddsItsTokenAfterThePerFontEntries
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php on line 49

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:49
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:95

3) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testAnUnresolvedRoleAddsNoToken
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php on line 49

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:49
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:116

4) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testRoleTokensWinOverMatchingFontSelectors
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php on line 49

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:49
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:136

5) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testEachFontDeclaresItsFamilyUnderItsSelectorClass
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildInlineEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php on line 72

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildInlineEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:72
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:127

6) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testEveryRoleSetsItsVariableAndEveryFaceIsEmitted
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildInlineEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php on line 72

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildInlineEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:72
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:142

7) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testAnUnresolvedRoleSetsNoVariable
TypeError: Drupal\neo_font\EventSubscriber\NeoBuildInlineEventSubscriber::__construct(): Argument #1 ($pluginManagerNeoFont) must be of type Drupal\neo_font\FontPluginManager, MockObject_FontRoleResolverInterface_29232669 given, called in /var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php on line 72

/var/www/html/web/modules/contrib/neo_font/src/EventSubscriber/NeoBuildInlineEventSubscriber.php:29
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:72
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:165

--

There were 2 failures:

1) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing
Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber injects the role resolver and nothing else.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    0 => 'Drupal\neo_font\FontRoleResolverInterface',
+    0 => 'Drupal\neo_font\FontPluginManager',
+    1 => 'Drupal\neo_settings\SettingsRepositoryInterface',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverMockTrait.php:92
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:148

2) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing
Drupal\neo_font\EventSubscriber\NeoBuildInlineEventSubscriber injects the role resolver and nothing else.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    0 => 'Drupal\neo_font\FontRoleResolverInterface',
+    0 => 'Drupal\neo_font\FontPluginManager',
+    1 => 'Drupal\neo_settings\SettingsRepositoryInterface',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverMockTrait.php:92
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:174

ERRORS!
Tests: 14, Assertions: 25, Errors: 7, Failures: 2.
```

A constructor that will not accept the resolver fails seven of those the same way, which proves the
tests need this ticket's implementation but not that each one pins its own criterion. So each was
also run against a *plausible wrong* subscriber — the mistake that criterion exists to prevent —
and each failed on its own assertion.

### the build subscriber adds one font-family entry per font, keyed by the font's selector

`NeoBuildEventSubscriberTest::testEachFontAddsOneFontFamilyEntryKeyedByItsSelector`

Wrong subscriber: key the entry by the resolver's own key, the plugin id, instead of asking the
font for its selector — the reach-into-the-wrong-identifier mistake the resolver exists to end.

```
1) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testEachFontAddsOneFontFamilyEntryKeyedByItsSelector
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    'aleo' => Array &1 [
+    'aleo_sans' => Array &1 [
         0 => ''Aleo Sans'',
         1 => 'sans-serif',
     ],
@@ @@
         0 => ''Inter'',
         1 => 'sans-serif',
     ],
-    'zed-mono' => Array &3 [
+    'zed_mono' => Array &3 [
         0 => ''Zed Mono'',
         1 => 'monospace',
     ],
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:72

FAILURES!
Tests: 1, Assertions: 3, Failures: 1.
```

### the build subscriber adds a role token entry for every resolved role, after the per-font entries

`NeoBuildEventSubscriberTest::testEveryResolvedRoleAddsItsTokenAfterThePerFontEntries`
`NeoBuildEventSubscriberTest::testRoleTokensWinOverMatchingFontSelectors`

Wrong subscriber: keep today's interleaving — write each font's role tokens inside the font loop.
Both halves of the criterion go red: the key order, and the collision the order decides.

```
1) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testEveryResolvedRoleAddsItsTokenAfterThePerFontEntries
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'aleo',
-    1 => 'inter',
-    2 => 'zed-mono',
+    1 => 'heading',
+    2 => 'inter',
     3 => 'primary',
-    4 => 'heading',
+    4 => 'zed-mono',
     5 => 'ui',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:98

2) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testRoleTokensWinOverMatchingFontSelectors
Failed asserting that Array &0 [
    0 => ''Roboto'',
    1 => 'sans-serif',
] is identical to 'var(--font-ui-family)'.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:136

FAILURES!
Tests: 2, Assertions: 6, Failures: 2.
```

### the inline subscriber emits a font-family declaration per font under its selector class

`NeoBuildInlineEventSubscriberTest::testEachFontDeclaresItsFamilyUnderItsSelectorClass`

Wrong subscriber: build the class from the plugin id. Every font in this fixture has a plugin id
that differs from its selector, so the utility class lands on the wrong name every time.

```
1) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testEachFontDeclaresItsFamilyUnderItsSelectorClass
Failed asserting that null is identical to Array &0 [
    'font-family' => ''Inter', sans-serif',
].

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:129

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### the inline subscriber emits a role family variable for every resolved role, and an `@font-face` entry per face of every font

`NeoBuildInlineEventSubscriberTest::testEveryRoleSetsItsVariableAndEveryFaceIsEmitted`

Two wrong subscribers, one per half of the criterion.

Faces from the role map rather than the font list, so a font serving no role silently stops
shipping its `@font-face` rules:

```
1) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testEveryRoleSetsItsVariableAndEveryFaceIsEmitted
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
         'font-style' => 'normal',
         'font-display' => 'swap',
     ],
-    'url('/fonts/Zed/ZedMono-regular.woff2') format('woff2')' => Array &4 [
-        'font-family' => ''Zed Mono'',
-        'src' => 'url('/fonts/Zed/ZedMono-regular.woff2') format('woff2')',
-        'font-weight' => '400',
-        'font-style' => 'normal',
-        'font-display' => 'swap',
-    ],
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:156

FAILURES!
Tests: 1, Assertions: 2, Failures: 1.
```

The variable named after the font's selector rather than the role it serves, which is the same
confusion in the variable the build subscriber's token points at:

```
1) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testEveryRoleSetsItsVariableAndEveryFaceIsEmitted
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
-    '--font-primary-family' => ''Inter', sans-serif',
-    '--font-heading-family' => ''Aleo Sans', serif',
+    '--font-inter-family' => ''Inter', sans-serif',
+    '--font-aleo-family' => ''Aleo Sans', serif',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:145

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

### neither subscriber injects the font plugin manager or the settings repository, and neither reads settings in its constructor

`NeoBuildEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing`
`NeoBuildInlineEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing`

Wrong subscriber: gain the resolver but keep the plugin manager and the settings repository, and
keep snapshotting the active settings in the constructor. Every emitted payload is still correct,
so only this criterion's assertion catches it — which is the point of asserting the shape of the
dependency rather than only the output.

```
1) Drupal\Tests\neo_font\Unit\NeoBuildEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing
Drupal\neo_font\EventSubscriber\NeoBuildEventSubscriber injects the role resolver and nothing else.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'Drupal\neo_font\FontRoleResolverInterface',
+    1 => 'Drupal\neo_font\FontPluginManager',
+    2 => 'Drupal\neo_settings\SettingsRepositoryInterface',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverMockTrait.php:92
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildEventSubscriberTest.php:148

2) Drupal\Tests\neo_font\Unit\NeoBuildInlineEventSubscriberTest::testTheConstructorTakesTheResolverAloneAndReadsNothing
Drupal\neo_font\EventSubscriber\NeoBuildInlineEventSubscriber injects the role resolver and nothing else.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
 Array &0 [
     0 => 'Drupal\neo_font\FontRoleResolverInterface',
+    1 => 'Drupal\neo_font\FontPluginManager',
+    2 => 'Drupal\neo_settings\SettingsRepositoryInterface',
 ]

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontRoleResolverMockTrait.php:92
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/NeoBuildInlineEventSubscriberTest.php:174

FAILURES!
Tests: 2, Assertions: 4, Failures: 2.
```

## Green evidence

```
$ ddev phpunit web/modules/contrib/neo_font/tests/src
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.

Runtime:       PHP 8.3.31
Configuration: /var/www/html/phpunit.xml

..............                                                    14 / 14 (100%)

Time: 00:00.026, Memory: 8.00 MB

OK (14 tests, 53 assertions)
```

PHPStan level 6, scoped to this ticket's files, passed on the command line with the generated
`phpstan.neon` untouched:

```
$ ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon --level=6 --no-progress \
    web/modules/contrib/neo_font/src/EventSubscriber \
    web/modules/contrib/neo_font/tests/src
```

No finding in any of those files. As in ticket 01, the run still exits non-zero on the same four
`Ignored error pattern … was not matched in reported errors` rows — an artifact of the generated
config's `ignoreErrors` list being evaluated against a scoped file set, not a finding in any file,
and not fixable without editing the generated configuration.

`phpcs --standard=Drupal,DrupalPractice` over the same paths reports nothing.

### Build gate

`ddev npm run deploy` completed with `✔ [neo] All builds completed successfully` and no `error`,
`warn`, `fail`, `✖` or `✗` anywhere in its 260 lines of output — judged by reading the output, not
by exit status, which this site's `ddev npm` wrapper does not report faithfully.

The `font-*` utilities still resolve. In the compiled Tailwind theme (`neo.json`), seven per-font
entries keyed by selector come first and the five role tokens last:

```
['cursive', 'inter', 'mono', 'roboto', 'roboto-slab', 'sans', 'serif',
 'primary', 'secondary', 'accent', 'heading', 'ui']
```

In `web/themes/front/dist/front.css` and `web/themes/back/dist/back.css` the role utilities the
site's templates actually use compile as before —
`.font-primary{font-family:var(--font-primary-family)}` and the same for `secondary` and
`heading`. In the served inline stylesheet (`sites/default/files/neo-build/front.css`) all seven
`.font-{selector}` utilities, all five `--font-{role}-family` variables and 13 `@font-face` rules
(one per Inter face) are present.

**Output parity, measured rather than asserted.** With the subscribers stashed back to `HEAD`, the
build inputs and the inline event's CSS data were captured and compared against the same captures
after the change:

- `neo.json`'s `tailwind.theme.fontFamily` — every key and every value identical; the **only**
  difference is that the five role entries have moved from interleaved positions to the end, in
  `getSettingTypes()` order. Exactly the reordering the spec's Emission-order decision predicts.
- the inline event's data for **both** scopes — every `.font-{selector}` group, every `@font-face`
  entry and every `--font-{role}-family` value byte-identical; the only difference is the order of
  the five keys inside `:root`.

An order-insensitive comparison of both payloads returns identical for both. And after the
production build the **site repository is completely clean** — `config/neo_build.info.yml`, the
`dist` assets and `phpstan.neon` were all rewritten to the same bytes they already held, so no
compiled artifact anywhere changed.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 02
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/EventSubscriber/NeoBuildEventSubscriber.php src/EventSubscriber/NeoBuildInlineEventSubscriber.php tests/src/Unit/FontRoleResolverMockTrait.php tests/src/Unit/NeoBuildEventSubscriberTest.php tests/src/Unit/NeoBuildInlineEventSubscriberTest.php
MESSAGE web/modules/contrib/neo_font: ♻️ refactor(font): make both build subscribers consume the role resolver
NOTES: Both neo_font build subscribers now inject only neo_font.role_resolver; production build clean and output parity measured — every font utility, role token, role variable and @font-face byte-identical, only key order moved as the spec directs.
```

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 02
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/EventSubscriber/NeoBuildEventSubscriber.php src/EventSubscriber/NeoBuildInlineEventSubscriber.php tests/src/Unit/FontRoleResolverMockTrait.php tests/src/Unit/NeoBuildEventSubscriberTest.php tests/src/Unit/NeoBuildInlineEventSubscriberTest.php
MESSAGE web/modules/contrib/neo_font: ♻️ refactor(font): make both build subscribers consume the role resolver
NOTES: Both neo_font build subscribers now inject only neo_font.role_resolver; the production build ran clean and output parity was measured — every font utility, role token, role variable and @font-face byte-identical, with only key order moved as the spec directs, and the site repo left with no diff at all.
```

### Attempt 1 — verifier

```
VERIFIED 02: GATE lint: PASS · GATE unit: PASS — output parity independently measured: emitted payloads set-identical to HEAD, key order only · PRECOMMIT: ok
```

Verifier notes carried to the report:
- Verify phase resolved to `lint`(10), `unit`(20), `config`(30), `visual`(40); tier `unit` selected
  `lint` + `unit`. `config` and `visual` were not selected — not skipped for want of a tool.
- phpstan's `paths:` covers `web/modules/contrib/neo_font` (line 27), so the lint pass is real.
- Red evidence reproduced mechanically: the three tracked implementation paths stashed, suite went
  `.....EEEEFEEEF` (7 errors, 2 failures, ticket 01's five still green), matching the transcript
  line for line; restored, 14 tests / 53 assertions green.
- **Parity measured independently**, not taken from the implementer: a verifier-written capture
  script pulled both subscribers out of the real container and dumped the Tailwind `fontFamily`
  fragment plus the inline event's `getData()`/`getCacheTags()` for both scopes, at `47f5b8f` and
  with the change. Order-insensitive comparison is byte-identical — both sides
  `sha1 713633212183a8310d3236f3412fb4e10f5531ca`, both files 19,885 bytes, cache tags unchanged.
  The only raw diff is key position: the five role tokens move to the end of `fontFamily`, and the
  `:root` group moves after the `.font-*` groups. That is the spec's own emission-order decision.
- Served stylesheet carries all seven `.font-{selector}` utilities, all five `--font-{role}-family`
  variables and 13 `@font-face` rules; `dist/*.css` still compiles the `font-*` utilities.
- No fresh `npm run deploy` was run at verify: parity is proven at the source, and the site repo
  is clean — which is what the implementer's already-run build with no diff looks like.
- Correction to this ticket's own Green evidence: it claims the level-6 run still exits non-zero on
  four `Ignored error pattern …` rows. Scoped to the changed *files* the run is completely clean;
  those rows appear only under a *directory*-scoped invocation and name no file. Zero findings
  either way.
