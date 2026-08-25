# 05 — The Google font link

**Blocked by:** 01 (Font fixtures, and discovery over them)
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

Cover the **Google font link** end to end: the URL the plugin manager composes from every Google
font declared, and the three head links the module attaches on every page render.

The composition half is a unit test. The manager's definitions are served from its cache backend
before discovery is ever consulted, so a stubbed cache backend returning a definition set is the
whole fixture — no container, no database. Each Google font contributes its family with spaces
replaced by plus signs, followed by its `spec` after a colon when one is declared; several families
join into a single URL. When nothing declares a Google font there is no URL at all, and the absence
is what the attachment half depends on.

The attachment half is a kernel test, because the hook is procedural and resolves the plugin manager
out of the container. It needs a Google font in the extension list, which is what the fixture module
from ticket 01 declares. When a Google font is discovered the page gains three head links: the
stylesheet link carrying the composed URL, and the two preconnect hints — one to the stylesheet host
and one, crossorigin, to the font host. When none is discovered the hook attaches nothing at all,
not an empty structure.

The hook is tested exactly as it stands. A later plan may move this array behind a method on the
manager; if it does, it inherits these tests, which is the point of writing them now.

Tests join the module's unit and kernel directories and run by path; the site's PHPUnit
configuration declares no suite for this module and is not edited.

## Acceptance criteria

- [x] it composes a stylesheet URL from a Google font's family, with spaces replaced by plus signs
- [x] it appends a declared spec to the family after a colon
- [x] it joins several Google families into one stylesheet URL
- [x] it composes no URL at all when nothing declares a Google font
- [x] it attaches the stylesheet link and both preconnect hints when a Google font is discovered
- [x] it attaches nothing when no Google font is discovered

## Red evidence

This plan changes no production code, so no criterion had an implementation to precede it. Each
criterion's red was reproduced by mutating the production line that criterion pins, running the
criterion's test method, and restoring the file. Every mutation below was reverted; `git diff HEAD`
over `src/` and the module's procedural files is empty.

Unit half: `web/modules/contrib/neo_font/tests/src/Unit/GoogleFontUrlTest.php`.
Kernel half: `web/modules/contrib/neo_font/tests/src/Kernel/GoogleFontLinkAttachmentTest.php`.
Both run by path with `ddev phpunit web/modules/contrib/neo_font/tests/src`.

### 1 — it composes a stylesheet URL from a Google font's family, with spaces replaced by plus signs

Test: `GoogleFontUrlTest::testComposesStylesheetUrlFromFamilyReplacingSpacesWithPlusSigns`

```diff
--- a/src/FontPluginManager.php
+++ b/src/FontPluginManager.php
@@ -271,7 +271,7 @@ final class FontPluginManager extends DefaultPluginManager implements FontPlugin
     $google = [];
     foreach ($this->getDefinitions() as $definition) {
       if ($definition['type'] === 'google') {
-        $value = str_replace(' ', '+', $definition['family']);
+        $value = (string) $definition['family'];
         if (!empty($definition['spec'])) {
           $value .= ':' . $definition['spec'];
         }
```

```
1) Drupal\Tests\neo_font\Unit\GoogleFontUrlTest::testComposesStylesheetUrlFromFamilyReplacingSpacesWithPlusSigns
A Google font contributes its family, spaces and all, as one query parameter.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'https://fonts.googleapis.com/css2?family=Source+Sans+3&display=swap'
+'https://fonts.googleapis.com/css2?family=Source Sans 3&display=swap'
```

### 2 — it appends a declared spec to the family after a colon

Test: `GoogleFontUrlTest::testAppendsDeclaredSpecToFamilyAfterColon`

```diff
--- a/src/FontPluginManager.php
+++ b/src/FontPluginManager.php
@@ -273,7 +273,7 @@ final class FontPluginManager extends DefaultPluginManager implements FontPlugin
       if ($definition['type'] === 'google') {
         $value = str_replace(' ', '+', $definition['family']);
         if (!empty($definition['spec'])) {
-          $value .= ':' . $definition['spec'];
+          $value .= '';
         }
         $google[] = $value;
       }
```

```
1) Drupal\Tests\neo_font\Unit\GoogleFontUrlTest::testAppendsDeclaredSpecToFamilyAfterColon
The spec follows the family after a colon, exactly as declared.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'https://fonts.googleapis.com/css2?family=Inter:wght@400;700&display=swap'
+'https://fonts.googleapis.com/css2?family=Inter&display=swap'
```

### 3 — it joins several Google families into one stylesheet URL

Test: `GoogleFontUrlTest::testJoinsSeveralGoogleFamiliesIntoOneStylesheetUrl`

