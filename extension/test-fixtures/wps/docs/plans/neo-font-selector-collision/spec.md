# Spec: A font selector that collides with a role name is reported

**Plan:** `neo-font-selector-collision`
**Created:** 2026-08-23
**Status:** ready
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 2 — "A font `selector` may
silently collide with a role name; only `id` is guarded". Resumed through `/drupal-spec` in
candidate-entry mode with `--auto`, in a `/drupal-backlog` batch: six frontier rounds, no user
present, every must-answer question resolved to its recommendation and recorded under **Assumed
decisions**.

## Problem Statement

`neo_font` refuses a font definition whose derived id equals a font role name — a font called `ui`
cannot exist, because the `ui` role already owns that name. It applies no such check to the font
selector, and the selector is the half of a definition that actually reaches CSS.

The build subscriber writes both into one map: a font-family entry keyed by each font's selector,
and a `var(--font-{role}-family)` entry keyed by each role. A font declaring the selector `ui`
therefore writes the same key as the `ui` role, and one of the two survives. Which one is decided
by the order discovery returns definitions in, which is a natural-order sort by label — so a font
sorting after the role's font destroys the role's indirection and every `font-ui` in a theme
resolves to that one font, with the admin setting silently doing nothing; a font sorting before it
loses its own `.font-ui` utility instead. Both outcomes are silent, and neither is what the author
wrote.

This is not a shape nobody would write. The module's own example font file ships a Google font
declaring `selector: ui`, the README prints the same example, and the module's skill file records
the footgun as a gotcha rather than as something the module prevents. The scan counted roughly
seventy `font-{role}` class uses across this site's themes — the surface a live collision lands on.

The condition is narrower than it first looks, and that narrowness is load-bearing. A definition
that declares no selector takes its id as its selector, and an id equal to a role name is already
refused — so a selector–role collision can only come from an explicitly written `selector:` key.
No `*.neo.font.yml` on this site declares one at all.

## Solution

Discovery learns to see the collision and say so. When a font definition's selector equals a font
role name, the font plugin manager reports it, naming the font, the selector and the role, and
telling the author to rename the selector. Discovery still yields the definition and the build
still emits exactly what it emits today, so no site's stylesheet changes.

Reporting rather than refusing is deliberate and temporary. This check will become a refusal, but
the refusal has to arrive in a **later release** than the report — otherwise a site that already
declares a colliding selector goes from a working build to a failed cache rebuild with no version
in between that warned it. That is the **warn before refuse** sequence, and it is why this plan
lands the reporting half alone.

The documentation stops teaching the unsafe shape at the same time: the shipped example and the
README stop declaring a role name as a selector, and both say that a collision is reported now and
will be refused later.

## User Stories

1. As a theme author, I want to be told when a font I declare claims a role's name, so that I find
   out from the module rather than from a font that quietly stopped changing.
2. As a theme author, I want the report to name the font, the selector and the role it collides
   with, so that I can fix it without reading the plugin manager.
3. As a site builder, I want a role's admin setting to keep having an effect, so that assigning a
   different font to a role is not silently ignored.
4. As a theme author, I want the module's example font file and README to show a shape that is safe
   to copy, so that following the documentation does not create the problem.
5. As a site maintainer across many sites, I want a released version that reports the collision
   before any version refuses it, so that a cache rebuild never starts failing without notice.
6. As a Neo maintainer, I want the rule "a selector may not be a role name" written once and
   covered by a test, so that the next change to discovery cannot lose it.
7. As a site builder, I want the emitted Tailwind theme data, utilities and `@font-face` rules to
   be byte-identical after this change, so that no rebuild of mine produces a different stylesheet.

## Implementation Decisions

**Where the check lives.** In the font plugin manager's definition processing, immediately beside
the existing id guard and after the selector has been derived. That is the one place that already
knows both the derived selector and the role list, and putting the two guards side by side is the
whole point of the candidate. Definition processing runs during discovery, and discovery is
cached, so the report is emitted on a cache rebuild rather than on every request.

