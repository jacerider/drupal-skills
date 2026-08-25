# Spec: The font settings plugin is injected the way core supports

**Plan:** `neo-font-settings-injection`
**Created:** 2026-08-23
**Status:** ready
**Source:** `docs/improvements/neo_font.md` (scan 2026-08-22), candidate 5 — "`FontSettings`
injects into a private property `DependencySerializationTrait` cannot restore". Resumed through
`/drupal-spec` in candidate-entry mode with `--auto`, in a `/drupal-backlog` batch: five frontier
rounds, no user present, every must-answer question resolved to its recommendation and recorded
under **Assumed decisions**.

## Problem Statement

The **font settings plugin** needs the **font plugin manager** — it builds the preview tables and
the five font-role selects out of it. It takes it by overriding the base settings plugin's
constructor with a sixth, required argument and storing it in a **private** property. Both halves
are wrong in ways core documents, and both are what PHPStan reports at level 6:

```
FontSettings.php:31  Drupal\Core\DependencyInjection\DependencySerializationTrait
                     does not support private properties.        (see drupal.org/node/3110266)
FontSettings.php:36  Parameter #6 $font_plugin_manager of method
                     FontSettings::__construct() is not optional.
```

The first is not a style preference. The serialization trait's `__sleep()` is compiled into the
base settings plugin, so its `get_object_vars()` runs in the *base* class's scope and cannot see a
subclass's private property. The property is therefore neither listed for serialization nor
recorded as a service id, and `__wakeup()` has nothing to restore. After a round trip the typed
property is uninitialized, and the first read is a fatal `Error` rather than a null — which is
exactly the failure the core issue describes.

The second is the companion. The base settings plugin is annotated `@phpstan-consistent-constructor`
and its own `create()` builds `new static()` with exactly five arguments, so the annotation
documents a real constraint rather than noise: any construction that does not go through this
subclass's own `create()` fatals on the missing sixth argument.

Neither is live today, which is why nothing has caught them. `create()` is the only construction
path, and `neo_font` declares no `variation_allow`, so the variation form — the one settings form in
the stack that is AJAX-cached, and therefore the one that serializes the plugin — is not reachable
for this module. Both are one small change away from being real: allowing variations makes the first
one live, and any refactor of the base class's constructor makes the second one live.

The module is also the odd one out. Three sibling settings plugins in the same stack — `neo_image`,
`neo_loader` and `neo_search` — inject extra services into **protected** properties. `neo_font` is
the only one that uses `private`.

## Solution

Stop overriding the base settings plugin's constructor. The font settings plugin keeps injecting the
font plugin manager, but takes it the way core takes a service in this position: its `create()` calls
the parent's `create()` and then assigns the manager to a **protected** property on the instance it
gets back.

Both findings then disappear structurally rather than being suppressed. There is no constructor
override left for the consistent-constructor rule to object to, the base five-argument signature
works again, and the serialization trait can both see the property and restore it from the container.
The class loses its constructor and gets shorter.

Nothing an administrator sees changes: the same preview tables, the same five selects, the same
stored **font settings**.

## User Stories

1. As a Neo maintainer, I want the font plugin manager restored after the settings plugin is
   serialized and unserialized, so that caching the settings form cannot turn into a fatal on the
   next read of a property that quietly vanished.
2. As a Neo maintainer, I want the font settings plugin constructible from the base settings
   plugin's own five-argument signature, so that the base class's `create()` — and anything that
   copies it — cannot fatal on an argument only this subclass knows about.
3. As a Neo maintainer, I want this plugin to inject services the same way its three siblings in the
   stack do, so that reading one settings plugin teaches the pattern for all of them.
4. As a Neo maintainer, I want PHPStan at level 6 to have nothing left to say about this file, so
   that a later scan of the module spends its findings on something real.
5. As a Neo maintainer, I want it written down that this plugin injects the font plugin manager and
   never the **role resolver**, so that a future simplification does not close a container cycle
   discovering why.
6. As a site builder, I want the font settings form to look and behave exactly as it does today, so
   that a correctness repair costs me nothing.

## Implementation Decisions

**The font settings plugin keeps the font plugin manager, and must not take the role resolver.**
The `neo-font-role-resolver` plan introduces `neo_font.role_resolver`, and the obvious-looking move
— have the settings plugin consume the resolver and drop the manager — is wrong twice over, both
verified against the source:

- *It closes a container cycle.* The settings repository instantiates this plugin **in its own
  constructor**, and the resolver injects that repository. `neo_font.settings` →
  font settings plugin → `neo_font.role_resolver` → `neo_font.settings` fails at container build.
  It is the same cycle that forced the resolver to be a service rather than a method on the manager,
  arriving through the settings plugin instead of the manager.
- *It is the wrong data anyway.* The **role map** answers which font a role already resolves to.
  This form exists to *choose* that font, so it needs the whole declared set — the supported font
  types for the preview tables, the font role list for the selects, and every font definition's id,
  label, font type and font selector for the options. A form that must offer all fonts cannot be fed
  the one already chosen.