```diff
--- a/src/FontPluginManager.php
+++ b/src/FontPluginManager.php
@@ -281,7 +281,7 @@ final class FontPluginManager extends DefaultPluginManager implements FontPlugin
     if (empty($google)) {
       return NULL;
     }
-    return 'https://fonts.googleapis.com/css2?' . implode('&', array_map(function ($value) {
+    return 'https://fonts.googleapis.com/css2?' . implode(',', array_map(function ($value) {
       return 'family=' . $value;
     }, $google)) . '&display=swap';
   }
```

```
1) Drupal\Tests\neo_font\Unit\GoogleFontUrlTest::testJoinsSeveralGoogleFamiliesIntoOneStylesheetUrl
Every Google family joins one URL, in the order the definitions came back.
Failed asserting that two strings are identical.
--- Expected
+++ Actual
@@ @@
-'https://fonts.googleapis.com/css2?family=Source+Sans+3:wght@400;700&family=Playfair+Display&family=IBM+Plex+Mono:wght@400&display=swap'
+'https://fonts.googleapis.com/css2?family=Source+Sans+3:wght@400;700,family=Playfair+Display,family=IBM+Plex+Mono:wght@400&display=swap'
```

### 4 — it composes no URL at all when nothing declares a Google font

Test: `GoogleFontUrlTest::testComposesNoUrlAtAllWhenNothingDeclaresGoogleFont`

```diff
--- a/src/FontPluginManager.php
+++ b/src/FontPluginManager.php
@@ -278,7 +278,7 @@ final class FontPluginManager extends DefaultPluginManager implements FontPlugin
         $google[] = $value;
       }
     }
-    if (empty($google)) {
+    if (FALSE) {
       return NULL;
     }
     return 'https://fonts.googleapis.com/css2?' . implode('&', array_map(function ($value) {
```

```
1) Drupal\Tests\neo_font\Unit\GoogleFontUrlTest::testComposesNoUrlAtAllWhenNothingDeclaresGoogleFont
A definition set holding no Google font composes no URL.
Failed asserting that 'https://fonts.googleapis.com/css2?&display=swap' is null.
```

### 5 — it attaches the stylesheet link and both preconnect hints when a Google font is discovered

Test: `GoogleFontLinkAttachmentTest::testAttachesStylesheetLinkAndBothPreconnectHintsForGoogleFont`

The criterion pins three head links, so it was reddened three times — once per link — because no
single line carries all three.

**5a — the stylesheet link's href is the composed URL.**

```diff
--- a/neo_font.module
+++ b/neo_font.module
@@ -18,7 +18,7 @@ function neo_font_page_attachments(array &$page) {
         '#attributes' => [
           'rel' => 'stylesheet',
           'media' => 'all',
-          'href' => $googleUrl,
+          'href' => 'https://fonts.googleapis.com/css2?display=swap',
         ],
       ],
       'googlefont',
```

```
1) Drupal\Tests\neo_font\Kernel\GoogleFontLinkAttachmentTest::testAttachesStylesheetLinkAndBothPreconnectHintsForGoogleFont
Three head links, each under its own key: the stylesheet and the two preconnect hints.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
             '#attributes' => Array &3 [
                 'rel' => 'stylesheet',
                 'media' => 'all',
-                'href' => 'https://fonts.googleapis.com/css2?family=Fixture+Google:wght@400;700&display=swap',
+                'href' => 'https://fonts.googleapis.com/css2?display=swap',
             ],
         ],
         1 => 'googlefont',
```

**5b — the preconnect hint to the stylesheet host.**

```diff
--- a/neo_font.module
+++ b/neo_font.module
@@ -28,7 +28,7 @@ function neo_font_page_attachments(array &$page) {
         '#tag' => 'link',
         '#attributes' => [
           'href' => 'https://fonts.googleapis.com',
-          'rel' => 'preconnect',
+          'rel' => 'dns-prefetch',
         ],
       ],
       'googleapis',
```

```
1) Drupal\Tests\neo_font\Kernel\GoogleFontLinkAttachmentTest::testAttachesStylesheetLinkAndBothPreconnectHintsForGoogleFont
Three head links, each under its own key: the stylesheet and the two preconnect hints.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
             '#tag' => 'link',
             '#attributes' => Array &6 [
                 'href' => 'https://fonts.googleapis.com',
-                'rel' => 'preconnect',
+                'rel' => 'dns-prefetch',
             ],
         ],
         1 => 'googleapis',
```

**5c — the crossorigin preconnect hint to the font host.**

