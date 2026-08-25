# 02 — Local font processing resolves a provider and refuses a bad face

**Blocked by:** 01 (Font fixtures, and discovery over them)
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

Cover the local branch of **definition processing**: the step that resolves the extension a local
font was declared by, refuses three shapes, and rewrites every **font face**'s source into a path
the browser can fetch.

It is a kernel test rather than a unit test for one reason — the source rewrite calls `base_path()`,
which is bootstrap global state, and provider resolution asks the real module and theme handlers
whether an extension exists. Both are real in a kernel test and stubs in a unit test.

Reach it by calling definition processing directly on the plugin manager from the container, with
hand-built definitions whose provider names a fixture extension from ticket 01. That is deliberate:
the refusals cannot be declared in the fixtures, because one bad declaration throws out of the whole
discovery pass, and calling directly is also the only way to reach the path where the provider is
neither a module nor a theme — a definition that came from discovery always has a real one.

The rewritten source is the declaring extension's path with the declared source appended, prefixed
by the site's base path. Assert it for both a module provider and a theme provider; the two arrive
through different handlers and only one of them is exercised by anything on this site today.

The three refusals are: a provider that is neither an installed module nor an installed theme; a
local font that declares no faces at all; and a face that declares no source. A fourth condition —
a source that does not exist on disk — is the one a theme author actually trips, and it gets its own
criterion.

Tests join the module's kernel directory from ticket 01 and run by path.

## Acceptance criteria

- [x] it rewrites a face source to the declaring module's path beneath the site's base path
- [x] it rewrites a face source to the declaring theme's path beneath the site's base path
- [x] it refuses a local font whose provider is neither an installed module nor an installed theme
- [x] it refuses a local font that declares no faces
- [x] it refuses a face that declares no source
- [x] it refuses a face whose source does not exist on disk, naming the path it looked for

## Red evidence

Every red below was observed by running the tier's gate by path against this ticket's own class:

```
ddev phpunit --filter <method> web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php
```

**This plan has no production diff — that is its whole value — so there is no implementation for a
red to precede.** The behaviour every criterion pins already ships; what needed proving is that each
test actually fails when the behaviour it names is gone. Each red was therefore reproduced by
removing, from `src/FontPluginManager.php::processDefinitionLocal()`, exactly the lines that
criterion is about, and each was restored immediately afterwards. `git diff src/` is empty and
`git status` lists only the new test file, so nothing here reached the working tree.

Every mutation is written out below as the literal replacement, so the verifier can reproduce any
red without guessing at what was removed. Ticket 01 recorded its reds the same way — that ticket's
"implementation" was the fixture data, and it rolled the fixture tree back to get each red; this one
rolls back a behaviour instead, because its fixtures already exist.

The fixture extensions from ticket 01 are also load-bearing here and were not changed: the two
rewrite criteria resolve their faces against `tests/modules/neo_font_test/fonts/fixture-local.woff2`
and `tests/themes/neo_font_test_theme/fonts/fixture-theme-local.woff2`, and deleting either brings
its criterion's red back a second way.

### it rewrites a face source to the declaring module's path beneath the site's base path

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRewritesFaceSourceToDeclaringModulesPathBeneathBasePath`

Mutation — the rewrite itself, removed:

```php
-      $face['src'] = base_path() . $src;
+      // MUTATION: rewrite removed.
+      $face['src'] = $face['src'];
```

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRewritesFaceSourceToDeclaringModulesPathBeneathBasePath
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'/modules/contrib/neo_font/tests/modules/neo_font_test/fonts/fixture-local.woff2'
+'fonts/fixture-local.woff2'

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:99

FAILURES!
Tests: 1, Assertions: 2, Failures: 1.
```

Green with the rewrite restored. `base_path()` is `/` under the kernel test's booted request, and
the expected value is composed in the test from `base_path()` and the module's path read through
`extension.list.module` — a different seam from the `ModuleHandlerInterface::getModule()` lookup the
code under test uses, so the assertion is not the production lookup compared with itself.

