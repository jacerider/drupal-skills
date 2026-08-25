# Spec: The font plugin manager stops advertising a filesystem role

**Plan:** `neo-font-dead-injections`
**Created:** 2026-08-23
**Status:** ready
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 6 — "Two injected services
and a directory property that nothing reads". Resumed through `/drupal-spec` in candidate-entry mode
with `--auto`, in a `/drupal-backlog` batch: five frontier rounds, no user present, every
must-answer question resolved to its recommendation and recorded under **Assumed decisions**.

## Problem Statement

The **font plugin manager** asks the container for a file system and a file URL generator, assigns
both to properties, and reads neither — anywhere, ever. It also declares a directory,
`public://neo-fonts`, that appears in exactly one place: a commented-out line that would have
deleted it. All three are the residue of a local-font-copying step that was removed without taking
its dependencies with it, and the module has been serving local fonts straight from the declaring
extension's path ever since.

The cost is not performance, it is what the class claims to be. Anything reading its constructor
concludes the manager has a filesystem role — that it writes font files somewhere, that
`public://neo-fonts` is a directory the site maintains — and none of that is true. The module's own
skill file has to spend a sentence warning a reader off the property. The container carries two
service references that exist only to be discarded.

Three loose findings sit in the same class and in the same three edits' way. The commented-out block
carries an orphaned `@var` docblock that PHPStan attributes to the assignment below it
(`varTag.differentVariable`). The redeclared discovery property is annotated as never null while the
method that builds it tests it with `isset()` (`isset.property`). And the module's single phpcs
warning in its entirety is a `foreach` in local-font processing binding a `$delta` it does not use.
None is a bug; all three are noise in the exact lines this deletion opens.

## Solution

Delete what nothing reads. The two injected services leave the constructor, the class and the
service definition; the directory property goes with them; the commented-out block and its orphaned
docblock go. The manager then declares exactly what it uses: the app root, the module handler, the
theme handler and the cache backend.

While those lines are open, the three findings in them are closed: the unused loop key, the
`@var` that no longer has a variable to describe, and the discovery annotation that disagrees with
the `isset()` beside it.

Nothing observable changes. No definition is processed differently, no utility, `@font-face` rule or
head link moves, no configuration is touched, and no site sees a behaviour difference. The one thing
this change can get wrong is the class and its service definition drifting apart, and that is what
its test pins.

The module's skill file stops documenting a property the module no longer has, and the site's
generated copy of that skill is regenerated to match.

## User Stories

1. As a Neo maintainer, I want the font plugin manager's constructor to name only what it uses, so
   that reading it tells me what the class does rather than what it used to do.
2. As a Neo maintainer, I want the module to stop claiming a `public://neo-fonts` directory, so that
   nobody builds on a directory nothing creates.
3. As a Neo maintainer, I want the module's documentation to stop explaining a vestigial property,
   so that the warning-off sentence can simply disappear.
4. As a Neo maintainer, I want the class and its service definition proved to agree, so that a
   constructor edit that forgets the service file fails in a test rather than on the next request.
5. As a site maintainer, I want this change to alter nothing a site can observe, so that it can ship
   in any release without a note.
6. As a Neo maintainer, I want the module's one phpcs warning and the two non-type PHPStan findings
   in this class gone, so that the next scan of the module reports what is left rather than what was
   already known.

## Implementation Decisions

**What is deleted.** From the **font plugin manager**: the file system and file URL generator
constructor parameters, the two properties they were assigned to, the two imports they needed, the
directory property, and the commented-out block that referenced it together with the `@var` docblock
above it. From the module's service file: the two matching arguments of the manager's definition. The
surviving arguments keep their present order — app root, module handler, theme handler, cache
backend — so the diff is a removal and nothing else.

**No expand–contract.** The parameters are removed outright rather than being made optional first
and deprecated. The manager is `final`, so no subclass calls its constructor; the container is the
only caller on this site; and a re-verified grep across `web/modules/contrib`, `web/modules/custom`
and `web/themes` finds no consumer of the class or of its service id outside the module. This is the
same reasoning the `neo-font-settings-injection` spec applied to the same question about the settings
plugin's constructor.