**What it reports, and how.** A logged warning on a `neo_font` logger channel, injected into the
plugin manager as a service dependency. A log is the right vehicle for a condition an author
introduces in a file and a maintainer wants a record of; `\Drupal::logger()` is not used, because
the site's Standards axis treats a `\Drupal::` call in a class as a finding.

**What the message says.** The font, its selector, and the role name the selector collides with,
plus the instruction to rename the selector. It deliberately does **not** claim which of the two
entries wins. Which one wins is what the `neo-font-role-resolver` plan changes from an accident of
sort order into a guarantee, and a message that is true before and after that plan is worth more
than one that has to be rewritten by it.

**What does not change.** The definition is still returned, still instantiated, and still emitted
exactly as today — this plan alters no output. The existing id guard is untouched and keeps
throwing. The role list stays where it is. The settings form keeps offering every discovered font
for every role: hiding a colliding font from the role select would conceal the problem rather than
report it, and the role select is not where the mistake was made.

**Nothing else learns the rule.** No status-report row, no Drush check, no second implementation of
the predicate. The condition is a static property of a YAML file, not a runtime state, so
confirming that no site trips it is a grep over declared selectors across the sites — it needs no
telemetry. The log covers the sites that are already running.

**What this plan does not land.** The promotion from report to refusal. It is not a further ticket
here: the two halves have to reach sites in **different releases**, and a run produces one working
tree, so a plan containing both would never yield a released version that only reported. The
promotion gets its own plan once the reporting release has shipped and the declared selectors have
been swept. The backlog entry records that.

**Documentation.** The shipped example font file keeps demonstrating a custom selector — that is
what the property is for — with a value that is not a role name, and stops declaring the same
top-level font key twice, which today makes the file's local and Google `inter` entries collide
with each other. The README's Google example changes with it, and the README gains a sentence
saying a selector matching a role name is reported now and will be refused in a future release.
The module's skill file replaces its "don't do this, it's a footgun" gotcha with what the module
now does about it.

**The installed skill copy.** The module's skill source and the site's installed copy at
`.claude/skills/` are required to be identical, and the copy is generated by the Neo skill-install
command rather than hand-copied. Editing the source therefore makes this a two-repository change:
the module, and the site repo that carries the generated copy.

**Type annotations.** Array shapes and return types are annotated on the files this plan changes,
folded in here rather than swept module-wide, matching how the sibling plan handled the same
backlog candidate. Level 6 is passed on the command line; the generated PHPStan configuration is
never hand-edited.

## Testing Decisions

- **The check** is a real seam behind a mockable dependency and verifies at **unit** tier. The font
  plugin manager takes an app root, a module handler, a theme handler, a file system, a file URL
  generator and a cache backend, all of which mock cleanly, and its definition processing is
  public — so the tests need no container and no database. They cover: a definition whose declared
  selector equals a role name is reported; one whose selector does not is not; the message names
  the font, the selector and the role; the definition survives processing unchanged; and the
  existing id guard still throws.
- **Test location and command.** The module's own `tests/src/Unit/`, run by path:
  `ddev phpunit web/modules/contrib/neo_font/tests/src`. The site's `phpunit.xml` declares no
  `neo_font` suite and is not edited — running by path is the contract's stated pattern for a
  module without one. If `neo-font-role-resolver` has already landed, this joins the suite it
  created; otherwise these are the module's first tests.
- **The documentation change** verifies at **lint** tier. It changes YAML and Markdown only, so the
  gate has no PHP to analyse and passes as a no-op; the substance is checked by its own criteria —
  no example declares a role name as a selector, the example file parses and declares each font key
  once, and the module's skill source and the site's installed copy are identical afterwards.