### it rewrites a face source to the declaring theme's path beneath the site's base path

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRewritesFaceSourceToDeclaringThemesPathBeneathBasePath`

Same mutation, and a separate red: the theme's path arrives through `ThemeHandlerInterface`, and
this site is the reason that branch matters — a theme declaring fonts is the real case here and
nothing else on the site exercises it.

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRewritesFaceSourceToDeclaringThemesPathBeneathBasePath
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'/modules/contrib/neo_font/tests/themes/neo_font_test_theme/fonts/fixture-theme-local.woff2'
+'fonts/fixture-theme-local.woff2'

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:133

FAILURES!
Tests: 1, Assertions: 2, Failures: 1.
```

Green with the rewrite restored.

### it refuses a local font whose provider is neither an installed module nor an installed theme

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesProviderThatIsNeitherInstalledModuleNorInstalledTheme`

Mutation — the refusal replaced by a silent fallback, which is what an author who "handles" this
branch instead of refusing it would write:

```php
     else {
-      throw new PluginException(sprintf('Style font plugin property (%s) could not determine provider location.', $plugin_id));
+      // MUTATION: provider refusal removed; fall back to the fixture module path.
+      $base_path = 'modules/contrib/neo_font/tests/modules/neo_font_test';
     }
```

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesProviderThatIsNeitherInstalledModuleNorInstalledTheme
A provider naming no extension at all is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:201
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:146

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Green with the refusal restored. The test covers both shapes of an unresolvable provider — a name
belonging to no extension at all, and the fixture theme while it is on disk but not yet installed —
then installs the theme and processes the same declaration successfully, so the second refusal is
proved to be about installation rather than about the declaration.

### it refuses a local font that declares no faces

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesLocalFontThatDeclaresNoFaces`

Mutation — the refusal replaced by the defaulting an author would reach for:

```php
-    if (empty($definition['faces'])) {
-      throw new PluginException(sprintf('Style font plugin property (%s) definition "local.faces" is required.', $plugin_id));
-    }
+    // MUTATION: the no-faces refusal is removed.
+    $definition['faces'] = $definition['faces'] ?? [];
```

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesLocalFontThatDeclaresNoFaces
A local font declaring no faces key at all is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:221
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:178

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Green with the refusal restored. Both shapes are covered — no `faces` key at all, and an empty
`faces` list — because `empty()` is what the guard reads and the two are the same shape to it.

### it refuses a face that declares no source

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesFaceThatDeclaresNoSource`

Mutation — the refusal replaced by a fallback source, so processing continues instead of stopping:

```php
-      if (empty($face['src'])) {
-        throw new PluginException(sprintf('Style font plugin property (%s) definition "faces.*.src" is required.', $plugin_id));
-      }
+      // MUTATION: the missing-source refusal is removed.
+      $face['src'] = empty($face['src']) ? 'fonts/fixture-local.woff2' : $face['src'];
```

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesFaceThatDeclaresNoSource
A face declaring no src key at all is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:246
/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:195

FAILURES!
Tests: 1, Assertions: 1, Failures: 1.
```

Green with the refusal restored. Three shapes are covered: no `src` key, an empty `src`, and a
second face that lost its source behind a first one that is fine — the last of those is the one that
proves the guard is inside the loop rather than in front of it.

### it refuses a face whose source does not exist on disk, naming the path it looked for

`Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesFaceWhoseSourceDoesNotExistOnDiskNamingThePath`

Mutation — the existence check, removed:

```php
-      if (!file_exists($this->appRoot . '/' . $src)) {
-        throw new PluginException(sprintf('Style font plugin property (%s) references a font file that does not exist. (%s)', $plugin_id, $src));
-      }
+      // MUTATION: the missing-file refusal is removed.
```