**The two edits are one change.** Removing a positional argument from a service definition without
removing the parameter — or the reverse — does not degrade quietly: the remaining arguments shift
along the parameter list and the container raises a type error the moment it builds the service, on
every request. The class edit and the service-file edit therefore belong to one ticket and are never
split across two.

**The discovery annotation.** The class redeclares the discovery property to narrow its type from
the base plugin manager's, and annotates it as a non-null YAML discovery, while the accessor beside
it tests the property with `isset()`. The annotation is widened to admit null, which is what makes
the `isset()` meaningful. A native nullable type is not available: the base class declares the same
property untyped, and PHP rejects a subclass that adds a type to it. If level 6 then cannot prove
the accessor's declared return type, the accessor builds through a local variable and assigns once —
the requirement is the outcome at level 6, not a particular shape.

**Type coverage, folded at member granularity.** Array shapes and return types are annotated on the
members this plan changes and not on the rest of the class. The three sibling plans that also open
this file each fold in coverage for the members they touch, and this plan lands first; annotating
the whole class here would do their work for them in a plan that has no reason to be reading those
methods. Level 6 is passed on the command line, and the generated PHPStan configuration is never
hand-edited.

**The documentation.** The module's skill file documents the directory property by name and tells
the reader not to build on it. With the property gone, that sentence goes; what survives is the
statement that local fonts are served from the declaring extension's path, which is the fact worth
keeping. The module's skill source and the site's installed copy are required to be identical, and
the copy is generated by the Neo skill-install command rather than hand-copied — so this is a
two-repository change: the module carries the source, the site repo carries the regenerated copy.
The README does not mention any of the three deleted members and is not touched.

**What does not change.** No check, derivation, refusal, emission or head link. No configuration
object. No dependency in the module's info file. No other property on the manager — the theme
handler, the app root and the defaults array are all read and all stay.

## Testing Decisions

The site contract's **unit** tier, above the backlog entry's `lint` proposal. The contract's default
tiers put PHP behind a real seam in any Neo package at `unit`, and the one failure this change can
produce — the constructor and the service definition disagreeing — is invisible to phpcs and to
PHPStan alike, because each file is correct on its own.

- **One unit test class**, in the module's own `tests/src/Unit/`, mirroring the source namespace,
  run by path: `ddev phpunit web/modules/contrib/neo_font/tests/src`. The site's PHPUnit
  configuration declares no `neo_font` suite and is not edited — the contract's stated pattern for a
  module without one, and what all four sibling plans do.
- **What it asserts, given that nothing behavioural changes.** That the manager constructs from the
  module handler, theme handler and cache backend alone, with no file system and no file URL
  generator; and that its service definition passes exactly the arguments its constructor declares,
  naming neither of the removed services. The second is the only assertion that distinguishes this
  repair from a half-applied one, and it keeps guarding after `neo-font-selector-collision` adds a
  logger channel to both places.
- **No kernel test and no fixture module.** Reflection over the class and a parse of the module's
  service file need neither, and building a kernel harness here would do
  `neo-font-test-suite`'s ticket-01 work in the plan that runs first. Discovery itself is unchanged
  and is that plan's subject.
- **Lint, as criteria rather than as a tier.** The gate's PHPStan level is 1 and sees none of the
  three findings, so the ticket carries explicit criteria: level 6 on the command line reports
  neither the orphaned-`@var` finding nor the `isset()` finding in the changed file, and phpcs over
  the module reports no unused-variable warning. The module's phpcs count today is exactly one, so
  "none" is a checkable claim rather than a hope.
- **The documentation ticket is `lint`.** It changes Markdown only, in two repositories; the gate
  has no PHP to analyse and passes as a no-op, and the substance is checked by its own criteria —
  the property is gone from the skill file, the surviving sentence still says where local fonts are
  served from, and the source and the installed copy are identical afterwards.
- **Nothing visual, nothing config, no build claim.** The manager emits nothing directly; the two
  build subscribers, the settings form and the page-attachment hook all read it and none of them is
  edited. No exported configuration object is involved, so no ticket carries an expected-objects
  list.