```diff
--- a/neo_font.module
+++ b/neo_font.module
@@ -39,7 +39,7 @@ function neo_font_page_attachments(array &$page) {
         '#attributes' => [
           'href' => 'https://fonts.gstatic.com',
           'rel' => 'preconnect',
-          'crossorigin' => 'anonymous',
+          'crossorigin' => 'use-credentials',
         ],
       ],
       'gstatic',
```

```
1) Drupal\Tests\neo_font\Kernel\GoogleFontLinkAttachmentTest::testAttachesStylesheetLinkAndBothPreconnectHintsForGoogleFont
Three head links, each under its own key: the stylesheet and the two preconnect hints.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
             '#attributes' => Array &9 [
                 'href' => 'https://fonts.gstatic.com',
                 'rel' => 'preconnect',
-                'crossorigin' => 'anonymous',
+                'crossorigin' => 'use-credentials',
             ],
         ],
         1 => 'gstatic',
```

### 6 — it attaches nothing when no Google font is discovered

Test: `GoogleFontLinkAttachmentTest::testAttachesNothingWhenNoGoogleFontIsDiscovered`

```diff
--- a/neo_font.module
+++ b/neo_font.module
@@ -11,7 +11,7 @@
 function neo_font_page_attachments(array &$page) {
   /** @var \Drupal\neo_font\FontPluginManagerInterface $manager */
   $manager = \Drupal::service('plugin.manager.neo_font');
-  if ($googleUrl = $manager->getGoogleUrl()) {
+  if (($googleUrl = $manager->getGoogleUrl()) || TRUE) {
     $page['#attached']['html_head'][] = [
       [
         '#tag' => 'link',
```

```
1) Drupal\Tests\neo_font\Kernel\GoogleFontLinkAttachmentTest::testAttachesNothingWhenNoGoogleFontIsDiscovered
No Google font, no attachment.
Failed asserting that two arrays are identical.
--- Expected
+++ Actual
@@ @@
-Array &0 []
+Array &0 [
+    '#attached' => Array &1 [
+        'html_head' => Array &2 [
+            0 => Array &3 [
+                0 => Array &4 [
+                    '#tag' => 'link',
+                    '#attributes' => Array &5 [
+                        'rel' => 'stylesheet',
+                        'media' => 'all',
+                        'href' => null,
...
```

### Green

With every mutation reverted:

```
$ ddev phpunit web/modules/contrib/neo_font/tests/src
OK (50 tests, 203 assertions)
```

`ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice` is clean on both new files.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 05
CHANGED web/modules/contrib/neo_font: tests/src/Unit/GoogleFontUrlTest.php tests/src/Kernel/GoogleFontLinkAttachmentTest.php
MESSAGE web/modules/contrib/neo_font: ✅ test(font): cover the Google font URL and its three head links
NOTES: 50 tests / 203 assertions green in neo_font, phpcs clean on both files; site-repo `docs/` is gitignored so the ticket's red evidence is untracked.
```

### Attempt 1 — verifier

```
VERIFIED 05
GATE lint: PASS — phpcs and phpstan clean on both new files; neo_font is in phpstan.neon's
  paths, so the pass is over real files rather than unanalysed ones.
GATE unit: PASS — 6 criteria, each observed red then green.
```

All six acceptance criteria were proven and stay ticked; none was left unverified.

Because the ticket changes no production code, the gate's revert-the-implementation step was
satisfied by re-applying each recorded mutation myself — four to `src/FontPluginManager.php`,
four to `neo_font.module` — running that criterion's test method against it, and restoring the
file before the next one. All eight reds returned **exactly as recorded**: same assertion
message, same diff, same test-file line (73, 96, 135, 171 in the unit half; 94, 94, 94, 161 in
the kernel half). Criterion 5 was reddened three times, once per head link, as recorded.
`git -C … status --porcelain -uall` after every restore held nothing but the two new untracked
test files, and `git diff HEAD` is empty.

Green after restore: `ddev phpunit web/modules/contrib/neo_font/tests/src` — `OK (50 tests,
203 assertions)`, exit 0, which is the module's whole suite: the six new criteria plus the 44
from tickets 01–04, all still passing. `phpunit.xml` is unchanged and the site repo is clean.

```
VERIFIED 05: GATE lint: PASS · GATE unit: PASS — 6 criteria, each observed red then green via re-applied mutations, module suite 50/50 green · PRECOMMIT: ok
```

Log: `.verify/05-1.log`

```
VERIFIED 05: GATE lint: PASS · GATE unit: PASS — 6 criteria, each observed red then green via re-applied mutations, module suite 50/50 green · PRECOMMIT: ok
```

Log: `.verify/05-1.log`