- **Beyond unit.** No `visual` ticket is warranted. The candidate listed visual verification of the
  emitted stylesheet, but this plan changes no emission at all: the strongest available claim is
  that the generated build inputs are unchanged, which the run's own build gate makes when it
  rebuilds. Confirming that the `font-*` utilities still resolve after a production build is that
  gate's job, not a ticket.

## Out of Scope

- **Promoting the report to a refusal.** Deferred to its own plan, after the reporting release has
  shipped. This is the second half of **warn before refuse** and the reason the candidate is
  graded as touching public API.
- **Everything the `neo-font-role-resolver` plan owns** (backlog candidate 1): the role resolver
  service, `FontInterface::getSelector()`, both subscribers becoming consumers, and the emission
  reorder that makes the role token win a collision deterministically. This plan adds no resolver,
  changes no subscriber and reorders nothing. See Further Notes for how the two relate.
- **Relocating discovery-time throws** (candidate 4). The existing id guard, and the five other
  `PluginException` paths in discovery, keep throwing where they throw. Moving them to a
  prepare-time refusal is that candidate's subject, and the new check will move with them when it
  does; deciding it here would settle half of another spec's main question.
- **Warning on a role whose configured font no longer exists** (also candidate 4). Untouched.
- **The private-property and non-optional-argument findings in the settings plugin** (candidate 5).
  The settings plugin is not edited.
- **The dead injected services and directory property on the font plugin manager** (candidate 6).
  That candidate removes two arguments from the same service definition this plan adds one to; the
  edits are to different arguments and do not conflict, and merging them would put an unrelated
  deletion behind this plan's release sequencing.
- **Moving the page-attachment head links** (candidate 7). Untouched.
- **A module-wide type-coverage sweep** (candidate 8). Folded per file, never standalone.
- **A kernel test over a fixture module** for discovery (part of candidate 3). This plan adds unit
  coverage of one check; the kernel layer belongs to the test-suite candidate.
- **Filtering colliding fonts out of the role select** on the settings form. Considered and
  declined: it hides the condition instead of reporting it.
- **Any change to what the build emits.** No output changes, which is what makes "no site's
  stylesheet moves" a claim rather than a hope.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that
would force a rewrite if wrong.

1. **Where does the check live — discovery, or the build?** Taken: discovery, beside the existing
   id guard. Reason: it is the one place that already holds both the derived selector and the role
   list, and symmetry with the id guard is the candidate's own argument. Relocating discovery
   throws to prepare time is candidate 4's subject and would be pre-empted by choosing otherwise.
2. **Does this plan land the refusal as well as the report?** Taken: no — the report only, with the
   promotion deferred to its own plan. Reason: the two halves must reach sites in different
   releases, and a run produces one working tree, so a plan holding both would never produce a
   released version that only reported. Alternative declined: a second ticket gated on a field
   soak, which is a ticket that must not run.
3. **What vehicle reports it?** Taken: a logged warning on an injected `neo_font` logger channel.
   Reason: it is a record a maintainer can sweep, and injection keeps the class free of a
   `\Drupal::` call the Standards axis would flag. Alternatives declined: `\Drupal::logger()`
   (Standards), `trigger_error()` (invisible in production), and a status-report row (unnecessary —
   see 4).
4. **Does the module also surface the collision on the status report?** Taken: no. Reason: the
   condition is a static property of a declaration file, so sweeping the sites is a grep, not
   telemetry; a requirements hook would also have to choose between a deprecated hook signature and
   an attribute hook the module's Drupal 10 support does not honour.
5. **Does the message say which of the two entries wins?** Taken: no — it names the font, the
   selector and the role, and says to rename the selector. Reason: which one wins is exactly what
   the sibling plan changes, and an outcome-free message stays true either side of it.
6. **Does anything else learn the rule — the settings form, a second check?** Taken: no. Reason:
   the role select is not where the mistake is made, and filtering there would conceal it.