## Out of Scope

- **Anything the four sibling `neo_font` plans own.** The role resolver and the subscribers'
  consumption of it (`neo-font-role-resolver`); the selector–role collision report, the logger
  channel and the example and README edits (`neo-font-selector-collision`); the conversion of
  discovery's throws into font declaration problems and the prepare-time font declaration check
  (`neo-font-declaration-refusal`); the fixture modules and the eight units of coverage
  (`neo-font-test-suite`); and the settings plugin's private property and non-optional argument
  (`neo-font-settings-injection`). This plan deletes dead members and fixes three findings in the
  lines that opens, and re-plans none of them.
- **Creating `public://neo-fonts` for real**, or restoring any local-font copying step. The
  directory is removed because nothing wants it, not because something should make it.
- **The dangling reference in generic resolution.** `findDefinitions()` iterates the definitions by
  reference and never unsets the loop variable before sorting the same array. It is a one-line
  hygiene fix in a method this plan opens, and it is deliberately left alone: this plan's whole claim
  is that nothing observable changes, and a reference-semantics edit is not something to smuggle in
  under that claim. Recorded in Further Notes for the next scan.
- **Moving the page-attachment head links** (candidate 7). Untouched.
- **A module-wide type-coverage sweep** (candidate 8). Folded at member granularity here, never
  standalone.
- **A `phpunit.xml` suite for the module.** Every `neo_font` plan runs by path; adding a suite is a
  site-repo change none of them needs.
- **Any other unused-injection sweep across the Neo packages.** Several are likely; each belongs to
  its own module's scan.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that would
force a rewrite if wrong.

1. **Remove the two constructor parameters outright, or expand–contract them?** Taken: outright, in
   one step. Reason: the class is `final`, the container is its only caller, and a re-verified grep
   finds no consumer of the class or its service id outside the module — the same grounds
   `neo-font-settings-injection` used for the same question.
2. **Which lands first, this plan or `neo-font-selector-collision`, and should the two constructor
   edits be one plan?** Taken: this plan first; they stay two plans. Reason: the module has zero
   tests today, so landing the deletion first means no test is ever written against a signature
   about to lose two arguments — the reverse order edits every manager-constructing test in three
   sibling plans. Merging was already declined by that plan's own spec, because it would put an
   unrelated deletion behind its warn-before-refuse release sequencing.
3. **How is the `isset()` finding on the discovery property fixed?** Taken: widen the redeclared
   property's annotation to admit null. Reason: it is what makes the `isset()` beside it meaningful,
   and a native nullable type is not legal — the base plugin manager declares the same property
   untyped and PHP rejects a subclass that types it.
4. **Keep the redeclared discovery property at all, or inherit the base class's?** Taken: keep it.
   Reason: it exists to narrow the type to the YAML discovery the accessor returns; deleting it
   would leave the accessor's return type unprovable and the finding in place, since the base
   class's own annotation is not nullable either.
5. **Which tier?** Taken: `unit`, above the backlog's `lint`. Reason: the contract's default tiers
   put a Neo package's plugin manager at `unit`, and the only thing this change can get wrong — the
   class and its service definition drifting apart — is invisible to both lint gates.
6. **What does a test assert when nothing behavioural changes?** Taken: that the constructor no
   longer accepts the two services, and that the service definition matches the constructor. Reason:
   it is the only check that distinguishes the repair from a half-applied one, it needs no container
   and no fixture, and it keeps working once a logger channel joins both places.
7. **How much type coverage is folded in?** Taken: the members this plan changes, not the class.
   Reason: three sibling plans open the same file and each folds in coverage for what it touches;
   this plan lands first and has no reason to be reading their methods.
8. **Is the module's skill file edited, and is the installed copy regenerated in the same ticket?**
   Taken: yes to both, in a second ticket targeting both repositories. Reason: the skill documents
   the deleted property by name, and the source and the generated copy are required to be identical
   — the rule the `neo-font-selector-collision` spec settled for the same file.
