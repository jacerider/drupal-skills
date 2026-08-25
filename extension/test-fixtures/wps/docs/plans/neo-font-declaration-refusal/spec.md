# Spec: A bad font declaration drops the font, and fails prepare

**Plan:** `neo-font-declaration-refusal`
**Created:** 2026-08-23
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 4 — "A bad font declaration
is a WSOD on every page, not a build-time refusal". Resumed through `/drupal-spec` in
candidate-entry mode with `--auto`, in a `/drupal-backlog` batch: six frontier rounds, no user
present, every must-answer question resolved to its recommendation and recorded under **Assumed
decisions**.
**Status:** ready

## Problem Statement

Every way a font declaration can be wrong is a plugin exception thrown out of **definition
processing**, and definition processing runs during discovery. Discovery runs whenever anything
asks for the declared fonts — and `neo_font` asks on **every page render**, because the **Google
font link** is composed from the full definition set inside `hook_page_attachments`.

So a theme that ships one wrong font-file path takes the whole site down. Not the font: the site.
The exception is thrown before the discovery cache is written, so it is thrown again on the next
request and the one after that, on anonymous pages, with a message about a plugin rather than
about fonts. And it is not only the offending font that disappears — the throw aborts the entire
discovery pass, so every font every extension declared goes with it.

The failure also arrives at the wrong moment. Adding or editing a font is a *build-time* act: a
new font's `.font-{selector}` utility only exists once **prepare** has put it in the generated
stylesheet and Vite has compiled it, which the module's own README says plainly. The author is
standing at a console running a build. What they get instead is a working build followed, later,
by a dead site — because the build's own font subscriber happened to warm the discovery cache
while the file was still right, or because the file was wrong all along and prepare died with the
same plugin exception and no idea whose extension it was reading.

The sibling module settled this exact question. `CONTEXT.md` records **declaration refusal**:
prepare refuses what would produce a bad build, naming the extension, the key and what to write
instead — and **retirement over refusal**: prepare warns about what merely reaches nothing.
`neo_font` refuses at the latest possible moment instead of the earliest, and with the least
possible information.

## Solution

Split *what happens* from *where it happens*.

**Discovery stops refusing.** A declaration it cannot process is logged and **dropped**: that one
font ceases to exist for the rest of the request, and every other font is unaffected. The page
renders. A theme's `font-heading` falls back rather than white-screening, and the log carries the
extension, the font and the reason.

**Prepare refuses instead.** A new build-event subscriber runs a **font declaration check** over
the declaration files themselves, gathers every problem across every extension, and fails the
build when any of them means a font cannot be built — one message, listing all of them, each
naming its extension, its font and its reason. That is `neo_build`'s **declaration refusal**,
applied to fonts, at the step the author is already running.

The split between the two outcomes is a property of each check, not of each stage. A problem the
font **cannot survive** is a **font declaration refusal**: dropped at discovery, fatal at prepare.
A problem the font **does survive** is a **font declaration report**: logged, and prepare
succeeds. Every check the module has today is a refusal, because every one of them means the font
is not in the build. The **selector–role collision** the sibling plan adds is the only report, and
the only kind of problem that can be one.

Nothing a healthy site emits changes. Every font this site declares is sound, so the generated
stylesheet, the inline CSS and the Google font link are byte-identical before and after.

## User Stories

1. As a site visitor, I want a mistyped font path to cost me a font rather than the page, so that
   an anonymous request does not return a stack trace.
2. As a theme author, I want a bad declaration to fail the build I am already running, so that I
   find out at the console instead of from a dead site an hour later.
3. As a theme author, I want the failure to name the extension, the font and the reason, so that I
   do not have to read the plugin manager to find out whose file is wrong.
4. As a theme author, I want every problem in one build, so that three wrong face paths take one
   run to find rather than three.
5. As a site builder, I want one broken font to cost me one font, so that a declaration I do not
   control cannot remove the fonts I do.
6. As a site maintainer, I want a broken declaration recorded in the log with the extension that
   declared it, so that a font silently missing from a page is diagnosable after the fact.
7. As a Neo maintainer, I want one rule deciding which problems are fatal and which are not, so
   that the next check added to this module has an answer already.
8. As a Neo maintainer, I want the same code path deciding what discovery drops and what prepare
   refuses, so that the two can never disagree about what is wrong with a file.
9. As a site builder whose declarations are all sound, I want the emitted CSS unchanged, so that
   this lands without a rebuild that moves anything.

## Implementation Decisions

