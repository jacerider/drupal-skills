# 04 — Delete the conversion machinery

**Blocked by:** 02 (The stylesheet refuses camelCase names and array values)
**Target:** neo_build, wps (site)
**Tier:** unit
**Status:** complete

## What to build

The removal the plan is named for. With 01 having migrated the only consumer and 02 having made both
forms unreachable, four pieces of `Generator/TailwindStylesheet` are dead code and go:

- `convertPropertyName()` — with its `&` and `:` guards, which were already unreachable, because a
  key containing either is an array value routed to the nested branch before the converter sees it.
- `processNestedProperties()` — `addRule()` stores the properties it is given, and stores no nested
  rules.
- `normalizeNestedSelector()` — including its `:hover` → `&:hover` prefixing, which never had a live
  consumer, every nested key in `neo_base` having started with `&` already.
- The recursion in `formatRule()` — it emits one rule and does not descend.

Property names are emitted verbatim after this; the class does nothing at all to one.

**Everything else in the class is untouched.** The rule storage, the comparator and its
`APPLY_WEIGHT`, the `@theme` block, the layer handling and the emit order stay exactly as they are.
This plan changes what the stylesheet accepts, not what it renders.

**`TailwindStylesheetCharacterisationTest` is not edited.** It was written to survive removals
untouched and excludes both removed capabilities on purpose, so an unedited green run is the proof
that the deletion changed nothing for flat data. An edit to that file in this ticket is a behaviour
change wearing a green tick.

## Acceptance criteria

- [x] `convertPropertyName()`, `processNestedProperties()` and `normalizeNestedSelector()` are gone,
      and nothing calls them
- [x] `addRule()` stores no nested rules and `formatRule()` emits one rule without recursing
- [x] a property name reaches the emitted CSS verbatim
- [x] `TailwindStylesheetCharacterisationTest` passes unedited
- [x] a full deploy reproduces both scopes' `dist/` byte-identical to what ticket 01 committed

## Verification notes

The last criterion is the end-to-end proof and the reason this ticket runs a build at all: after 01,
no data on this site takes the deleted paths, so deleting them must change no emitted byte. A `dist/`
that moves here means the deletion changed output for flat data, which is a failure, not a diff to
review.

The site is a target because that deploy could stamp `config/neo_build.info.yml` or rewrite another
tracked build output. The expectation is that it changes nothing there; a target is permission, not
obligation, and a run that finds an unexpected rewrite it may not commit would stall.

Never finish on a single-scope build.

## Red evidence

A deletion has no new behaviour to drive out, so the requirement that can be observed red is the
**absence** — the methods being gone, and the stored rule no longer carrying a nested bucket.
Observed with the machinery still in place:

```
PHPUnit 11.5.56 by Sebastian Bergmann and contributors.
FF.                                                                 3 / 3 (100%)

There were 2 failures:

1) …TailwindStylesheetFlatDeclarationsTest::testTheConversionMethodsAreGone
TailwindStylesheet::convertPropertyName() should have been deleted.
Failed asserting that true is false.

2) …TailwindStylesheetFlatDeclarationsTest::testAddRuleStoresNoNestedRules
Failed asserting that an array does not have the key 'nestedRules'.

FAILURES!
Tests: 3, Assertions: 7, Failures: 2.
```

| Requirement | Test | Before the deletion |
|---|---|---|
| the three methods are gone and nothing calls them | `testTheConversionMethodsAreGone` | **red** — all three still existed |
| `addRule()` stores no nested rules | `testAddRuleStoresNoNestedRules` | **red** — the stored rule still carried `nestedRules` |
| a property name reaches the CSS verbatim | `testPropertyNamesAreEmittedVerbatim` | **green already** — see below |

`testPropertyNamesAreEmittedVerbatim` was green before the deletion and is recorded as a guard,
not claimed as red. That is the point of the ticket rather than a gap in it: with ticket 02's
refusal in place, every name that can still get in is one `convertPropertyName()` returned
untouched, so the deletion must not change a byte. The test pins that both before and after.


## Verification record

**What went.** `convertPropertyName()`, `processNestedProperties()` and
`normalizeNestedSelector()` are deleted outright; `addRule()` stores `$properties` directly with
no `nestedRules` bucket; `addRuleToStorage()` no longer defaults that key; `formatRule()` no
longer descends. Zero references to any of the four remain anywhere in `web/` — checked across
every PHP file in `web/modules/contrib`, `web/themes` and `web/modules/custom`, not just this
class.

Two docblocks were corrected with the behaviour rather than left describing it: `formatRule()`
said "Format a single CSS rule with nested rules", and its `// Add regular properties first`
comment implied something followed. Everything else in the class — rule storage, the comparator
and `APPLY_WEIGHT`, the `@theme` block, layer handling, emit order — is untouched.

**`TailwindStylesheetCharacterisationTest` passes unedited**, confirmed against git rather than
asserted. That is the proof the ticket was built on: the suite excludes camelCase and nesting by
construction, so an unedited green run means the deletion changed nothing for flat data.

**The end-to-end proof.** A full `ddev npm run deploy` after the deletion leaves the site tree
**completely clean** — both scopes' `dist/` byte-identical to what ticket 01 committed, the
generated `tailwind.neo.css` unchanged, and `config/neo_build.info.yml` not stamped. So the site
target produced no commit for this ticket, which is the outcome the ticket predicted: a target is
permission, not obligation.

**Gates.** `phpcs` (Drupal, DrupalPractice) clean. `phpstan` clean over 2/2 files. Full module
suite: 129 tests, 420 assertions, all passing.

**Mechanical red-green check.** With `src/Generator/TailwindStylesheet.php` stashed — the
machinery back in place — `testTheConversionMethodsAreGone` and `testAddRuleStoresNoNestedRules`
fail; restored, all 129 pass.

**One thing deliberately not fixed.** `addUtility()` documents `@return $this` against a declared
`self`, which the IDE flags. It predates this ticket, is not part of the machinery being removed,
and both linters pass over it; correcting it here would be scope creep inside a deletion.