9. **Is the dangling reference in `findDefinitions()` fixed while the method is open?** Taken: no.
   Reason: it is a reference-semantics change in a plan whose claim is that nothing observable
   changes; it is recorded for the next scan instead.
10. **Which repositories?** Taken: `neo_font` for the code, `neo_font` and `wps` for the
    documentation. Reason: nothing reaches site configuration, a theme or a custom module; the site
    repo carries only this plan's files and the regenerated skill copy.

## Further Notes

**The claim was re-verified, not inherited.** The scan's grep is dated 2026-08-22 and four plans
have been written against this module since. Re-checked on 2026-08-23: inside the module,
`fileSystem` and `fileUrlGenerator` appear only at their property declarations, their constructor
parameters and their two assignments; `directory` appears only in the commented-out block. Outside
it, nothing in `web/modules/contrib`, `web/modules/custom` or `web/themes` names the class or its
service id at all. None of the four plans written since introduces a read of any of the three — two
of them mention a file system and a file URL generator only as mocks a manager test would take.

**Order, and the constructor's final shape.** This plan and `neo-font-selector-collision` edit the
same constructor and the same service definition entry from opposite directions, and they agree on
where it ends up: app root, module handler, theme handler, cache backend after this plan — four
arguments — and a `neo_font` logger channel appended as the fifth after that one. **Run this plan
first.** The reason is cost, not correctness: the module has no tests today, so a deletion landing
first is a deletion no test has to be rewritten around, while a deletion landing second edits every
manager-constructing test written by `neo-font-selector-collision` (ticket 01),
`neo-font-declaration-refusal` (tickets 01 and 02) and `neo-font-test-suite` (tickets 03 and 05).
The recommended order across the five `neo_font` plans is therefore this one, then
`neo-font-role-resolver`, then `neo-font-selector-collision`, then `neo-font-declaration-refusal`,
then `neo-font-test-suite` — the last four keeping the relative order their own specs asked for.

**Superseded prose in the sibling tickets, deliberately not edited.** Those tickets describe the
logger channel as the manager's *seventh* constructor argument and list a file system and a file URL
generator among the mocks a manager test needs. Once this plan lands the logger is the *fifth*
argument and neither of those mocks exists. Nothing in their acceptance criteria counts arguments or
names either service, so no criterion is invalidated and their files are left as written — a run
executing them takes the constructor as it finds it. Editing another plan's approved tickets from
this spec would be re-planning it.

**Relative to `neo-font-role-resolver`.** Independent in both directions. That plan adds a new
service to the same file and rewrites the two subscribers' argument lists; this one removes two
arguments from the manager's. Different entries, no conflict. Its tests mock the manager's interface
rather than constructing the class, so its ordering against this plan is free.

**A finding for the next scan.** `findDefinitions()` iterates the discovered definitions with a
reference (`as &$definition`), never unsets the loop variable, and then sorts the same array — the
classic shape behind PHP's reference-in-array surprises. Nothing on this site is known to be
mis-sorted by it, and this plan deliberately does not touch it; it belongs in the next
`docs/improvements/neo_font.md` scan beside the two findings `neo-font-test-suite` recorded.

**No ADR.** The decision worth weighing was removing the constructor parameters outright rather than
deprecating them first. It fails criterion 1, hard to reverse: re-adding two arguments and two
properties is a two-file edit, and nothing outside the module can hold a reference to either. It
also fails criterion 2 — a constructor that names only what the class uses is what a reader expects,
not something they would ask why about. The reasoning lives in this spec.

**Glossary.** `CONTEXT.md`'s Fonts section gains **font plugin manager**, the term all four sibling
specs use and none defines, and its entry records what this plan settles: the manager has no
filesystem role, injects neither a file system nor a file URL generator, and owns no directory.
Everything else this spec uses — font definition, font type, font role, font selector, font face,
definition processing, generic resolution, Google font link, role resolver, font declaration problem
— was added by the sibling specs and is used unchanged.

**Branch, for pre-flight only.** The `neo_font` checkout sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract lists
the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem — `pkg work
neo_font`, or a deliberate decision to target the feature branch — and it is recorded here so the run
does not rediscover it. No planning decision depends on it.
