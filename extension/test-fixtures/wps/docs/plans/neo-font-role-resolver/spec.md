# Spec: Font role resolution has one owner

**Plan:** `neo-font-role-resolver`
**Created:** 2026-08-23
**Status:** ready
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 1 — "Role resolution is
written twice, once per build subscriber". Resumed through `/drupal-spec` in candidate-entry
mode with `--auto`, in a `/drupal-backlog` batch: six frontier rounds, no user present, every
must-answer question resolved to its recommendation and recorded under **Assumed decisions**.

## Problem Statement

`neo_font` exists to answer one question: which declared font serves each of the five font
roles. That rule has no owner. Both build subscribers rebuild it inline from the same three
parts — the role list, the discovered font definitions, and a comparison of each definition's
id against the stored setting — inside the same nested loop, and each then emits its own
format. The two files are the module's hottest (5 and 3 of its last 15 commits) and are 69 and
73 lines of which the duplicated middle is the substance.

The duplication has already cost something. Both subscribers instantiate a font by its
**plugin id** but compare its **definition id**; the two differ whenever a machine name
contains an underscore, and the module's history carries a bug fix for getting exactly that
split wrong in one of the two places. Neither file has a test, and neither can have a
cheap one, because reaching the rule means dispatching a build event.

Both subscribers also resolve settings **eagerly in their constructors**, so constructing
either service does config I/O and snapshots the settings before the event it will answer.
The sibling module with the identical subscriber pair loads its data inside the handler
instead, so this is not the house pattern either.

## Solution

Give the pairing rule one owner: a small **role resolver** service that instantiates the
declared fonts once and answers two questions — what fonts exist, and which font serves each
role. Each build subscriber becomes a consumer that iterates what it is given and emits its own
format, injecting the resolver and nothing else. Neither subscriber knows the font plugin
manager, the settings repository, or the difference between a plugin id and a definition id.

The resolver reads settings when it is asked, not when it is constructed, and it is the first
piece of `neo_font` that can be tested without running a build.

Nothing a site sees changes: the same `font-{selector}` utilities, the same `font-{role}`
tokens, the same `--font-{role}-family` variables and the same `@font-face` rules come out the
other side.

## User Stories

1. As a Neo maintainer, I want the role map written once, so that a fix to it cannot land in
   one subscriber and be missed in the other.
2. As a Neo maintainer, I want the plugin-id-versus-definition-id split to exist in one place,
   so that the bug already fixed once cannot recur in the file that was not touched.
3. As a Neo maintainer, I want the role map covered by unit tests, so that the module's central
   rule stops being verified only by looking at a rendered page.
4. As a Neo maintainer, I want each build subscriber to declare one dependency, so that reading
   either file tells me what it actually needs.
5. As a Neo maintainer, I want settings read at handle time, so that constructing a subscriber
   does no config I/O and cannot answer an event with a stale snapshot.
6. As a site builder, I want the emitted CSS and Tailwind theme data to be identical after the
   change, so that no rebuild of mine produces a different stylesheet.
7. As a theme author, I want `FontInterface` to expose a font's selector, so that consumers stop
   reaching into raw definition arrays for the one property that reaches CSS.

## Implementation Decisions

**Where the rule lives.** A dedicated service, `neo_font.role_resolver`, backed by
`FontRoleResolver` and its interface. It injects the font plugin manager and the module's
settings repository. It is deliberately *not* a method on the font plugin manager: the settings
repository instantiates the font settings plugin in its own constructor, and that plugin injects
the plugin manager — so giving the manager the repository closes a service cycle that fails at
container build. This is the load-bearing reason for the shape and belongs in the class docblock.

**What it answers.** Two methods, both returning maps of font plugin instances:

