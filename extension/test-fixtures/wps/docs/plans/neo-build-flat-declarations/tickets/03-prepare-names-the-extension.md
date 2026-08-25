# 03 — Prepare names the extension at fault

**Blocked by:** 02 (The stylesheet refuses camelCase names and array values)
**Target:** neo_build
**Tier:** unit
**Status:** complete

## What to build

A refusal that names the extension at fault. The stylesheet's message carries the selector and the
key; on a site with thirty extensions that is not enough to act on, and the failure this whole plan
exists to prevent — a new `neo_build` meeting an old base theme — is exactly the case where the
reader does not already know which extension declared the offending line.

**Where the check goes, and why it is not a catch around the generator.** `addRule()` is called from
`TailwindCssGenerator::generate()`, which the preparer runs after every extension has been read into
the collection and gone out of scope. A `try` around the generator loop would catch the throw and be
able to name nothing. The place that knows whose data it is reading is `Preparer::addExtension()`,
where `getTailwindInfo()` is walked into the collection — so the preparer calls the same assertion
ticket 02 gave the stylesheet, per extension, there, catches the `\InvalidArgumentException` and
rethrows it with the extension named. The stylesheet's own throw stays as the last gate, for a build
event subscriber, which no extension name describes.

**The message carries four things:** the extension, the selector, the key, and the remedy — write the
property kebab-case, or move the rule to an import entrypoint.

**Prepare fails.** It does not add a notice and continue. A build that cannot emit correct CSS must
not emit a build, and a warning is precisely what produced the situation this plan is undoing: a
green build shipping form controls with no styling.

**The fixture.** `PreparerTest` already runs the real preparer against the `neo_build_test` fixture
module and its theme in a temporary project root, which makes a real end-to-end assertion on the
message possible. The bad declaration must not reach the existing fixtures: `neo_build_test` and
`neo_build_test_theme` are installed for every test in that class, and a camelCase utility on either
would fail every other prepare assertion with it. Give the bad declaration its own fixture, installed
by this test alone.

## Acceptance criteria

- [x] it names the extension, the selector and the key when an info file declares a camelCase
      property name
- [x] it names the extension when an info file declares an array value
- [x] its message says to write the property kebab-case or move the rule to an import entrypoint
- [x] prepare fails rather than completing with a notice
- [x] every existing `PreparerTest` assertion still passes, because no existing fixture carries the
      bad declaration

## Red evidence

Observed by running the four new `PreparerTest` methods against the two new fixtures, with the
preparer unmodified — ticket 02's stylesheet throw in place, but nothing calling it per extension:

```
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.
FF.F                                                                4 / 4 (100%)

There were 3 failures:

1) …PreparerTest::testRefusesCamelCasePropertyNameAndNamesTheExtension
Failed asserting that 'Tailwind rule "@utility neo-build-test-camel" declares the property
"borderRadius" with an uppercase letter. Tailwind data in an info file is flat: write the property
name in kebab-case, or move the rule to an import entrypoint.' contains "neo_build_test_camel".

2) …PreparerTest::testRefusesAnArrayValueAndNamesTheExtension
Failed asserting that 'Tailwind rule "@utility neo-build-test-nested" gives the key "&:hover" an
array value. Tailwind data in an info file is flat: move a rule that needs a nested selector, a
state or a pseudo-element to an import entrypoint.' contains "neo_build_test_nested".

3) …PreparerTest::testPrepareFailsRatherThanCompletingWithNotice
Failed asserting that file "/tmp/neo_build_preparer_ck2838of/neo.json" does not exist.

FAILURES!
Tests: 4, Assertions: 6, Failures: 3.
```

| Requirement | Test | Before the implementation |
|---|---|---|
| names the extension, selector and key on a camelCase name | `testRefusesCamelCasePropertyNameAndNamesTheExtension` | **red** — the throw fires, but names no extension |
| names the extension on an array value | `testRefusesAnArrayValueAndNamesTheExtension` | **red** — same |
| prepare fails rather than completing | `testPrepareFailsRatherThanCompletingWithNotice` | **red** — `neo.json` had already been written when the throw came |
| the message carries the remedy | `testTheRefusalCarriesTheRemedy` | **green already** — ticket 02 put the remedy in the stylesheet's own message |

Two things the red run settled, both of which shaped the fix:

- **The stylesheet's throw is real but late.** It comes out of `TailwindCssGenerator::generate()`,
  long after the extension went out of scope, and it names the *generated* selector
  (`@utility neo-build-test-camel`). The preparer's own check names the selector as the info file
  wrote it (`.neo-build-test-camel`), which is the form the author has to go and find.
- **`neo.json` was already on disk.** The throw came after the first artifact was written, so
  "prepare fails" was not yet true in the sense that matters. Asserting on the artifact, not just
  the exception, is what makes that visible.

`testTheRefusalCarriesTheRemedy` is recorded as green-from-start rather than claimed as red: the
remedy wording landed with ticket 02's message, and this test pins it against a later edit.


## Verification record

**Where the check went.** `Preparer::assertFlatTailwindData()`, called from the
`getTailwindInfo()` loop in `addExtension()` — the one place that still knows whose data it is
reading. It delegates to ticket 02's `TailwindStylesheet::assertFlatDeclarations()`, catches the
`\InvalidArgumentException` and rethrows it with the extension and the `neo:` key in front,
chaining the original as `$previous`. One rule, one definition, two call sites.

Only `components` and `utilities` are checked: `theme` is custom properties, `variants` is a
selector list, and `base` is dropped by the collection — none is a selector-to-properties map.
The stylesheet's own throw stays the last gate, for a build event subscriber, which no extension
name describes.

**The composed message**, verified against the real assertion:

```
The extension "neo_build_test_camel" declares Tailwind data that is not flat, under
"neo: utilities:". Tailwind rule ".neo-build-test-camel" declares the property "borderRadius"
with an uppercase letter. Tailwind data in an info file is flat: write the property name in
kebab-case, or move the rule to an import entrypoint.
```

All four things the ticket asked for: the extension, the selector, the key, and the remedy. Note
the selector is `.neo-build-test-camel` — the form the info file wrote — where the stylesheet's
late throw could only say `@utility neo-build-test-camel`.

**The fixtures.** Two new modules under `modules/neo_build_test/modules/`,
`neo_build_test_camel` and `neo_build_test_nested`, one refused form each. Neither is in
`PreparerTest::$modules`; each test installs the one it needs through the module installer, so no
existing assertion in that class ever sees a bad declaration. All 13 `PreparerTest` tests pass —
the 9 that existed and the 4 new ones.

**Gates.** `phpcs` (Drupal, DrupalPractice) clean; two test method names were rejected for
consecutive capitals (`…RefusesACamelCase…`, `…WithANotice`) and renamed, and the red run above
was re-observed under the corrected names rather than left describing methods that no longer
exist. `phpstan` clean over 2/2 files. Full module suite: 126 tests, 411 assertions, all passing.

**Mechanical red-green check.** With `src/Preparer.php` stashed and the tests and fixtures kept,
the three requirement tests fail; restored, all 126 pass.