The plugin therefore keeps the font plugin manager and injects nothing else, and the class docblock
gains one line saying why, so the cycle is not rediscovered by trial.

**How the manager arrives.** The constructor override is deleted. `create()` calls the parent's
`create()` and assigns the manager onto the returned instance, which is core's modern pattern for a
plugin that needs a service the base class does not have. This is the shape the backlog itself named
as the alternative, and it is the only one of the three candidates that removes both findings by
construction instead of working around them.

**The property.** `protected`, keeping its native type and its current name. Protected is what the
serialization trait requires and what all three sibling settings plugins use; the native type is
kept because an uninitialized typed property fails loudly at the first read, which is the right
behaviour for a service that was never assigned.

**No container fallback, and no service locator.** The alternative remedy — keep the constructor and
make the sixth argument optional, defaulting to a `\Drupal::service()` lookup — clears both findings
too, but it buys them with a nullable parameter that lies about what the class needs, a service
locator call in a class that currently has none, and a constructor override that still has to track
the base class's signature. The site's Standards axis treats `\Drupal::` in a class with a container
as a finding. Declined.

**No PHPStan suppression.** The third option — leave the code and ignore the findings — is not
available: `phpstan.neon` is generated by Neo, committed to the site repo, and per the site contract
never hand-edited.

**No `neo_settings` change.** The `@phpstan-consistent-constructor` annotation on the base settings
plugin is correct and stays: `SettingsBase::create()` really does build `new static()` with five
arguments, so a subclass really must accept that signature, and removing the annotation would hide a
live hazard across every settings plugin in the stack. The base class already supports the fix as it
stands — its `create()` is public, static and returns `static` — so nothing there needs to move. The
plan targets **`neo_font` alone**.

**What this changes for callers.** Six-argument construction stops working; five-argument
construction starts working. There is no caller either way: a grep across
`web/modules/contrib`, `web/modules/custom` and `web/themes` finds no reference to the class outside
its own file, and the backlog's blast-radius baseline found no PHP consumer of `neo_font`'s API
outside the module at all. A site subclassing the font settings plugin and calling
`parent::__construct()` with six arguments would break, which is a shape no site can have without
also registering its own settings plugin; it belongs in the release note, not in an expand–contract
sequence.

**Type annotations.** Array shapes and return types are folded into this file while it is open,
which is the convention the three sibling `neo_font` plans established — the backlog grades a
standalone type sweep Speculative and marks it fold-only. Where the base class leaves a parameter
untyped, the annotation is a docblock rather than a native type, because adding a native type to an
override PHP would treat as narrowing is not legal.

**Ordering against the other three `neo_font` plans.** None. This plan touches one production file
that no other plan touches, and it adds no service, no interface method and no fixture. If
`neo-font-test-suite` or `neo-font-role-resolver` has already created the module's unit test
directory, this plan's test joins it rather than inventing a second layout.

## Testing Decisions

The site contract's **unit** tier, and nothing above it. This is PHP behind a real seam, it reaches
no exported config, and it changes nothing rendered.

- **One unit test class**, in the module's own `tests/src/Unit/`, mirroring the source namespace, run
  by path: `ddev phpunit web/modules/contrib/neo_font/tests/src`. The site's PHPUnit configuration
  declares no `neo_font` suite and is not edited — the contract's stated pattern for a module without
  one, and what all three sibling plans do.
- **The assertions are the two findings made real.** That the plugin can be constructed from the base
  five-argument signature without a fatal; that building it through `create()` leaves the font plugin
  manager on it; and that a serialize/unserialize round trip gives the manager back rather than
  leaving an uninitialized property. The third is the one that matters — it is the only check that
  distinguishes the repair from the bug, and no lint finding can make it.
- **What the round-trip test needs.** A container set on `\Drupal` holding the font plugin manager
  mock, the messenger and the form builder, and core's `ReverseContainer` built over that same
  container — the trait's `__sleep()` uses it to turn a service object back into a service id. Every
  injected service must be registered there, so that the trait replaces each one with an id and no
  PHPUnit mock is ever serialized. No database, no kernel, no fixture module.
- **Construction shape.** The base settings plugin's constructor reads `config`, `variation` and
  `variation_id` out of the configuration array and `configuration` out of the plugin definition, so
  the test supplies those four keys and nothing else.
- **Lint, as a criterion rather than a ticket.** The gate's PHPStan level is 1 and will not see any
  of this, so the ticket carries an explicit criterion to run level 6 against the changed file from
  the command line, without editing the generated configuration. The target is zero findings in that
  file — the two named ones and the folded type coverage together.
- **Nothing visual, nothing config, no build claim.** The settings form is built from the same code
  by the same manager; the module emits no new CSS and touches no exported object.
- **Not covered, deliberately.** The settings form's own rendering. No plan covers it today —
  `neo-font-test-suite` excludes the settings plugin from the nine behaviour-bearing units on
  purpose — and this repair changes how the manager arrives, not what the form does with it. Opening
  form coverage here would be a second plan wearing this one's name.

