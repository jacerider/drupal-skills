# 01 — The manager declares only what it uses

**Blocked by:** None — can start immediately.
**Target:** neo_font
**Tier:** unit
**Status:** complete

## What to build

The **font plugin manager** injects a file system and a file URL generator, assigns both to
properties, and reads neither anywhere in the module. It also declares a `public://neo-fonts`
directory that appears in one place only: a commented-out line that would have deleted it. All three
are residue of a local-font-copying step that was removed without them; local fonts have been served
straight from the declaring extension's path ever since.

Delete all of it, in one change:

- the two constructor parameters, the two properties they were assigned to, and the two imports they
  needed;
- the directory property;
- the commented-out block in **generic resolution**, together with the `@var` docblock above it —
  that docblock is what PHPStan attributes to the assignment below, having no variable of its own;
- the two matching arguments in the manager's service definition.

The surviving constructor arguments keep their present order — app root, module handler, theme
handler, cache backend — so the diff is a removal and nothing else. The class edit and the
service-file edit belong together and must never be split: arguments are positional, so removing one
side alone shifts the rest along the parameter list and the container raises a type error on every
request.

Two findings sit in the lines this opens and are closed while they are open:

- **The discovery property's annotation.** The class redeclares it to narrow the base plugin
  manager's type, and annotates it as never null, while the accessor beside it tests it with
  `isset()`. Widen the annotation to admit null, which is what makes the `isset()` meaningful. A
  native nullable type is not available — the base class declares the same property untyped and PHP
  rejects a subclass that types it. If level 6 then cannot prove the accessor's declared return type,
  build through a local variable and assign once; the requirement is the outcome, not a shape.
- **The unused loop key.** The `foreach` over a local font's **font faces** binds a key it does not
  use — the module's single phpcs warning, in its entirety.

What it must not do:

- It must not change any check, derivation, refusal, emission or head link. No **font definition** is
  processed differently, no `.font-{selector}` utility, `@font-face` rule or **Google font link**
  moves, and no configuration object is touched. This ticket is observable to nobody.
- It must not create `public://neo-fonts`, or restore any local-font copying. The directory goes
  because nothing wants it.
- It must not fix the dangling loop reference in **generic resolution** — it iterates by reference,
  never unsets, then sorts the same array. That is a reference-semantics change and does not belong
  under a ticket claiming nothing observable changes; the spec records it for the next scan.
- It must not sweep type coverage across the class. Annotate the members this ticket changes and
  leave the rest to the sibling plans that open the same file after it.
- It must not add a suite to the site's PHPUnit configuration.

These are the module's first tests unless a sibling plan has already landed one; they live in the
module's own `tests/src/Unit/`, mirroring the source namespace, and run by path. Nothing behavioural
changes, so the assertions are about shape: that the manager constructs from the module handler,
theme handler and cache backend alone, and that its service definition still passes exactly what its
constructor declares. The second is the only check that distinguishes this repair from a
half-applied one, and it keeps guarding once a logger channel joins both places. Reflection over the
class and a parse of the module's service file are all it needs — no container, no database, no
fixture module.

## Acceptance criteria

- [x] it constructs the font plugin manager without a file system or a file URL generator
- [x] it finds no reference to a file system, a file URL generator or a fonts directory anywhere in
      the class
- [x] its service definition passes exactly as many arguments as its constructor declares, and names
      neither of the removed services
- [x] PHPStan at level 6, passed on the command line without editing the generated configuration,
      reports neither the orphaned-`@var` finding nor the `isset()` finding in the file this ticket
      changes, and no missing-type findings on the members it changes
- [x] phpcs over the module reports no unused-variable warning, where it reports exactly one today

## Red evidence

Test class: `web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php`
(`Drupal\Tests\neo_font\Unit\FontPluginManagerDependenciesTest`), run by path with
`ddev phpunit web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php`.

All three tests were written and observed failing against the unmodified class and service file,
before any implementation edit.

### Criterion 1 — `testConstructsWithoutTheFileSystemOrTheFileUrlGenerator`

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerDependenciesTest::testConstructsWithoutTheFileSystemOrTheFileUrlGenerator
TypeError: Drupal\neo_font\FontPluginManager::__construct(): Argument #4 ($file_system) must be of
type Drupal\Core\File\FileSystemInterface, MockObject_CacheBackendInterface_57de61ea given, called in
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php on line 78

/var/www/html/web/modules/contrib/neo_font/src/FontPluginManager.php:121
/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php:78
```

### Criterion 2 — `testTheClassNamesNoFileSystemFileUrlGeneratorOrFontsDirectory`

```
1) Drupal\Tests\neo_font\Unit\FontPluginManagerDependenciesTest::testTheClassNamesNoFileSystemFileUrlGeneratorOrFontsDirectory
The font plugin manager still names "FileSystemInterface".
Failed asserting that '<?php … the whole class source …>' [UTF-8](length: 20637)
does not contain "FileSystemInterface" [ASCII](length: 19).

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php:97
```

(The assertion prints the entire class source; the surrounding 500 lines of dump are elided.)

### Criterion 3 — `testTheServiceDefinitionMatchesTheConstructor`

```
2) Drupal\Tests\neo_font\Unit\FontPluginManagerDependenciesTest::testTheServiceDefinitionMatchesTheConstructor
The plugin.manager.neo_font definition still passes @file_system.
Failed asserting that an array does not contain '@file_system'.

