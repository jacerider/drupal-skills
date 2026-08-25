# Spec: The font derivations get a test suite

**Plan:** `neo-font-test-suite`
**Created:** 2026-08-23
**Status:** ready
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 3 — "Nine behaviour-bearing
units, zero tests, three past bug fixes in them". Resumed through `/drupal-spec` in candidate-entry
mode with `--auto`, in a `/drupal-backlog` batch: six frontier rounds, no user present, every
must-answer question resolved to its recommendation and recorded under **Assumed decisions**.

## Problem Statement

`neo_font` has never had a test. It is a small module whose logic is almost entirely string
derivation and declaration validation — the two things a unit test is cheapest at and a human
reviewer is worst at — and three of its last fifteen commits are fixes to exactly that code: the
wrong key used to instantiate a font plugin, a font face's `display` key silently ignored, and a
missing settings schema. Each was found by a site, not by a test.

The scan counted nine behaviour-bearing units. **Definition processing** carries six refusal paths
and three derivations (the definition id, the label, the font selector). **Generic resolution**
resolves one definition's generic through another and natural-sorts the whole set, which is the
order every consumer then sees. `FontDefault` builds the **font stack**, merges **font faces** on a
five-part key, and renders the admin preview. The **Google font link** is composed from every
Google definition and attached on every page render. None of it is covered.

Two plans already written this cycle add the module's first tests, and between them they reach
exactly one of the nine units. `neo-font-role-resolver` covers both build subscribers (and its own
new resolver, which is not one of the nine). `neo-font-selector-collision` covers the new
selector–role collision report and, beside it, the existing refusal of an id equal to a font role
name. Everything else — eight units, including the whole of local-font processing and everything
`FontDefault` does — is still uncovered, and there is still no harness those plans' successors can
extend: no fixture extension declaring fonts a test controls, and so no way to exercise discovery
at all.

## Solution

Give the module the test suite the other candidates change under, and the harness that suite needs.

A **font fixture module** — with a companion test theme — declares a controlled set of font
definitions: a generic, a Google font with a spec, and a local font with a real file on disk. That
is what makes discovery, **generic resolution** and local-font processing reachable from a test at
all, because all three are about what *extensions* declared.

On top of it, coverage of the eight units the two sibling plans do not reach, split by what each
one actually needs to run: the pure derivations are exercised against objects the test constructs,
and anything that needs a real extension list, a real `base_path()` or a real container is
exercised in a kernel test against the fixtures.

The suite characterises what the module does today. It changes no production code, so a site's
build emits exactly what it emitted before, and a behaviour that turns out to be wrong is recorded
as a new backlog candidate rather than repaired inside a plan whose value is that it has no
production diff.

## User Stories

1. As a Neo maintainer, I want the six refusal paths in **definition processing** covered, so that
   a change to what a font declaration may contain cannot quietly stop refusing something.
2. As a Neo maintainer, I want the definition id, label and **font selector** derivations covered,
   so that the underscore-to-hyphen rule the module's history already tripped over is pinned.
3. As a Neo maintainer, I want local-font processing covered — provider resolution for a module and
   for a theme, its three refusals, and the source rewriting — so that a theme shipping a wrong path
   is a known, tested outcome rather than a discovery.
4. As a Neo maintainer, I want **generic resolution** and the natural label sort covered, so that
   the order every consumer sees stops being an accident nobody asserts.
5. As a Neo maintainer, I want **font face** merging covered, including the `display` key whose
   omission was a shipped bug, so that the same regression cannot happen twice.
6. As a Neo maintainer, I want the **font stack** and the admin preview covered, so that the two
   things a site builder actually looks at are verified without opening a browser.
7. As a Neo maintainer, I want the **Google font link** covered — the URL composition and the three
   head links — so that the module's only page-render behaviour has a test.
8. As a Neo maintainer, I want a **font fixture module** in the repository, so that the next plan
   that changes what a declaration may contain extends a harness instead of building one.
9. As a site builder, I want this plan to change nothing my site runs, so that the safety net can
   land without a release note.

## Implementation Decisions

**This plan writes tests and fixtures only.** No file under `src/`, no `.module`, no service
definition, no YAML a site discovers, no README. That property is the plan's whole value: it is the
net the other `neo_font` candidates change under, and a plan that also repaired behaviour would
have to be reasoned about as a behaviour change. Where a test reveals a genuine bug, the test
records the current behaviour and the bug is written up as a new candidate in
`docs/improvements/neo_font.md` — not fixed here.