```
There was 1 failure:

1) Drupal\Tests\neo_font\Kernel\LocalFontProcessingTest::testRefusesFaceWhoseSourceDoesNotExistOnDiskNamingThePath
A face whose source is not on disk is refused.

/var/www/html/web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php:231

FAILURES!
Tests: 1, Assertions: 2, Failures: 1.
```

Green with the check restored. This is the refusal a theme author actually trips, so the test pins
the message as well as the throw: it names the font, and it names the **resolved** path — the
declaring extension's path with the declared source appended — rather than the fragment the author
already has in front of them. The named path is relative to the Drupal root, so it carries neither
the filesystem root the check itself used nor the base path the rewrite would have added; the test
asserts that too, because which of the three a message names is exactly what makes it useful.

## Green

```
ddev phpunit web/modules/contrib/neo_font/tests/src
OK (30 tests, 109 assertions)
```

The whole module's suite, not just this class, and `git diff src/` is empty afterwards: the six new
tests characterise `processDefinitionLocal()` exactly as it ships, and the twenty-four tests ticket
01 left green are still green.

Lint, over the one file this ticket adds:

```
ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php
ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon web/modules/contrib/neo_font/tests/src/Kernel/LocalFontProcessingTest.php
 [OK] No errors
```

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 02
CHANGED web/modules/contrib/neo_font: tests/src/Kernel/LocalFontProcessingTest.php
MESSAGE web/modules/contrib/neo_font: ✅ test(font): cover local font provider resolution, refusals and source rewrite
NOTES: Local-font processing now characterised for both a module and a theme provider plus all four refusals; production untouched, and the missing-file message names a Drupal-root-relative path rather than the filesystem path it actually checked.
```

### Attempt 1 — verifier

```
VERIFIED 02
GATE lint: PASS — phpcs and phpstan clean over the one changed file; neo_font is inside
  phpstan.neon's paths, so the pass is over real analysis rather than an unlisted path.
GATE unit: PASS — all six criteria proved.
```

The gate's usual stash-the-implementation check does not apply: `git diff src/` is empty, because
this ticket adds no production code. In its place the verifier re-applied each of the five recorded
mutations to `src/FontPluginManager.php` itself, ran the affected test, and restored the file —
every red reproduced with the recorded failure text, and the file's checksum after the last restore
matches its checksum before the first mutation, with `git diff src/` still empty.

| Criterion | Mutation reproduced | Red observed |
|---|---|---|
| module-path rewrite | rewrite line removed | `'/modules/…/neo_font_test/fonts/fixture-local.woff2'` vs `'fonts/fixture-local.woff2'` |
| theme-path rewrite | same mutation | `'/modules/…/neo_font_test_theme/fonts/fixture-theme-local.woff2'` vs `'fonts/…'` |
| unresolvable provider | refusal → fixture-path fallback | "A provider naming no extension at all is refused." |
| no faces | refusal → `?? []` | "A local font declaring no faces key at all is refused." |
| face with no source | refusal → fallback src | "A face declaring no src key at all is refused." |
| source not on disk | `file_exists` check removed | "A face whose source is not on disk is refused." |

Green after restore: `ddev phpunit web/modules/contrib/neo_font/tests/src` → OK (30 tests, 109
assertions), of which this class is 6 tests / 31 assertions.

One discrepancy, not a failure: the line numbers in three of the recorded reds
(`:201`, `:221`, `:246`) do not exist in the file as committed — those frames now resolve to the
shared `assertRefuses()` helper at `:280`. The reds were evidently recorded before the three
inline try/catch blocks were folded into that helper, and were not re-run afterwards. The failure
messages and the outer frames (`:146`, `:178`, `:195`) match the current file exactly, and every
red was reproduced against it here, so the evidence is stale in its line numbers only.

```
VERIFIED 02: GATE lint: PASS · GATE unit: PASS — 6 criteria, each independently re-reddened by mutation and green restored; recorded red line numbers are stale (helper refactor), messages match · PRECOMMIT: ok
```

Log: `.verify/02-1.log`
