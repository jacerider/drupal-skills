# 02 — The stylesheet refuses camelCase names and array values

**Blocked by:** 01 (`neo_theme` declares every utility in CSS)
**Target:** neo_build
**Tier:** unit
**Status:** complete

## What to build

The flat declaration rule, enforced. `TailwindStylesheet::addRule()` is the one gate every rule passes
through — info-file data and build event subscriber data alike — so the check lives there and a
subscriber passing a camelCase name or an array value is caught on exactly the same terms as an info
file.

**What is refusable.** A property name containing an uppercase letter, *unless* it begins `--`:
custom properties are case-sensitive and are the caller's business. A property value that is an array.
Everything else passes through as before, vendor-prefixed names such as `-webkit-font-smoothing`
included.

The stylesheet throws `\InvalidArgumentException`, and its message names the **selector** and the
**key**, because those are the two things the caller needs to find the declaration. The extension is
not knowable here — that is ticket 03's job, and it needs this throw to catch.

Make the check an assertion the class owns and `addRule()` calls, rather than inline code inside
`addRule()`. Ticket 03 calls the same assertion from the preparer, and the rule must have one
definition; two copies drifting apart is the failure that would put a form back in the state this
plan is removing.

**The docblock moves with the behaviour.** The class docblock's "Basic usage" example currently
teaches both refused forms — a `borderRadius` key annotated "Will become 'border-radius'", and a
`'&:hover'` nested array. Replace it with an example that works, and state the flat declaration rule
where a reader of the class meets it. Do this here rather than leaving it to 05: after this ticket
the class documents behaviour it no longer has.

Do not touch the machinery itself. `convertPropertyName()`, `processNestedProperties()`,
`normalizeNestedSelector()` and `formatRule()`'s recursion stay exactly where they are and become
unreachable — that is what makes 04 a deletion of dead code rather than a second behaviour change.

**Do not edit `TailwindStylesheetCharacterisationTest`.** The new cases go in a new test class beside
it. That suite excludes camelCase and nesting by construction, and its value across this plan is that
it stays unedited.

## Acceptance criteria

- [x] it rejects a property name containing an uppercase letter
- [x] it rejects a property value that is an array
- [x] it accepts a custom property whose name contains an uppercase letter
- [x] it accepts a vendor-prefixed property name
- [x] its message names the selector and the key
- [x] the class docblock states the flat declaration rule, and its usage example carries neither a
      camelCase property name nor a nested selector

## Verification notes

The site's own build must still pass after this lands, and that is only true because 01 removed the
last declarations that would trip it — a prepare (`ddev drush neo front`) is a cheap sanity check
that the refusal is live and that nothing on this site reaches it. Verified while writing this plan:
the only `neo:` blocks on the site carrying `utilities:` are the three 01 empties, and the two
subscribers that add rules — `neo_icon` and `neo_color` — pass kebab-case, `--`-prefixed and
`-webkit-`-prefixed names with no array values.

## Red evidence

Observed by running the new `TailwindStylesheetFlatDeclarationsTest` against the unmodified
`TailwindStylesheet` — the test file added, no implementation written yet:

```
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.
FFF..F.                                                             7 / 7 (100%)

There were 4 failures:

1) …TailwindStylesheetFlatDeclarationsTest::testRejectsCamelCasePropertyName
Failed asserting that exception of type "InvalidArgumentException" is thrown.

2) …TailwindStylesheetFlatDeclarationsTest::testRejectsArrayPropertyValue
Failed asserting that exception of type "InvalidArgumentException" is thrown.

3) …TailwindStylesheetFlatDeclarationsTest::testMessageNamesSelectorAndKey
Expected an \InvalidArgumentException.
/var/www/html/web/modules/contrib/neo_build/tests/src/Unit/TailwindStylesheetFlatDeclarationsTest.php:57

4) …TailwindStylesheetFlatDeclarationsTest::testRefusalCoversUtilities
Failed asserting that exception of type "InvalidArgumentException" is thrown.

FAILURES!
Tests: 7, Assertions: 8, Failures: 4.
```

| Requirement | Test | Before the implementation |
|---|---|---|
| rejects an uppercase property name | `testRejectsCamelCasePropertyName` | **red** — no exception thrown |
| rejects an array value | `testRejectsArrayPropertyValue` | **red** — no exception thrown |
| the message names the selector and the key | `testMessageNamesSelectorAndKey` | **red** — no exception thrown |
| the refusal covers `addUtility()` | `testRefusalCoversUtilities` | **red** — no exception thrown |
| accepts a `--` name carrying an uppercase letter | `testAcceptsCustomPropertyWithUppercaseLetter` | **green already** — a guard against over-refusal, not a TDD requirement |
| accepts a vendor-prefixed name | `testAcceptsVendorPrefixedPropertyName` | **green already** — same |
| flat data still passes, `apply` included | `testAcceptsFlatDeclarations` | **green already** — same |

The last three assert behaviour that already existed and were green on the first run. They are
recorded here as guards rather than claimed as red, because their job is to prove the new refusal
does not over-reach.


## Verification record

**The assertion.** `TailwindStylesheet::assertFlatDeclarations(string $selector, array $properties)`
— public and static, so ticket 03's preparer can call the same definition without an instance.
`addRule()` calls it first, which covers `addUtility()` too since that routes through `addRule()`.
Refuses an array value, and a property name carrying an uppercase letter unless it begins `--`.
Both messages name the selector and the key and carry the import-entrypoint remedy, so a
subscriber hitting the throw directly is told the fix; ticket 03 adds the extension in front.

**The machinery is untouched.** `convertPropertyName()`, `processNestedProperties()`,
`normalizeNestedSelector()` and `formatRule()`'s recursion are exactly as they were, and are now
unreachable — which is what leaves ticket 04 a deletion of dead code rather than a second
behaviour change.

**`TailwindStylesheetCharacterisationTest` was not edited** — confirmed against git, not asserted.

**Live check on this site.** `ddev drush neo front` completes with `Prepare Success` across all 16
extensions and leaves the tree clean, so the refusal is live and nothing on this site reaches it —
true only because ticket 01 moved the last declarations that would have tripped it.

**Gates.** `phpcs` (Drupal, DrupalPractice) clean on both changed files. `phpstan` clean, analysing
2/2 files — and `./web/modules/contrib/neo_build` is in the generated `phpstan.neon` `paths:` list,
so this is a real pass over real files, not a silent one. Full module suite: 84 unit + 38 kernel
tests, all passing.

**Mechanical red-green check.** With `src/Generator/TailwindStylesheet.php` stashed and the test
file kept, the four refusal tests fail; with it restored they pass. Both directions observed, not
inferred.