/var/www/html/web/modules/contrib/neo_font/tests/src/Unit/FontPluginManagerDependenciesTest.php:120
```

The argument *count* assertion passed while red, which is the point of it: seven service arguments
against seven constructor parameters agree today, and would still agree after a half-applied repair
only if both files were edited. It is the count that catches the split edit, and the two
`assertNotContains` calls above that catch the removal not having happened at all.

### Summary line

```
ERRORS!
Tests: 3, Assertions: 13, Errors: 1, Failures: 2.
```

## Implementation notes

**The plan did not land first, and three sibling plans got there before it.** The module already
carries the `neo_font` logger channel, nine unit tests and four kernel tests. Two consequences:

- The surviving constructor is *five* arguments, not four — app root, module handler, theme handler,
  cache backend, then the logger channel the `neo-font-selector-collision` plan appended. The spec
  anticipated exactly this shape, in the reverse order.
- Three existing unit tests constructed the manager with the two mocks this ticket removes
  (`FontDeclarationDropTest`, `FontPluginManagerSelectorCollisionTest`, `GoogleFontUrlTest`). Each
  loses the two `createMock()` lines and the two imports behind them, which is the "editing every
  manager-constructing test" cost the spec's ordering note predicted. No assertion changed.
- The orphaned `@var` docblock in generic resolution was already gone (commit `b9e0e0e` replaced it
  with an `@return`), and the unused `$delta` loop key was already gone (commit `dc84528`). Only the
  commented-out block itself remained to delete, and phpcs over the module reported **zero** warnings
  at HEAD rather than the one the criteria describe — verified by stashing this ticket's work and
  re-running. Criterion 5 holds; its premise was stale.

**The discovery property was deleted rather than widened, and that is a deliberate departure.**
Widening the redeclared `@var` to `\Drupal\Core\Plugin\Discovery\YamlDiscovery|null` closes the
`isset.property` finding and immediately opens a new one at the same level:

```
47  PHPDoc type Drupal\Core\Plugin\Discovery\YamlDiscovery|null of property
    Drupal\neo_font\FontPluginManager::$discovery is not covariant with PHPDoc type
    Drupal\Component\Plugin\Discovery\DiscoveryInterface of overridden property
    Drupal\Component\Plugin\PluginManagerBase::$discovery.
    🪪 property.phpDocType
```

The base class documents the property as a non-null `DiscoveryInterface`, so no annotation on a
subclass can be both nullable and covariant, and the ticket's own escape hatch — build through a
local variable — does not help, because the covariance rule fires on the property declaration rather
than on the accessor. Keeping the narrow annotation and narrowing a local instead just moves the
finding again (`instanceof.alwaysTrue`, measured).

What is clean is dropping the redeclaration and narrowing the local against the base's declared type:
the `instanceof` is then a real check, it proves the accessor's declared return type, and the
property stays exactly as the base class owns it. The accessor's docblock records all of this. The
ticket said "the requirement is the outcome, not a shape" and the outcome is met — **PHPStan level 6
reports no errors at all** on `src/FontPluginManager.php`, where it reported `isset.property` before.

**Verification run (not the verify gate — these are the ticket's own criteria).**

```
ddev phpunit web/modules/contrib/neo_font/tests/src
  OK (72 tests, 362 assertions)

ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon --level=6 \
  web/modules/contrib/neo_font/src/FontPluginManager.php
  [OK] No errors

ddev exec vendor/bin/phpcs --standard=Drupal,DrupalPractice web/modules/contrib/neo_font
  (no output)
```

The four kernel tests build `plugin.manager.neo_font` out of a real container, so the edited service
definition and the edited constructor are proved to agree by more than the reflection assertion.

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 01
CHANGED web/modules/contrib/neo_font: neo_font.services.yml src/FontPluginManager.php tests/src/Unit/FontPluginManagerDependenciesTest.php tests/src/Unit/FontDeclarationDropTest.php tests/src/Unit/FontPluginManagerSelectorCollisionTest.php tests/src/Unit/GoogleFontUrlTest.php
MESSAGE web/modules/contrib/neo_font: ♻️ refactor(font): stop injecting what the font manager never reads
NOTES: Deviation recorded in the ticket — the discovery property was deleted rather than annotated nullable, because a nullable annotation is not covariant with the base plugin manager's and merely swaps one level-6 finding for another; narrowing a local instead leaves PHPStan level 6 clean on the file, and three sibling unit tests lost the two removed mocks because this plan landed fourth rather than first.
```

### Attempt 1 — verifier

```
VERIFIED 01: GATE lint: PASS · GATE unit: PASS — 3 requirements, each observed red then green; full neo_font suite OK (72 tests, 362 assertions) · PRECOMMIT: ok
```

Verifier note (outside this ticket's scope, and ticket 02's subject): the module skill file and its
site copy still describe the deleted `public://neo-fonts` property as "commented out".
