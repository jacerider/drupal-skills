# Spec: Neo Build — the prepare step becomes a service

**Plan:** `neo-build-preparer`
**Created:** 2026-08-22
**Status:** ready
**Source:** `docs/improvements/neo_build.md`, scan 2026-08-21, candidate #1 ("The prepare step
lives inside a Drush command"), absorbing candidate #2 (the generated `phpstan.neon`) and the
named items of #5 and #6. Two interview rounds.

## Problem Statement

Prepare — the step that turns the site's Neo extensions into the build's inputs — exists only as
the body of a Drush command. It cannot be called from PHP, cannot be tested, and every sibling
Neo package's build-event subscriber depends on it without anything asserting a byte of what it
writes. The command class is the hottest file in the module (21 of the last 69 commits), carries
eleven constructor dependencies, five static container calls and two deprecated core calls, and
the collection it hands to subscribers is a data bag that also prints to the console through
Drush's own translation helper, which PHPUnit cannot even autoload.

Two of the artifacts prepare writes are wrong today. The generated `phpstan.neon` includes
`extension.neon` whenever the file exists, so on any site that also has
`phpstan/extension-installer` — this one does — PHPStan refuses to run at all and the site's
phpstan gate is dead as written. And its paths list only Neo extensions, so `neo_build` itself
and every PHP-only Neo package (`neo_settings`, `neo_twig`, `neo_font`, `neo_config_file`, …)
are never analysed, even though the contract marks all of them commit-eligible.

A third defect is latent in the same path: when a scope has no primary file, the generated
Tailwind CSS is written to the docroot root instead of beside the primary file, silently.

## Solution

Prepare becomes a service — the **preparer** — with one public method: prepare a scope, return a
prepare result. It gathers the scoped Neo extensions into the collection, dispatches the build
event, renders each artifact through its own read-only generator, writes them, records the scope
state and invalidates the build cache tag. The `neo:build` command becomes a thin shell that calls
the preparer and prints the result's notices and the same status lines it prints today. The
collection becomes pure data: no console output, no Drush helpers, the same eight methods the
five sibling subscribers call, with the same signatures.

While the PHPStan generator is being extracted it is also corrected: `extension.neon` is included
only when `phpstan/extension-installer` is absent; the analysed extensions become every Neo
extension plus every enabled extension whose info file declares `package: Neo` plus
`modules/custom`; and nested extensions whose declared dependencies are not installed on disk are
excluded, so optional-integration code cannot break the gate. To let `neo_build` pass its own
gate, its `entity_print` shim moves into an optional `neo_build_entity_print` submodule (enabled by
an update hook wherever `entity_print` is enabled), and the two `NeoExtensionList` defects and the
unused `NeoCss` method are fixed and removed.

Everything prepare writes on this site must be byte-identical before and after — except the
intended change to `phpstan.neon` — and from now on that is asserted by tests rather than hoped.

## User Stories

1. As a `neo_build` maintainer, I want prepare to be a service with a result I can assert on, so
   that a change to what the build consumes is caught by a test instead of by a broken site.
2. As a `neo_build` maintainer, I want one generator per artifact, so that I can read which
   collection data feeds which file without tracing a 160-line command method.
3. As a sibling Neo package author (neo_icon, neo_font, neo_modal, neo_alchemist, neo_color), I
   want the build event, the collection's `addTailwind*` methods and their signatures unchanged,
   so that my subscriber keeps working without a release.
4. As a site developer, I want `drush neo:build <scope>` (alias `neo`) to behave and print
   exactly as before, so that the npm CLI and my habits are untouched.
5. As a site developer, I want the contract's phpstan gate to actually run on this site, so that
   `/drupal-run` and `/drupal-review` verify PHP instead of aborting on a double include.
6. As a site developer, I want `neo_build` and the PHP-only Neo packages analysed by the generated
   `phpstan.neon`, so that code I am allowed to commit to is code the gate covers.
7. As a maintainer of a site where `entity_print` is enabled, I want the dev-mode print-asset
   shim to keep working after the update, without doing anything by hand.
8. As a maintainer of a site without `entity_print`, I want `neo_build` to pass level 1 without a
   one-file special case in shared code.
9. As an agent running a `/drupal-run` ticket, I want a kernel test that proves prepare writes the
   four artifacts for a scope against a fixture, so that a regression in the write path fails
   in CI rather than on the next `npm run deploy`.
10. As a site developer whose scope has no primary file, I want prepare to tell me so and skip the
    CSS artifact, rather than drop a `tailwind.neo.css` in the docroot root.
11. As the status-report reader, I want the compiled-versions record and the requirements page
    unaffected by any of this.

## Implementation Decisions

### The preparer