## Out of Scope

- **Any `neo_settings` change** — the base settings plugin's five-argument constructor, its
  `@phpstan-consistent-constructor` annotation, and its `create()`. All three are correct and are the
  reason this fix is possible; the plan reads them and edits none of them.
- **The same `parameter.notOptional` shape in `neo_image`, `neo_loader` and `neo_search`.** Each
  overrides the base constructor with extra required arguments and so carries the same finding at
  level 6. Each is its own module's candidate on its own module's scan; sweeping them from a
  `neo_font` plan would put three unrelated repositories in these tickets.
- **The role resolver** (candidate 1). This plan consumes nothing from it and is not blocked by it.
  It records why the settings plugin must not consume it, and changes no other consumer.
- **The selector–role collision** (candidate 2), **the declaration refusal work** (candidate 4) and
  **the test suite** (candidate 3). None touches this file, and this file touches none of theirs.
- **The dead injected services and directory property on the font plugin manager** (candidate 6).
  A different class, a different finding, and its own entry.
- **Moving the page-attachment head links** (candidate 7). Untouched.
- **A module-wide type-coverage sweep** (candidate 8). Folded into this file only.
- **Covering the settings form's rendering.** See Testing Decisions.
- **A `neo_font` suite in the site's PHPUnit configuration.** Run by path.

## Assumed decisions

Auto mode took every recommendation below without asking. Each is a must-answer decision that would
force a rewrite if wrong.

1. **Does the new role resolver dissolve this finding — should the settings plugin inject the
   resolver instead of the plugin manager?** Taken: no; it keeps the font plugin manager. Reason: the
   settings repository builds this plugin in its own constructor and the resolver injects that
   repository, so the swap closes a container cycle — and the form needs the whole declared font set,
   which is not what the role map answers.
2. **How is the manager injected — delete the constructor and assign in `create()`, or keep the
   constructor with an optional sixth argument and a container fallback?** Taken: delete the
   constructor and assign in `create()`. Reason: it removes both findings by construction, needs no
   `\Drupal::` call, and leaves nothing that has to track the base class's signature.
3. **Property visibility and typing.** Taken: `protected`, native type kept, name unchanged. Reason:
   protected is what the serialization trait requires and what all three sibling settings plugins
   use; a typed property fails loudly if never assigned.
4. **Direct assignment in `create()`, or a public setter method?** Taken: direct assignment —
   `create()` is in class scope, so it can write a protected property. Reason: a public setter adds
   API surface to a plugin nothing else constructs, and would itself need a test.
5. **Does `neo_settings` change?** Taken: no. Reason: the base class's annotation documents a real
   constraint and its `create()` already supports the fix; the deviation is entirely `neo_font`'s.
6. **Is an expand–contract sequence needed for the constructor signature change?** Taken: no; one
   ticket. Reason: no caller of the six-argument form exists on this site and no PHP consumer of
   `neo_font`'s API exists outside the module; the change *adds* support for the base signature and
   removes a form only `create()` used.
7. **Is the serialization round trip worth a test, given the bug is latent?** Taken: yes, and it is
   the plan's central criterion. Reason: it is the only assertion that separates the repair from the
   bug — the lint findings can be cleared by changes that do not actually fix the restore.
8. **How is type coverage handled?** Taken: folded into this file, verified at level 6 from the
   command line without editing the generated configuration. Reason: the convention the three sibling
   `neo_font` plans set, and the backlog's own fold-only grading.
9. **Which repository?** Taken: `neo_font` alone. Reason: one production file and one test file, both
   in the package; the site repo carries only this plan's files and the glossary addition.

## Further Notes

**No ADR.** The injection shape is a genuine trade-off (criterion 3) and mildly surprising without
the core issue in hand (criterion 2), but it fails criterion 1 — hard to reverse. Undoing it is
re-adding a constructor, and the reason it exists is a one-line core issue reference that belongs in
the class docblock. The cycle note is the part worth keeping, and the glossary keeps it.

**Glossary.** `CONTEXT.md` already carried `neo_font`'s vocabulary from the three sibling specs; it
used **font settings plugin** in the role resolver's entry without defining it. This spec adds that
definition — what the plugin is, what it injects, and why it must not inject the role resolver.

**Where the private property actually bites.** Worth recording, because the shape recurs: the
settings form object holds the plugin on a protected property, and the base settings plugin also
places `$this` into the form array as a `#pre_render` callback. Either reference is enough to
serialize the plugin the moment a settings form is cached. `neo_font` allows no variations today and
its own configuration form is not AJAX-cached, which is precisely why the bug has never fired.

**Branch, for pre-flight only.** The `neo_font` checkout sits on
`feature/neo-build-tailwind-stylesheet`, one commit ahead of `develop`, while the site contract lists
the package as commit-eligible on `develop`. That is `/drupal-run`'s pre-flight problem —
`pkg work neo_font`, or a deliberate decision to target the feature branch — and it is recorded here
so the run does not rediscover it. No planning decision depends on it.