7. **What does the shipped example become?** Taken: it keeps demonstrating a custom selector with a
   value that is not a role name, and stops declaring the same font key twice. Reason: deleting the
   `selector:` line would leave the property undemonstrated, which is why the example carries it.
8. **Does the README announce the coming refusal?** Taken: yes, in one sentence. Reason: the
   reporting release is the only notice a site gets before the refusal lands, and a log line alone
   does not say what happens next.
9. **Is the site's installed skill copy regenerated in the same ticket?** Taken: yes, through the
   Neo skill-install command, making that ticket a two-repository change. Reason: the source and
   the copy are required to be identical, and leaving them apart is the failure that rule exists to
   prevent.
10. **Which repositories?** Taken: `neo_font` for the check, `neo_font` and `wps` for the
    documentation. Reason: nothing reaches site config, a theme or a custom module; the site repo
    carries only this plan's files and the generated skill copy.

## Further Notes

**How this relates to `neo-font-role-resolver`, and which lands first.** The two plans meet at the
same collision from opposite sides and neither is the other's fix.

- The role-resolver plan changes *what happens* in a collision. By writing every per-font entry
  before any per-role entry, it makes the role token win deterministically, where today the winner
  is decided by a natural-order sort on labels. Its own spec says plainly that this is not the fix
  and that this candidate stays open — a determined loser is still a silently lost entry, and the
  font that declared the selector still has no `.font-{selector}` utility.
- This plan changes *whether anyone is told*. It adds no behaviour to the emission path at all.

**Run the role-resolver plan first.** Not because this plan depends on it — the check is orthogonal
and the two touch different code — but because the collision's outcome should be a decided thing
before the documentation describes the collision, and because both plans add to the module's
service file and its unit test directory. Running them the other way round costs a second
documentation pass and a little merge noise, nothing more. The one place the ordering could have
become a hard dependency is closed deliberately: the warning message says nothing about which entry
wins (Assumed decision 5), so it is correct in either order.

**What is distinct here.** The guard itself, the example and README that ship the unsafe shape, and
the release sequencing that keeps a public-API tightening from breaking a site without notice.
Nothing about the resolver is re-planned.

**No ADR.** The decision worth testing is **warn before refuse** — reporting for one release before
refusing. It is surprising without context (criterion 2: a check that deliberately does not enforce
looks unfinished) and a genuine trade-off (criterion 3: refusing at once is simpler and was
available). It fails criterion 1, hard to reverse: the promotion is one line, the deferral costs a
release, and nothing is locked in either direction. The reason lives in the glossary and in this
spec instead. If the promotion plan later chooses to refuse at discovery rather than move the check
to prepare time — which would make a broken declaration a site-wide failure — that decision may
well earn one, and candidate 4's spec is where it belongs.

**Glossary.** `CONTEXT.md`'s Fonts section gains **selector–role collision** and **warn before
refuse**. Everything else this spec uses — font definition, font type, font role, font selector,
font stack, font face, role map, role resolver — was added by the `neo-font-role-resolver` spec and
is used unchanged. `neo_build`'s **declaration refusal** is referenced by name, as the discipline
the two-release sequence stretches.

**Evidence that the blast radius is smaller than the candidate assumed.** A selector left undeclared
defaults to the definition's id, and an id equal to a role name is already refused before the
selector is ever consulted — so only an explicitly written `selector:` can collide. No
`*.neo.font.yml` discovered on this site declares a selector at all, so this site cannot trip the
new report; the only shape in the repository that would is the example file, which is named
`neo_font.neo.font.example.yml` and is therefore never discovered. That is also what makes the
cross-site sweep before the refusal plan cheap: it is a grep for `selector:` in the declaration
files, not a hunt through runtime state.

**Branch, for pre-flight only.** The `neo_font` checkout sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract
lists the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem —
`pkg work neo_font`, or a deliberate decision to target the feature branch — and it is recorded here
so the run does not rediscover it. No planning decision depends on it.