**The checks, enumerated.** The backlog names six; the code holds eight throws, and this plan owns
all of them. Two entries in the backlog count them differently — candidate 4 collapses "missing
`type`" and "unsupported `type`" into one and omits the id guard, and candidate 2 counts the id
guard plus five others — so the reconciled list is stated once here:

In **definition processing**: no `family`; no font **type**; a font type outside the supported set;
a derived definition id equal to a **font role** name. In its local branch: a provider that is
neither an installed module nor an installed theme; a local font declaring no **font faces**; a
face declaring no source; a source that does not exist on disk. Eight conditions, all currently
`PluginException`, all becoming **font declaration refusals**.

**The rule that decides refusal from report.** A problem is a **refusal** when honouring the
declaration cannot produce a font, and a **report** when it can. That is `neo_build`'s discipline
read for fonts: refuse what would produce a bad build, warn about what merely reaches nothing.
Every one of the eight fails it — a font with no family has no **font stack**, a font with an
unsupported type has no processing path, a local font whose file is absent has no `@font-face`, an
id claiming a role name destroys the role's token — so today the report side has exactly one
member, the **selector–role collision**, where the font is built correctly and only the author's
expectation is wrong. This plan does not manufacture a second one to make the split look balanced.

**One pass, two callers.** The checks are performed once, in a single internal pass over a derived
definition, which returns the problems it found rather than throwing. Definition processing calls
it and acts on the result — log, drop; the **font declaration check** calls it and collects. The
two can therefore never diverge about what is wrong with a declaration, which is the whole reason
the mechanism is shared rather than duplicated.

**The drop.** A refused definition is removed from the set discovery returns, before **generic
resolution** runs, so nothing downstream ever sees it: no `fontFamily` entry, no `.font-{selector}`
utility, no `@font-face` rule, no entry in the **Google font link**, no option on the settings
form, and no **role map** entry for a role that named it — which is the already-documented
behaviour for a role whose font id matches nothing. Every other definition survives the pass
untouched, and a font whose `generic` named the dropped one keeps the literal id in its stack,
exactly as it does today for a generic that was never declared.

**The check reads the files, not the cache.** The **font declaration check** re-runs discovery
over the declaration files rather than reading the cached definition set. It has to: a refusal
removes the definition from that set, so a cache-served set cannot report what is missing from it.
The cost is one extra YAML pass and one `file_exists()` per declared face, per prepare — a
human-triggered step that already resets extension information and rebuilds library definitions.

**Where the refusal happens.** A new event subscriber on the **build event**, in `neo_font`,
holding the plugin manager and nothing else, registered ahead of the emitting subscriber so a
refusal happens before anything reaches the **collection**. It is a separate class from the
subscriber that emits, so the `neo-font-role-resolver` plan's decision — that the emitting
subscribers inject the **role resolver** and nothing else — is left standing.

**What the refusal says, and how it fails.** One `\InvalidArgumentException` out of the subscriber,
listing every refusal-severity problem, each naming the declaring extension, the font key as it
appears in the YAML, and the reason. Not the first problem: all of them. `\InvalidArgumentException`
rather than `PluginException`, because it is no longer a plugin-system error — it is the shape
prepare already refuses declarations with, which is what the **build CLI** reports as a failed
fatal step.

**Reports at prepare.** A report-severity problem does not fail prepare and is not surfaced through
the prepare result. The **prepare result** is `neo_build`'s, and adding to it would mean changing
the build-event surface — which every `neo_build` plan's Out of Scope forbids and which this plan
does not need, because a report is already logged at discovery. If the report side ever grows
beyond one member, that is the moment to reopen it.

**Logging.** A `neo_font` logger channel injected into the plugin manager: refusals at **error**,
reports at **warning**. The severity split is only worth having if an operator can filter on it.
The channel is the **same** one `neo-font-selector-collision` ticket 01 adds as the manager's
seventh constructor argument — if that plan has landed, this plan reuses it and injects nothing
new; if it has not, this plan adds it in the same shape. Never `\Drupal::logger()`, which the
site's Standards axis treats as a finding.

**How often the log is written.** Discovery is cached, so a dropped font is logged once per
discovery cache rebuild, not once per request. That is what makes logging at discovery affordable
at all, and it is also why the log alone is not enough: a site whose cache has been warm for a
week has one old line and a missing font. Prepare is the half that tells the author now.

**No warn-before-refuse.** The **warn before refuse** sequence exists to protect sites from a check
that newly refuses something previously accepted. Nothing here newly refuses: all eight conditions
already fail today, harder and earlier. At runtime this is a strict relaxation — a site that
white-screens starts rendering — and at prepare the outcome is unchanged, only better shaped: a
build that failed with a plugin exception fails with a message naming the extension. So the
two-release sequence does not apply, and the behaviour change travels in the release note instead.

