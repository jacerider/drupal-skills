# 01 — A refused declaration drops the font, not the page

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The mechanism the whole plan hangs off, plus the four checks that live outside the local branch.

**Definition processing** stops throwing. Each check yields a **font declaration problem** carrying
the declaring extension, the font key as the YAML spells it, what is wrong and a severity —
**font declaration refusal** or **font declaration report**. Processing logs each problem on the
module's `neo_font` logger channel (refusals at error, reports at warning) and, when any problem is
a refusal, produces a **dropped font definition**: that definition is gone from the set discovery
returns, before **generic resolution** runs. Every other declared font survives the pass untouched
— which is the point, because today one bad declaration throws out of the whole pass and takes
every extension's fonts with it, on every page render.

The checks converted here are the four in the outer method: no `family`, no font **type**, a font
type outside the supported set, and a derived definition id equal to a **font role** name. All four
are refusals. The three derivations between them — the definition id, the label and the **font
selector** — are unchanged and must stay so.

The checks must be performed by **one internal pass** that returns problems rather than acting on
them, because ticket 03 calls the same pass from prepare and the two must never disagree about what
is wrong with a file. Definition processing is one caller of it, not the owner of the rule.

Two things to get right and to decide deliberately rather than by accident. The dropped definition
must not reach **generic resolution** or the natural label sort. And core runs `hook_neo_font_info`
inside its own definition-finding, before this module's post-processing, so an alter implementation
would observe the dropped definition's slot — no implementation exists in any `jacerider/*` package
or on this site, but choose where to filter on purpose and say why in the code.

The logger channel is the **same** one `neo-font-selector-collision` ticket 01 adds as the manager's
seventh constructor argument. If that plan has landed, reuse it and inject nothing new; if it has
not, add it in the same shape — a `neo_font` channel as a constructor argument, never
`\Drupal::logger()`, which the site's Standards axis treats as a finding.

Tests are unit tests in the module's own `tests/src/Unit/`, run by path; the site's `phpunit.xml`
declares no `neo_font` suite and is not edited. Definition processing is public and takes the
definition by reference, so it is called directly on a constructed manager, and every dependency —
module handler, theme handler, file system, file URL generator, cache backend, logger — is an
interface. If a test class covering definition processing already exists from a sibling plan, these
criteria join it.

Array shapes and return types are annotated on every file this ticket adds or changes, folded in
here rather than swept module-wide.

## Acceptance criteria

- [x] it drops a definition that declares no family, no font type, or a font type outside the
      supported set
- [x] it drops a definition whose derived id equals a font role name
- [x] it logs every dropped definition at error, naming the declaring extension, the font key and
      the reason
- [x] it throws nothing out of definition processing for any declaration, however malformed
- [x] it leaves every other declared font in the discovered set when one definition is dropped
- [x] it never lets a dropped definition reach generic resolution or the label sort
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports no missing-type findings in the files this ticket adds or changes

**Verifier note (attempt 1).** Every criterion above was proved independently — red observed with
`src/FontPluginManager.php` restored to `HEAD` (`Tests: 43, Assertions: 148, Errors: 10`, the ten
errors matching those recorded below), green with it restored (`OK (56 tests, 254 assertions)`).
Two qualifications, both stated rather than assumed:

- The fourth criterion is verified **at the scope the ticket declares**: the four checks in the
  outer method throw nothing. `processDefinitionLocal()` still raises four `PluginException`s, so a
  `type: local` declaration with an unresolvable provider, no `faces`, a face with no `src`, or a
  `src` naming a missing file **still throws out of `processDefinition()`** — and, because the local
  branch runs after the outer checks in the same pass, so does a `local` declaration that the outer
  checks already refused. That is ticket 02's slice and the ticket says so; it is recorded here so
  the criterion is not read as broader than what was proved.
- `FontDeclarationProblem::hasRefusal()` and `::render()` are referenced by nothing in the module
  and by no test. They are ticket 03's prepare-time caller, landed early — over-implementation in
  the unit gate's sense, noted and not failed.

## Red evidence

Each criterion's test was written first and run against the unconverted manager — the file restored
to `HEAD`, the new classes present but unreferenced, which is the state a revert produces. Every red
is the same defect from a different angle: `processDefinition()` raising a `PluginException` out of
the pass, reaching the test either through definition gathering or through the direct call.

Full run in that state: `ddev phpunit web/modules/contrib/neo_font/tests/src/Unit`
→ `Tests: 43, Assertions: 148, Errors: 10.`

### it drops a definition that declares no family, no font type, or a font type outside the supported set

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsDefinitionTheOuterChecksRefuse`

```
1) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsDefinitionTheOuterChecksRefuse
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_no_family) definition "family" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:342
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:157
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:216
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:142
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:173
```

The same three refusals at the `processDefinition()` seam, where the log line rather than the
absence is what is asserted — the four tests a sibling plan wrote over these checks, restated from
"refuses by throwing" to "refuses by logging":

```
5) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDropsDefinitionThatDeclaresNoFamily
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_sans) definition "family" is required.
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181

6) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDropsDefinitionThatDeclaresNoFontType
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_sans) definition "type" is required.
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:185

7) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDropsFontTypeThatIsNotOneOfTheSupportedTypes
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_sans) definition "type" is not supported.
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:189
```

### it drops a definition whose derived id equals a font role name

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsDefinitionWhoseDerivedIdIsFontRoleName`
and `…\FontPluginManagerSelectorCollisionTest::testDefinitionWhoseIdIsRoleNameIsStillDropped`

```
2) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testDropsDefinitionWhoseDerivedIdIsFontRoleName
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (ui) definition "id" conflicts with a setting type.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:197
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:342
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:157
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:216
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:142
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:197

8) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testDefinitionWhoseIdIsRoleNameIsStillDropped
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (ui) definition "id" conflicts with a setting type.
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:197
```

### it logs every dropped definition at error, naming the declaring extension, the font key and the reason

`Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testLogsEveryDroppedDefinitionAtErrorNamingWhoseAndWhy`

```
9) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testLogsEveryDroppedDefinitionAtErrorNamingWhoseAndWhy
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_sans) definition "family" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:620
```

Nothing was logged at all before this ticket: the refusal left through the exception, so neither the
extension nor the reason reached the log.

### it throws nothing out of definition processing for any declaration, however malformed

`Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testThrowsNothingForDeclarationTheOuterChecksRefuse`

```
10) Drupal\Tests\neo_font\Unit\FontPluginManagerSelectorCollisionTest::testThrowsNothingForDeclarationTheOuterChecksRefuse
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_sans) definition "family" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php:685
```

Scoped to the outer method's checks, which is what this ticket converts. The local branch's four
checks still throw and are ticket 02's; the test says so where it lists its declarations.

### it leaves every other declared font in the discovered set when one definition is dropped

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testLeavesEveryOtherDeclaredFontInTheDiscoveredSet`

```
3) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testLeavesEveryOtherDeclaredFontInTheDiscoveredSet
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_broken) definition "family" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:342
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:157
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:216
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:142
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:248
```

The reported friction exactly: one bad declaration in one extension's file, and the other extension's
sound fonts never came back either.

### it never lets a dropped definition reach generic resolution or the label sort

`Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testNeverLetsDroppedDefinitionReachGenericResolutionOrSort`

```
4) Drupal\Tests\neo_font\Unit\FontDeclarationDropTest::testNeverLetsDroppedDefinitionReachGenericResolutionOrSort
Drupal\Component\Plugin\Exception\PluginException: Style font plugin property (brand_broken_generic) definition "family" is required.

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:181
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:342
/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:157
/var/www/html/web/core/lib/Drupal/Core/Plugin/DefaultPluginManager.php:216
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:142
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php:257
```

### PHPStan at level 6 reports no missing-type findings in the files this ticket adds or changes

Not a test. Run from the command line against the ticket's own files, without editing the generated
configuration — see **Green**.

## Green

```
ddev phpunit web/modules/contrib/neo_font/tests/src
OK (56 tests, 254 assertions)
```

PHPStan at level 6, from the command line, against this ticket's own files and without editing the
generated configuration:

```
ddev exec vendor/bin/phpstan analyse --level=6 --configuration=phpstan.neon \
  web/modules/contrib/neo_font/src/FontPluginManager.php \
  web/modules/contrib/neo_font/src/FontDeclarationProblem.php \
  web/modules/contrib/neo_font/src/FontDeclarationSeverity.php \
  web/modules/contrib/neo_font/tests/src/Unit/FontDeclarationDropTest.php \
  web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerSelectorCollisionTest.php
```

No missing-type findings, which is the criterion. One finding remains and is **pre-existing**:

```
143  Property Drupal\neo_font\FontPluginManager::$discovery
     (Drupal\Core\Plugin\Discovery\YamlDiscovery) in isset() is not nullable.  (isset.property)
```

It is on `getDiscovery()`, a method this ticket does not touch, and the same run against the file at
`HEAD` reports it at line 130 — the same finding, moved down by the lines this ticket added. It is
not a missing-type finding. Documenting the property as nullable was tried and is worse: PHPStan
then reports the PHPDoc type as not covariant with `PluginManagerBase::$discovery`, trading one
finding for another in a line that belongs to a different plan.

`ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice web/modules/contrib/neo_font/src/ web/modules/contrib/neo_font/tests/src/`
is clean.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 01
CHANGED web/modules/contrib/neo_font: src/FontPluginManager.php src/FontDeclarationProblem.php src/FontDeclarationSeverity.php tests/src/Unit/FontPluginManagerSelectorCollisionTest.php tests/src/Unit/FontDeclarationDropTest.php
MESSAGE web/modules/contrib/neo_font: 🐛 fix(font): drop a refused font declaration instead of throwing
NOTES: Outer-method checks converted; the local branch still throws until ticket 02, so the "throws nothing" test is scoped to the outer checks and says so — and the sibling suite's four now-invalid refusal tests were restated as drops, as the spec's Further Notes anticipated.
```

### Attempt 1 — verifier

```
VERIFIED 01: GATE lint: PASS · GATE unit: PASS — 7 criteria, each observed red then green; criterion 4 holds only for the outer checks (the local branch still throws, ticket 02's slice), and two FontDeclarationProblem helpers are unused/untested · PRECOMMIT: ok
```