**Two known oddities are pinned deliberately, not fixed.** The **font face** merge key is family,
weight, style, display and unicode range; the three override properties sit outside it, so two
faces differing only in an override merge and the first one's overrides win. And `display` honours
a legacy `swap` key as an alias before falling back to `swap` as a value. Both are recorded in
`CONTEXT.md` and asserted as they stand.

**What this plan owns, unit by unit.** Of the nine the scan enumerated:

- **covered by `neo-font-role-resolver`** — both build subscribers. Not touched here.
- **partly covered by `neo-font-selector-collision`** — definition processing, for the new
  selector–role collision report and the existing refusal of an id equal to a role name. This plan
  covers the rest of that method: the three refusals (no family, no font type, an unsupported font
  type), the three derivations (id, label, selector), and the branch that returns a generic
  definition without local processing.
- **owned entirely here** — local-font processing, generic resolution and the label sort, the
  Google URL composition, the font stack, font-face merging, the admin preview, and the page
  attachment that adds the Google font link.

**The tier split follows what each unit needs to run, not a preference.** Everything reachable from
objects a test constructs is a unit test. Three things are not reachable that way and are kernel
tests: generic resolution and the sort sit behind a protected method that builds its own YAML
discovery over the real extension list; local-font processing calls `base_path()`, which is
bootstrap global state; and the page attachment resolves the plugin manager out of the container
inside a procedural hook. Forcing those three into unit tests would mean reflection, a hand-required
`.module` file and a stubbed global — three ways of testing the harness instead of the code. Both
are the site contract's `unit` tier; the distinction is PHPUnit's, not the contract's.

**How the manager is reachable from a unit test.** Definition processing is public and takes the
definition by reference, so it is called directly. The Google URL reads the manager's definitions,
which are served from its cache backend before discovery is ever consulted — so a stubbed cache
backend is the whole fixture. The class is `final`, so no test subclass exists and none is needed.
Its two constant lists reach the translation service, so the unit tests supply a translation stub.

**The fixture extensions.** One hidden test module and one test theme, following the module fixture
convention the sibling Neo packages already use (`tests/modules/`, `tests/themes/`, `package:
Testing`, `hidden: true`). Between them they declare a generic, a Google font carrying a `spec`, a
local font provided by the module, a local font provided by the theme, and labels chosen so that
the natural sort has something to prove. The local faces point at real files that exist on disk;
the check the module performs is existence, not parsing, so an empty placeholder carrying the right
extension is the honest fixture and a real font binary would be dead weight in the repository.

**Malformed declarations are not shipped in the fixture.** A fixture declaring a font that fails
definition processing would take down every kernel test that calls for definitions, since one bad
declaration throws out of the whole discovery pass. The refusals are exercised by calling
definition processing directly with a hand-built definition whose provider is the fixture — which
is also the only way to reach the "provider is neither a module nor a theme" path, since a
definition discovered from an extension always has a real one.

**The kernel module list is the smallest set that lets `neo_font`'s container compile.** Two things
force it wider than the module's own dependency line: the settings repository service inherits from
`neo_settings`, and both build subscribers name `neo_build` classes from a static method the
container calls at compile time even though the info file declares no dependency on `neo_build`.
That undeclared dependency is a real finding and is recorded in the backlog rather than fixed here.

**No `phpunit.xml` suite.** The site's PHPUnit configuration declares no `neo_font` suite and this
plan does not add one; the suite runs by path, which is the site contract's stated pattern for a
module without one and what both sibling plans do. Adding a suite is a site-repo edit that would
put a second repository in every one of these tickets for no verification gain.

**No production type annotations.** The sibling plans fold array-shape annotations into the
production files they touch. This plan touches none, so there is nothing to fold; the test and
fixture files are written typed from the start.

**Repository.** `neo_font` alone. The site repo carries only this plan's files and the glossary
additions this spec made.

## Testing Decisions

The whole plan is the site contract's **unit** tier — it is PHP behind real seams, and the tier's
gate is `ddev phpunit`. Nothing here reaches exported config, so no ticket carries an expected
config objects list, and nothing is visual.