- the instantiated fonts, keyed by plugin id — one entry per discovered definition, in
  discovery order (which is the plugin manager's natural-order sort by label);
- the **role map**, keyed by role — the font whose definition id the active settings name for
  that role. A role whose configured font id matches no definition is **absent** from the map.

Keying the font list by plugin id, not by selector, is deliberate: two fonts declaring the same
selector must both still emit their faces, as they do today.

**Selector access.** `FontInterface` gains `getSelector(): string`, implemented on `FontDefault`
from the definition. This is what lets both consumers read a font entirely through the plugin
interface. The addition is expand-only, and the documented YAML shape has no key for supplying a
custom plugin class, so `FontDefault` is the only implementation a site can have.

**What the subscribers become.** Each injects only the resolver. Each iterates the font list once
to emit its per-font form, then iterates the role map to emit its per-role form:

- the build-event subscriber writes one `fontFamily` entry per font under the font's selector,
  then one `var(--font-{role}-family)` entry per resolved role, and hands the whole theme
  fragment to the collection in a single call, as today;
- the inline-event subscriber writes a `font-family` declaration per font under `.font-{selector}`,
  a `--font-{role}-family` value per resolved role, and one `@font-face` entry per face of every
  font. It keeps adding the settings config cache tag to the event.

**Emission order.** Every per-font entry is written before any per-role entry, where today the
two are interleaved. Order is only observable when a font's selector equals a role name — the
collision the backlog's second candidate covers — and writing roles last makes the role token
win, which is the outcome the admin setting exists to produce. The generated build inputs the
key order reaches are not tracked in git, so the reordering leaves no diff of its own.

**Settings timing.** The resolver reads the active settings inside its methods, never in its
constructor, and memoises nothing itself: font discovery is cached by the plugin manager and the
active settings are cached by the settings repository, so a second call is already cheap.

**What stays.** The role list stays on `FontPluginManagerInterface` as `getSettingTypes()` — it is
public API and the settings form's source for the same list; the resolver consumes it. The font
plugin manager keeps discovery, processing and instantiation, and learns nothing about settings.

**Type annotations.** Array shapes and return types are annotated on every file these tickets add
or change, folded in here rather than swept module-wide — the backlog grades a standalone type
sweep Speculative and marks it fold-only. Level 6 is passed on the command line for verification;
the generated PHPStan configuration is never hand-edited.

**Repository.** Everything lands in `neo_font`. No site config, theme or custom-module change is
involved; the site repo carries only this plan's files.

## Testing Decisions

Everything here is a real seam behind an interface, so the whole plan verifies at **unit** tier.

- **The resolver** is unit-testable against mocks of the font plugin manager, the settings
  repository and the settings plugin: it needs no container and no database. Its tests cover the
  font list (one instance per definition, keyed by plugin id), the role map (each role paired
  with the font whose definition id the settings name), the absent-role case, and the timing
  guarantee — the settings repository is not touched during construction.
- **`FontDefault::getSelector()`** is unit-testable directly from a definition array.
- **Both subscribers** are unit-testable with a mocked resolver: the build event's collection is
  constructible from scalars, and the inline event from a scope enum case and a boolean. The
  assertions are the emitted payloads themselves — the Tailwind theme fragment on one side, the
  event's CSS data on the other — which is what makes "output is unchanged" a checkable claim
  rather than a promise.
- **Test location and command.** `web/modules/contrib/neo_font/tests/src/Unit/`, run by path:
  `ddev phpunit web/modules/contrib/neo_font/tests/src`. The site's `phpunit.xml` declares no
  `neo_font` suite and is not edited; running by path is the contract's stated pattern for a
  module without one. These are the module's first tests.
- **Beyond unit.** A production asset build is the run's own build gate, not a ticket of its own:
  after the second ticket, `ddev npm run deploy` must succeed and the `font-*` utilities must
  still resolve. No `visual` ticket is warranted, because the byte-level claim is already made by
  the subscriber unit tests.
- **Lint.** The gate's PHPStan level is 1 and will not see the folded annotations, so each ticket
  carries an explicit criterion to run level 6 against its own files from the command line.

## Out of Scope

- **The selector-versus-role collision** (backlog candidate 2). This plan makes the collision
  resolve deterministically in the role's favour as a side effect of emission order; it adds no
  guard, does not touch the example YAML that ships the unsafe shape, and does not change what
  discovery accepts. That candidate stays open and still needs its expand–contract sequence.
- **Warning on an unresolvable role.** A role whose configured font id no longer exists is
  skipped in silence, exactly as today. Deciding when `neo_font` warns and when it refuses is
  backlog candidate 4's subject, and settling half of it here would pre-empt that spec.
- **Relocating discovery-time throws** (candidate 4). Untouched.
- **The private-property and non-optional-argument findings in the settings plugin**
  (candidate 5). Untouched — the settings plugin is not edited by this plan.
- **The dead injected services and directory property on the font plugin manager** (candidate 6).
  That candidate also edits `neo_font.services.yml`, but a different service entry; the two do not
  conflict and are not merged.
- **Moving the page-attachment head links** (candidate 7). Untouched.
- **A module-wide type-coverage sweep** (candidate 8). Folded per file, never standalone.
- **A kernel test over a fixture module** for discovery (part of candidate 3). This plan adds the
  unit layer only; the kernel layer belongs to the test-suite candidate.
- **Any change to the `neo_build` event surface.** `addTailwindTheme` and `addCssValue` are
  consumed exactly as they are; all nine `neo_build` plans are complete and their decisions stand.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that
would force a rewrite if wrong.

1. **Where does the role map live — a new service, or a method on the font plugin manager?**
   Taken: a new `neo_font.role_resolver` service. Reason: the settings repository builds the font
   settings plugin in its constructor and that plugin injects the plugin manager, so a manager
   that injected the repository would close a container cycle.
2. **Do the subscribers keep the plugin manager and just gain a role map?** Taken: no — each
   injects the resolver alone. Reason: the plugin-id-versus-definition-id split is the duplication
   the candidate names, and leaving `getDefinitions()` in the subscribers leaves that split in two
   files.
3. **How do consumers get a font's selector?** Taken: `FontInterface::getSelector()`, implemented
   on `FontDefault`. Reason: additive, and the documented YAML shape offers no way to supply a
   custom plugin class, so no other implementation can exist on a site. Alternative considered and
   declined: returning selector/instance rows from the resolver, which keeps an untyped array shape
   alive in the very seam meant to remove one.
4. **Naming.** Taken: `FontRoleResolver` / `FontRoleResolverInterface` / `neo_font.role_resolver`.
   Reason: the role map is what justifies the seam and the candidate's own vocabulary. Alternative
   declined: `FontResolver`, which reads better beside the font-list method but names the lesser
   half of the job.
5. **Emission order — preserve today's interleaving, or two passes?** Taken: two passes, per-font
   entries first and role entries last. Reason: order is observable only under a selector/role
   collision, and roles-last is the outcome the admin setting expects; the affected build input is
   not tracked in git.
6. **Does the resolver memoise?** Taken: no internal cache; settings read at handle time. Reason:
   it matches the sibling module's subscriber pattern, and both inputs are already cached by their
   owners.
7. **What happens to a role whose configured font id no longer exists?** Taken: absent from the
   role map, silently, as today. Reason: adding a warning is refusal-policy work owned by another
   candidate.
8. **Does the role list move off the plugin manager?** Taken: no, `getSettingTypes()` stays.
   Reason: it is public API and the settings form reads it; moving it breaks callers for no gain
   here.
9. **How is type coverage handled?** Taken: folded into the files these tickets touch, verified at
   level 6 from the command line without editing the generated PHPStan configuration. Reason: the
   backlog grades a standalone sweep Speculative and marks it fold-only.
10. **Which repository?** Taken: `neo_font` alone. Reason: nothing in the change reaches site
    config, a theme, or a custom module.

## Further Notes

**No ADR.** The resolver's shape is forced by a container cycle, which is surprising (criterion 2)
and was a genuine choice between two placements (criterion 3) — but it fails criterion 1, hard to
reverse: the alternative fails loudly at container build the moment anyone tries it, and moving one
internal service with two consumers costs an afternoon. The reason belongs in the class docblock
and in the glossary, both of which this plan writes, rather than in `docs/adr/`.

**Glossary.** `CONTEXT.md` had no `neo_font` section before this spec. It now carries **font
definition**, **font type**, **font role**, **font selector**, **font stack**, **font face**,
**role map** and **role resolver**. Note the deliberate conflict called out there: the code names
the role list `getSettingTypes()`, which describes where roles are stored rather than what they
are — the glossary keeps *font role* and marks "setting type" as the name to avoid, while the
method itself is left alone as public API.

**Branch, for pre-flight only.** The `neo_font` checkout currently sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract
lists the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem —
`pkg work neo_font`, or a deliberate decision to target the feature branch — and it is recorded
here so the run does not have to rediscover it. No planning decision depends on it.

**The example file's `selector: ui`.** Both the shipped example YAML and the README document a
Google font declaring `selector: ui`, which collides with the `ui` role. This plan changes which
side of that collision wins and nothing else; the documentation stays wrong until candidate 2 is
planned.