- A new `neo_build.preparer` service — distinct from the existing render-time `neo_build` service
  — exposes one operation: prepare a named scope and return a **prepare result**. An unknown
  scope is rejected by the preparer, not by the command.
- The preparer owns every side effect of today's command body, in today's order: reset the
  module and theme extension information; record the scope in Neo state; clear cached library
  definitions; suspend the render-time library rewrite for the duration; build the collection
  from settings and state (host, port, https, dev flag, project root, docroot, module root);
  add every Neo extension as an analysed extension; add every *scoped* Neo extension's
  contributions; dispatch the build event with the collection and the scoped extensions; resume
  the rewrite and clear library definitions again; run the generators; write the artifacts;
  invalidate the `exo_build:build` tag (the name stays — #5 owns the rename).
- The **prepare result** carries the artifacts written (by path) and the notices gathered:
  "extension added", "missing CSS/JS entrypoint skipped", and "no primary file for this scope".
  The preparer does not print; the command prints.
- Cached library definitions are cleared without calling the deprecated
  `LibraryDiscovery::clearCachedDefinitions()`. Drupal 10.3 stays supported; the implementer
  picks the mechanism that is clean on both core lines (the collector's own clear, or the
  `library_info` tag) and says which in the code.
- Project root and docroot resolution move out of the command into a small replaceable service
  the preparer depends on, so a kernel test can redirect writes to a temporary directory. The
  "could not find a project root" case is an explicit failure, not a `false` where a string was
  promised.
- Host, port and https are still read through the existing `NeoBuild` helpers; Neo state is
  read and written through injected state. The helpers themselves are #6's to replace.

### The generators and the partition rule

- One **generator** per **artifact**, four in all — `neo.json`, `neo.tsconfig.json`,
  `phpstan.neon`, `tailwind.neo.css` — behind one small interface: given the collection (and
  the root paths it needs), return the artifact's content and its destination. Generators are
  plain classes constructed by the preparer; they are not tagged services and there is no
  extension point until a site needs one.
- Generators are read-only over the collection. Today the CSS step empties the collection before
  `neo.json` is serialised; that ordering becomes a stated **partition rule**: CSS variables
  (theme keys beginning `--`), base, components, utilities, variants, imports and sources belong
  to the CSS artifact; the remaining theme keys, Vite entrypoints, stylelint globs, icon data and
  the host/port/dev/root/scope flags belong to `neo.json`; TS includes to `neo.tsconfig.json`;
  analysed extensions to `phpstan.neon`. `neo.json` therefore still ships empty
  `tailwind.base/components/utilities/variants/source/import` and a theme without `--` keys —
  the Node-side Tailwind plugin reads exactly those keys.
- The CSS artifact keeps its header comment and the `@plugin` line pointing at the module's
  Tailwind plugin; `NeoCss` remains the renderer of the body (its internals are #3's).
- When a scope has no primary file, the CSS generator produces no artifact and the result carries
  a warning; nothing is written to the docroot root. The other three artifacts are still written.

### The collection

- `NeoBuildCollection` stays one class and stays the object the build event hands to subscribers.
  It loses the console output dependency and every use of Drush's translation helper.
- The eight methods sibling subscribers call — `addTailwindTheme`, `addTailwindThemeItem`,
  `addTailwindBase`, `addTailwindComponents`, `addTailwindUtility`, `addTailwindVariants`,
  `addTailwindSource`, and `addTailwindUtilities` behind `addTailwindUtility` — keep their names
  and signatures. `getExtensions()` on the event is unchanged. The constructor is free to change;
  only `neo_build` calls it.
- Walking an extension's contributions — Tailwind sources and imports, Vite entrypoints (with the
  existence checks that produce "missing entrypoint" notices), TS includes, stylelint globs,
  primary-file detection — moves from the collection into the preparer. The collection keeps
  add/get/clear over its data and nothing that touches the filesystem or prints.
- The three `to*` serialisers leave the collection for their generators.

### The PHPStan generator, corrected

- **Analysed extensions** = every Neo extension (as today) ∪ every enabled module or theme whose
  info file declares `package: Neo` (exact match) ∪ `modules/custom` when it exists. Disabled
  `package: Neo` packages are not analysed. `neo_build` is therefore analysed on every site.
- **Exclusion rule:** within each analysed path, any nested extension (a module or theme whose
  own info file lives below the analysed extension's directory) whose declared dependencies are
  not all installed on disk is added to `excludePaths`. Installed-but-disabled nested extensions
  stay analysed. This is a rule about resolvability, not a list of files.
- `vendor/mglaman/phpstan-drupal/extension.neon` is included only when
  `phpstan/extension-installer` is not installed; when it is installed, nothing is included.
- Level, file extensions and the four `ignoreErrors` patterns are unchanged — including
  `Drupal calls should be avoided`, which `/drupal-review`'s Standards axis owns.
- Paths are emitted relative to the project root as today, in a stable order.

### The `entity_print` shim

- `EntityPrintAssetRenderer` and the container alter that installs it move into a new
  `neo_build_entity_print` submodule of `neo_build`, `package: Neo`, depending on `entity_print`
  and `neo_build`. Its behaviour — swap entity_print's asset renderer so dev-mode prints pick up
  Neo's CSS-as-JS assets — is unchanged and remains dev-mode only.
- An update hook in `neo_build` enables the submodule on sites where `entity_print` is enabled,
  and is a no-op elsewhere. The old service provider is removed in the same release: the feature
  is dev-mode only, so the gap between code update and `updatedb` costs nothing a site would
  notice.
- Under the exclusion rule, the submodule drops out of analysis wherever `entity_print` is not on
  disk and is analysed wherever it is.

### The command class

- `neo:build` keeps its name, alias, argument default (`front`), and its console lines:
  `⟢ [neo] Prepare Scope: <label>`, the per-extension `✓ [neo] Extension added` lines, the
  `⚠ [neo] Missing … skipped` lines, and `⟢ [neo] Prepare Success`. It adds the "no primary file"
  warning. It does nothing the preparer could do.
- While the constructor is being rewritten, the other commands stop reaching into the container
  statically (theme manager and `system.theme` in the scopes command, config factory in cleanup,
  file system in the template command, the plugin cache clearer in the cache-clear command) and
  take injected services instead. Their behaviour and output do not change. `neo-scopes`'
  JSON shape is unchanged — the npm CLI parses it.
- `neo-status`, `neo-dev-*`, `neo-install`, `neo-template` are otherwise untouched.

### Absorbed fixes

- `NeoExtensionList::all()` returns the built list on every call (the confirmed `TypeError` on
  the second un-scoped call), and the undefined `$extensionsToAdd` lookup is removed. The rest of
  #6 stays with #6.
- `NeoCss::convertProperties()` is removed as unused. The rest of #3 stays with #3.
- `neo_build_test` becomes a real kernel fixture (below); its stale `dist/`, the vendored CDN
  bundle nothing but that `dist/` referenced, and the retired *groups* commentary go with it.
  The rest of #5 stays with #5.

### Repositories

- `neo_build` (package, `develop`): the preparer, result, generators, collection changes, command
  changes, the submodule and update hook, the absorbed fixes, the fixture and tests, the README
  and the module's own skill doc.
- `wps` (site, `master`): the regenerated tracked `phpstan.neon`; a `neo_build` suite in the
  site's `phpunit.xml` (the same shape as the four contrib suites already there); the regenerated
  copy of the `neo-build` skill under `.claude/skills` if the module's source changed; this
  spec, the plan, `CONTEXT.md`, and the backlog status lines.
- No other package changes. The package's `version:` field is not touched — release tooling
  owns it.

### Documentation

- README gains a short section on the generated PHPStan configuration: the analysed-extensions
  rule, the exclusion rule, the `extension.neon` condition. The module's skill doc notes that
  `drush neo:build` now reports a missing primary file and what the PHPStan paths cover. The
  site's skill copy is regenerated from the module source, never edited directly.

## Testing Decisions

All PHPUnit work runs by path — `ddev phpunit web/modules/contrib/neo_build/tests/src` — and the
site's `phpunit.xml` gains a `neo_build` suite so `ddev phpunit` alone covers it.

- **Generators — `unit`.** Each generator is tested against a hand-built collection: `neo.json`
  (partition rule honoured: the CSS-owned keys are empty, `--` theme keys absent, list-valued
  keys re-indexed, flags and roots as given); `neo.tsconfig.json` (include list, module typings
  first); `phpstan.neon` (paths from a fixture extension list; `package: Neo` enabled-only;
  `modules/custom` when present; `extension.neon` present iff extension-installer absent — the
  installed check is injectable; the exclusion rule adds a nested extension with a missing
  dependency to `excludePaths` and leaves a disabled-but-installed one alone; ignore list and
  level unchanged); `tailwind.neo.css` (header and plugin line; variables, base rules,
  component rules, utilities, variants reach `NeoCss`; no primary file → no artifact plus a
  warning).
- **Collection — `unit`.** add/get/clear per data family; `addTailwindThemeItem` before/after/
  default positions; deep-merge semantics of the `add*` bulk methods; the eight sibling-called
  signatures exist unchanged (a reflection test, so a rename fails loudly).
- **Preparer — `unit` (kernel).** With the repaired `neo_build_test` fixture (a module carrying a
  front-scoped and a back-scoped Neo library with one CSS and one TS entrypoint each, a missing
  entrypoint to provoke the notice, and a test theme whose CSS entrypoint is the primary file),
  preparing a scope against a temporary project root writes the three root artifacts and the
  CSS artifact beside the primary file, records the scope in state, dispatches the build event
  (a test subscriber adds a theme item and sees it in `neo.json`), and returns the expected
  notices; preparing the other scope excludes the first scope's library; an unknown scope
  throws; a fixture without a primary file yields the warning and no stray file.
- **`NeoExtensionList` — `unit` (kernel).** The regression test for the second un-scoped `all()`
  call, and a scoped call after it.
- **Submodule — `unit` (kernel) for the update hook** (installs `neo_build_entity_print` when
  `entity_print` is enabled, no-op otherwise — `entity_print` can be absent, so the enabled
  branch is exercised by faking the module handler answer) **and `lint` for the renderer
  itself** — with `entity_print` not installed on this site, its body has no tier above lint;
  the exclusion rule is what keeps that honest rather than hidden.
- **Command class — `lint`,** plus a recorded manual run of `drush neo front` and `drush neo back`
  in the ticket. Drush commands have no tier above lint here; the behaviour lives in the preparer
  where it is tested.
- **Byte-identity — a ticket criterion, not a tier.** Before any change, prepare is run for
  `front` then `back` (the order the CLI uses) and the four artifacts are captured per scope as a
  baseline; after the extraction the same sequence yields identical `neo.json`,
  `neo.tsconfig.json` and `tailwind.neo.css`, and a `phpstan.neon` that differs only by the
  intended rules (no `includes`, the additional analysed extensions, the submodule excluded).
  The tracked `neo.tsconfig.json` therefore ends in the state it started in; only `phpstan.neon`
  shows a site-repo diff.
- **The gate itself — `lint`.** After the regenerated `phpstan.neon` is in place, the contract's
  own phpstan command is run on a changed file and exits 0 — the proof that #2 is closed on this
  site.
- **Docs — `lint`.**

No `config` tier: nothing here lands in exported config. The compiled-versions record is not
rewritten by prepare, and no ticket needs a Vite build.

## Out of Scope

- `NeoCss` beyond deleting `convertProperties()` — its dead branches, parallel storages and
  comparator are candidate #3.
- The npm CLI's exit-code behaviour (#4).
- The rest of #5: the dead path processor, the vite-config controller and route, the
  `vite-dev-client` branch, the unused glob plugin, the `exo_build:*` tag rename.
- The rest of #6: static state helpers, the per-call manifest, the dev-server triad.
- Scope as a plugin type (#7) and the DDEV assumptions (#8).
- Splitting the collection into per-artifact objects, or making generators a tagged extension
  point — declined: no caller needs either, and the public edge is the collection as it is.
- Removing the `Drupal calls should be avoided` ignore — declined: it would redden the gate
  across the Neo packages for a standard the review skill already enforces.
- Analysing disabled `package: Neo` packages, or `jacerider/*` packages outside the Neo family
  (`sync`, `valet`) — declined in favour of the `package: Neo` rule; a future rule can widen it.
- Fixing the ~22 pre-existing level-1 findings in the packages the new rule admits
  (`neo_config_file`, `neo_settings`, `neo_font`, `neo_favicon`, `neo_site_settings`,
  `neo_image`, `neo_menu_link`) — each is backlog material for its own package.
- Any release, tag or push.

## Further Notes

- **Every site regenerates `phpstan.neon` on its next prepare.** On sites with
  `phpstan/extension-installer` the gate starts working; on sites without it nothing changes
  except the wider paths. A whole-tree `phpstan analyse` will report the pre-existing findings
  above; per-file runs (what the pipeline's `lint` tier does) are unaffected.
- **Sites with `entity_print`** get `neo_build_entity_print` enabled by `updatedb`; the release
  note should say so.
- **The contract's phpstan row** (`.claude/drupal.md`) currently says "available" about a gate
  that aborts; once this plan lands, re-run `/drupal-setup` in drift mode so its note reflects a
  working gate. That file is not hand-edited by this plan.
- **`neo.tsconfig.json` is tracked and scope-dependent** — a single-scope prepare rewrites it for
  that scope alone. The byte-identity procedure above runs both scopes in CLI order for exactly
  that reason.
- **ADRs:** none. The two decisions that came closest — the `package: Neo` rule and the
  submodule — are both reversible by regenerating or by another update hook, so they fail the
  *hard to reverse* criterion; neither is surprising to a reader of the generator or the
  submodule's description.
- **Glossary:** preparer, prepare result, artifact, generator, analysed extensions, exclusion
  rule, and `neo_build_entity_print` were added to `CONTEXT.md` during the interview; the
  module's pre-existing vocabulary (scope, Neo library, Neo extension, primary file, prepare,
  build event, collection, compiled-versions record) was recorded there first.