- **Run by path:** `ddev phpunit web/modules/contrib/neo_font/tests/src`. No `phpunit.xml` edit.
- **Location and convention:** the module's own `tests/src/Unit/` and `tests/src/Kernel/`, fixtures
  under `tests/modules/` and `tests/themes/`, group attribute naming the module, one test method per
  acceptance criterion with the criterion in its docblock. That is the convention the sibling Neo
  packages already carry and the convention `neo-font-role-resolver` establishes in this module; this
  plan adopts it rather than inventing a second one.
- **Unit tier covers:** definition processing's three remaining refusals, its three derivations and
  its generic branch; the font stack; font-face merging; the admin preview; and the Google URL
  composition. None needs a container or a database.
- **Kernel tier covers:** discovery over the fixture extensions — that every declared font is found,
  that generic resolution replaces a named generic with its fallback stack, that a generic font's own
  stack is left alone, and that definitions come back in natural label order; local-font processing
  for both a module provider and a theme provider, its three refusals, and the source rewrite; and
  the page attachment that adds the Google font link, including the case where no Google font is
  declared and nothing is attached.
- **Not covered, deliberately.** The two constant lists — the supported font types and the font role
  list — get no criterion of their own. They are constants rather than behaviour, which is why the
  scan did not count them among the nine, and both are already exercised through the refusals that
  read them.
- **Beyond unit.** No `visual` ticket and no build gate claim: this plan changes nothing that reaches
  a stylesheet, so there is nothing rendered to look at that was not there before.
- **Lint.** Nothing to fold. The gate has PHP to analyse — the test and fixture files — and they are
  written to pass it; no ticket carries a level-6 criterion, because no production file changes.

## Out of Scope