**The undeclared `neo_build` dependency.** `neo_font.info.yml` declares `neo` only, while both
build subscribers name `neo_build` classes from a static method the container calls at compile
time. This plan adds a **third** such class, which is what makes the omission load-bearing rather
than merely true, so it declares the dependency in the same ticket. It cannot cycle: `neo_font`
depends on `neo`, and `neo` already depends on `neo_build`. The sibling test-suite plan recorded
this as a finding for the backlog because a test-only plan had no business fixing it; this plan
does.

**Documentation and the release note.** The README's local-fonts paragraph currently promises that
a missing file "throws an error during discovery", and the module's skill file says it "breaks
cache rebuild" and "can wedge the cache rebuild until fixed" — all three become wrong, and a
fourth passage tells authors the selector footgun is theirs to avoid. `neo_font` has no
`CHANGELOG.md`; this plan creates one, because the site's `docs/` is gitignored and does not
travel, and a behaviour change reaching roughly thirty sites needs a record where an upgrading
developer looks. The module's skill source and the site's installed copy at `.claude/skills/` are
required to be identical and the copy is generated, so the documentation ticket spans two
repositories.

**Type annotations.** Folded into the files these tickets touch, verified at level 6 from the
command line; the generated PHPStan configuration is never hand-edited. Same handling as both
sibling plans.

**Repositories.** `neo_font` for everything except the generated skill copy, which is `wps`.

## Testing Decisions

Everything here is PHP behind a real seam, so the whole plan verifies at the site contract's
**unit** tier, run by path — `ddev phpunit web/modules/contrib/neo_font/tests/src`. The site's
`phpunit.xml` declares no `neo_font` suite and is not edited, which is the contract's stated
pattern for a module without one and what all three sibling plans do. Nothing here reaches exported
config, so no ticket carries an expected-config-objects list.

- **The eight checks and the drop** are unit tests. Definition processing is public and takes the
  definition by reference, so it is called directly on a constructed manager; the module handler,
  theme handler, file system, file URL generator, cache backend and logger channel are all
  interfaces, and the app root is a constructor string a test can point at a directory it owns.
  The local branch's *refusals* never reach `base_path()` — only the successful source rewrite
  does — so unlike the sibling plan's coverage of that rewrite, these need no kernel.
- **The drop's effect on the rest of the set** — every other definition surviving, generic
  resolution never seeing a dropped one — is asserted through the manager's own definition
  gathering with a stubbed cache backend, at unit tier.
- **The declaration check** is a kernel test, because it reads the real declaration files over the
  real extension list. It runs against a **broken-declaration fixture module** this plan adds: a
  hidden test module whose `*.neo.font.yml` declares fonts that fail on purpose. It is deliberately
  a *second* fixture, separate from the clean **font fixture module** the sibling test-suite plan
  creates — tests written before this plan assume every font that fixture declares survives
  processing, and after this plan a broken declaration no longer breaks the pass, which is itself
  worth asserting.
- **The build-event subscriber** is a unit test against a mocked plugin manager returning a
  problem list: it fails on a refusal, proceeds on a report, and its message names every problem.
- **Nothing is visual, and no ticket needs a production asset build.** On a site whose declarations
  are all sound the emitted stylesheet, inline CSS and head links are byte-identical, and this site
  is such a site. The only observable change needs a broken declaration, which is what the kernel
  fixture is for.
- **Lint.** The gate's PHPStan level is 1 and will not see the folded annotations, so each
  code ticket carries an explicit criterion to run level 6 against its own files from the command
  line. The documentation ticket is `lint` tier and changes Markdown only, so the gate passes as a
  no-op and the substance is checked by its own criteria.

## Out of Scope

- **The role resolver, `FontInterface::getSelector()` and the subscribers becoming consumers**
  (backlog candidate 1). This plan adds a third, separate subscriber and touches neither existing
  one.
- **Promoting the selector–role collision to a refusal** (candidate 2's second half). This plan
  defines what a `neo_font` refusal *is*, so that promotion becomes "change one problem's severity"
  — but flipping it is that plan's release to make, not this one's.
- **The test harness and the characterisation suite** (candidate 3). This plan adds only the tests
  its own changes need, plus its own broken-declaration fixture. See Further Notes for the seven
  criteria of that plan this one invalidates.
- **Reporting a role whose configured font no longer exists.** Both sibling specs deferred it here,
  and it is deliberately declined: it is a *settings* fault, not a *declaration* fault. Nothing is
  wrong with any file; a stored config value names a font no extension declares any more, the fix
  is an admin edit rather than a code edit, and the mechanism this plan builds reads declarations
  and has no settings in it. Refusing a build over stale config would also be wrong. It stays open
  for its own candidate, and the backlog entry says so.
- **A status-report row or a Drush check command.** Prepare is where the author is standing, and a
  requirements hook would have to choose between a deprecated hook signature and an attribute hook
  the module's Drupal 10 support does not honour — the reason the sibling plan declined one.
- **Any change to the `neo_build` event surface**, the prepare result, or the collection. All nine
  `neo_build` plans are complete and their decisions stand.
- **The private-property and non-optional-argument findings in the settings plugin** (candidate 5),
  **the dead injected services and directory property** (candidate 6) — which touch the same class
  and the same service entry but different members, and do not conflict — and **moving the
  page-attachment head links** (candidate 7). None is touched.
- **A module-wide type-coverage sweep** (candidate 8). Folded per file, never standalone.
- **The font-face merge-key oddity** the sibling plan characterised. Untouched.
- **Retrying, quarantining or repairing a dropped font.** A refused declaration is dropped, not
  patched into something that works.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that would
force a rewrite if wrong.

1. **Which of the checks are refusals and which are reports?** Taken: all eight existing checks are
   refusals; the selector–role collision is the only report. Reason: a refusal is a problem the
   font cannot survive, and every existing check means the font cannot be built — there is no
   principle by which any of them could let a font into a stylesheet.
2. **Does a refusal still throw at discovery?** Taken: no — discovery logs and drops, and refusing
   becomes prepare's job. Reason: the page-render path asks for definitions on every request, so a
   discovery throw turns a one-line YAML mistake into a site-wide outage, and takes every other
   font with it.
3. **Where does the prepare-time refusal live?** Taken: a new build-event subscriber in `neo_font`.
   Reason: prepare is the step an author already runs to get a font's utility compiled; a Drush
   command, a requirements hook or a change to `neo_build` all add surface for the same audience at
   a step they might not run.
4. **Does the prepare-time check read the cached definitions?** Taken: no — it re-reads the
   declaration files. Reason: a refusal removes the definition from the cached set, so a
   cache-served set cannot report what is missing from it.
5. **Does prepare fail on the first problem or list them all?** Taken: list them all, then fail
   once. Reason: a theme that got three face paths wrong should learn all three in one build.
6. **What does a dropped definition do to the rest of discovery?** Taken: nothing — every other
   font survives and generic resolution never sees the dropped one. Reason: one bad declaration
   taking the whole set down is half the reported friction.
7. **Does this need the warn-before-refuse sequence?** Taken: no. Reason: nothing newly refuses —
   every condition already fails today, harder; at runtime this is strictly a relaxation and at
   prepare the outcome is unchanged. The behaviour change travels in the release note instead.
8. **What does the prepare refusal throw?** Taken: `\InvalidArgumentException`, matching what
   prepare already refuses declarations with, not `PluginException`. Reason: it is no longer a
   plugin-system error, and the build CLI reports prepare's failure vocabulary.
9. **What log severity?** Taken: refusals at error, reports at warning. Reason: the severity split
   is only useful to an operator if the log level carries it.
10. **Does the module report a role whose configured font no longer exists?** Taken: no — declined
    and left open. Reason: it is a settings fault with a different owner, a different fix and a
    different severity, and this plan's mechanism has no settings in it.
11. **Does the module add a status-report row?** Taken: no. Reason: prepare is where the author is
    standing, and the Drupal 10 hook-signature problem the sibling plan named applies unchanged.
12. **Where does the release note go?** Taken: a new `CHANGELOG.md` in `neo_font`. Reason: the
    site's `docs/` is gitignored and does not travel; two sibling Neo packages already carry one,
    and that is where a developer upgrading past this version looks. Alternative declined: a README
    paragraph, which documents behaviour rather than announcing a change.
13. **Does the plan declare `neo_build` in `neo_font.info.yml`?** Taken: yes. Reason: this plan adds
    a third class naming `neo_build` at container-compile time, which is what makes the omission
    load-bearing; it is one line and cannot cycle. Alternative declined: leaving it to the next
    scan, which was right for a test-only plan and is not right for this one.
14. **Does the plan write its own broken-declaration fixture?** Taken: yes, a separate one, not an
    extension of the clean shared fixture. Reason: tests written before this plan assume every font
    that fixture declares survives processing.
15. **How is type coverage handled?** Taken: folded into the files these tickets touch, verified at
    level 6 from the command line without editing the generated configuration. Reason: the backlog
    grades a standalone sweep Speculative and marks it fold-only.
16. **Which repositories?** Taken: `neo_font` for the behaviour, `neo_font` and `wps` for the
    documentation, because the site carries the generated skill copy.

## Further Notes

**An ADR, and the sibling spec asked for it.** `neo-font-selector-collision`'s Further Notes say
that if the promotion plan "chooses to refuse at discovery rather than move the check to prepare
time — which would make a broken declaration a site-wide failure — that decision may well earn
[an ADR], and candidate 4's spec is where it belongs." It does. **ADR 0004** records what a
`neo_font` refusal is: dropped at discovery, fatal at prepare, never thrown at discovery. It meets
all three criteria — hard to reverse (restoring the throw is a tightening that would itself need a
release cycle, and every future check in this module inherits the answer), surprising without
context (a validation pass that logs and drops reads as swallowing errors until you know what asks
for definitions on a page render), and a genuine trade-off (throwing is simpler, louder and is what
the module did for its entire life).

**What this plan invalidates in `neo-font-test-suite`.** That plan changes no production code and
asserts today's throwing behaviour, so seven of its criteria describe behaviour this plan replaces:

- **Ticket 02 (Local font processing)** — four of six: the provider refusal, the no-faces refusal,
  the no-source refusal, and the source-not-on-disk refusal. Each becomes a drop plus a log. The
  two source-rewrite criteria are untouched.
- **Ticket 03 (Definition processing)** — three of seven: the no-family, no-font-type and
  unsupported-font-type refusals. The three derivation criteria and the generic-branch criterion
  are untouched.
- Tickets 01, 04 and 05 keep every criterion. Ticket 01's rationale — "one bad declaration throws
  out of the whole discovery pass and would break every other kernel test" — stops being true, but
  keeping its fixture's declarations sound stays right anyway.

One criterion outside that plan is also affected: `neo-font-selector-collision` ticket 01's "it
still refuses a definition whose derived id equals a role name". The guarantee it protects — that
a defaulted selector can never reach the selector check — survives exactly; the word "refuses"
becomes "drops".

**Recommended order: `neo-font-role-resolver`, `neo-font-selector-collision`, `neo-font-test-suite`,
then this plan.** Running this plan earlier would spare the seven criteria above, and that is the
wrong trade: this plan restructures definition processing, and the characterisation tests over the
derivations, the source rewrite, generic resolution and the label sort are exactly the net that
restructuring needs — all of which survive untouched. Seven criteria to re-word is a cheap price
for landing a behaviour change on top of a suite rather than under one. The dependency on
`neo-font-selector-collision` is firmer: it adds the manager's logger channel, and this plan's
logging needs exactly that channel. If it has not landed, this plan adds it in the same shape and
the two do not conflict; if it has, this plan injects nothing new.

**Prepare already fails today — that is what makes this safe.** The exception thrown out of
definition processing propagates through the build event, out of the preparer, out of
`drush neo <scope>`, and reaches the build CLI as a failed fatal step. So a site with a bad
declaration has a failing build now and a failing build afterwards. The only thing that changes at
prepare is the message, and whether anything else about that site works in the meantime.

**Prepare runs per scope, and fonts are not scoped.** `npm run deploy` prepares both scopes, so a
refusal is reported twice, identically. Not worth deduplicating: the second report costs a line and
the first has already failed the run.

**The alter hook sees the drop.** `hook_neo_font_info` runs inside core's definition-finding, before
this module's own post-processing, so an implementation would observe a dropped definition's slot
in the array. No implementation exists on this site, and none exists in any `jacerider/*` package —
the scan found no PHP consumer of `neo_font`'s API outside the module at all. Recorded so the
implementer chooses where to filter deliberately rather than by accident.

**Glossary.** `CONTEXT.md`'s Fonts section gains **font declaration problem**, **font declaration
refusal**, **font declaration report**, **dropped font definition** and **font declaration check**.
Its **definition processing** entry is amended — it no longer refuses, it drops — and its
**selector–role collision** entry gains the sentence naming it the only report-severity problem and
saying what its promotion becomes. `neo_build`'s **declaration refusal**, **entry refusal** and
**retirement over refusal** are referenced by name and not redefined: the font terms are the
counterparts, and the glossary says so rather than reusing one name for two things.

**Branch, for pre-flight only.** The `neo_font` checkout sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract
lists the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem —
`pkg work neo_font`, or a deliberate decision to target the feature branch — and it is recorded
here so the run does not rediscover it. No planning decision depends on it.