- **Both build subscribers** (backlog candidate 1's unit 8). `neo-font-role-resolver` covers them
  against a mocked resolver, and re-covering them here would assert the same payloads twice against
  a shape that plan is in the middle of changing.
- **The selector–role collision report and the id refusal beside it** (candidate 2). Covered by
  `neo-font-selector-collision` ticket 01. This plan's definition-processing tests cover the rest of
  the method and stop at that guard.
- **Any production change at all** — including the two characterised oddities, the `neo_build`
  dependency the info file does not declare, the unused `$delta`, and the dead injected services
  (candidate 6). Each is recorded, none is touched.
- **Relocating discovery-time throws** (candidate 4). The refusals are tested where they throw
  today. When that candidate moves them, it moves their tests with them, which is the point of
  having them.
- **The settings plugin** (candidate 5) and **the page-attachment relocation** (candidate 7). The
  settings plugin is not one of the nine units; the page attachment is tested as it stands, and a
  plan that later moves it inherits the test.
- **A module-wide type-coverage sweep** (candidate 8). Folded per file by the plans that touch
  production files; this one touches none.
- **A `neo_font` suite in the site's PHPUnit configuration.** See Implementation Decisions.
- **Functional or browser coverage.** The admin font settings form and the rendered `<head>` are
  reachable by browser, but nothing here changes either, and the units in question are all reachable
  more cheaply.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that would
force a rewrite if wrong.

1. **Does this plan change production code, or only add tests?** Taken: tests and fixtures only.
   Reason: the backlog's own framing is that this is the safety net the other candidates change
   under, and a plan with no production diff can land beside any of them.
2. **What happens when a test reveals a bug?** Taken: characterise the current behaviour and open a
   new backlog candidate. Reason: fixing it inside a test-only plan destroys the property in
   decision 1 and puts a behaviour change into a plan with no release note.
3. **Which of the nine units does this plan own?** Taken: eight — everything except both build
   subscribers, minus the two definition-processing behaviours `neo-font-selector-collision` pins.
   Reason: those two plans are already written; duplicating their coverage is cost without a claim.
4. **Unit or kernel for each unit?** Taken: kernel for generic resolution and the sort, local-font
   processing, and the page attachment; unit for everything else. Reason: those three need the real
   extension list, `base_path()` and the container respectively, and forcing them into unit tests
   tests the scaffolding instead of the code.
5. **Does the plan create fixture extensions?** Taken: yes — one hidden test module and one test
   theme. Reason: discovery, generic resolution and provider resolution are about what extensions
   declared, and neither can be reached without one; the theme exists because the theme-provider
   branch of local processing is the real case on this site.
6. **Does the local fixture ship a real font binary?** Taken: no — an empty placeholder with the
   right extension. Reason: the module checks existence, not parseability, so a binary would be
   untested weight in a shared repository.
7. **Do the fixtures declare malformed fonts for the refusal tests?** Taken: no — refusals are
   exercised by calling definition processing directly with hand-built definitions. Reason: one bad
   declaration throws out of the whole discovery pass and would break every other kernel test in the
   module.
8. **Does the plan add a `neo_font` suite to the site's PHPUnit configuration?** Taken: no, run by
   path. Reason: it is the contract's stated pattern for a module without one, and it is what both
   sibling plans do; adding one drags the site repo into every ticket.
9. **Does the plan follow the sibling plans' test conventions or set its own?** Taken: follow —
   directory layout, group attribute, criterion-per-method, and run-by-path all as
   `neo-font-role-resolver` establishes them. Reason: a second convention in one module is a cost
   with no benefit, and that plan lands first.
10. **Do the two constant lists get their own tests?** Taken: no. Reason: they are constants, not
    behaviour, which is why the scan did not count them; the refusals that read them cover them.
11. **How many tickets, and where do the seams fall?** Taken: five — the fixtures plus discovery,
    local-font processing, definition processing, the font plugin's own three methods, and the Google
    font link. Reason: each is one class's worth of behaviour at one tier, sized to a fresh context,
    and none exceeds seven criteria.
12. **Which repository?** Taken: `neo_font` alone. Reason: nothing reaches site config, a theme, a
    custom module or the site's PHPUnit configuration.

## Further Notes

**Run this plan last, after both sibling `neo_font` plans.** Not a ticket-level dependency — no
ticket here blocks on a ticket there, and the two orderings both produce working trees — but the
ordering is worth respecting for one concrete reason: `neo-font-selector-collision` adds a
**seventh constructor argument** to the font plugin manager, a logger channel. Every unit test this
plan writes against that manager constructs it, so tests written before that plan lands have to be
edited when it does. Writing them afterwards costs nothing. The recommended order is therefore
`neo-font-role-resolver`, then `neo-font-selector-collision` (that plan's own note asks for the same
first step), then this one.

**If the definition-processing tests find a class already there.** `neo-font-selector-collision`
ticket 01 adds unit coverage of the same method. Where a test class covering definition processing
already exists, this plan's criteria join it rather than opening a second class over the same seam;
where it does not, this plan creates it. Nothing else in this plan overlaps a file either sibling
plan touches.

**What this plan deliberately does not inherit.** `neo-font-role-resolver` adds `getSelector()` to
the font interface and reorders emission. Neither reaches anything covered here: the font stack, the
faces and the preview all read the plugin definition directly, and no test in this plan asserts an
emission order. So this plan is correct whether that one has landed or not — the ordering above is
about editing cost, not correctness.

**Two findings for the backlog, not for this plan.** First, `neo_font.info.yml` declares a
dependency on `neo` only, yet both build subscribers name `neo_build` classes from a static method
the container calls at compile time; the module works on every site because `neo` depends on
`neo_build` transitively, but the declaration is missing and a kernel test has to name `neo_build`
explicitly. Second, the font-face merge key excludes the three override properties, so two faces
differing only in an override silently merge. Both are recorded here and belong in the next scan of
`docs/improvements/neo_font.md`; neither is fixed by a test-only plan.

**No ADR.** Two decisions were weighed for one. The **tests-only, characterise-don't-fix** rule is
surprising without context (criterion 2 — a test that pins a behaviour its author believes is wrong
reads as an oversight) and a genuine trade-off (criterion 3 — fixing inline was available and
cheaper in the moment), but it fails criterion 1, hard to reverse: the fix is a later commit and
nothing is locked. The **kernel-over-unit split** fails criterion 2 outright — it is forced by
`base_path()`, a protected discovery method and a procedural hook, and any reader who opens the code
reaches the same three conclusions. Both reasons live in this spec and in `CONTEXT.md` instead.

**Glossary.** `CONTEXT.md`'s Fonts section gains **definition processing**, **generic resolution**,
**Google font link** and **font fixture module**, and its **font face** entry is sharpened to name
the merge key explicitly and to record what sits outside it. Everything else this spec uses — font
definition, font type, font role, font selector, font stack, selector–role collision, role map, role
resolver — was added by the two sibling specs and is used unchanged.

**Branch, for pre-flight only.** The `neo_font` checkout sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract
lists the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem —
`pkg work neo_font`, or a deliberate decision to target the feature branch — and it is recorded here
so the run does not rediscover it. No planning decision depends on it.
