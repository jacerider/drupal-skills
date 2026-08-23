# neo_build — improvement backlog

Maintained by `/drupal-improve`. Candidates are ordered by strength; statuses are kept forever
(`open`, `planned → docs/plans/{plan}/`, `rejected — {reason}`) so a later scan does not
re-argue a settled case. Lives in the site repo on purpose: writing into the package checkout
would dirty a repo that pre-flight requires clean. Another site scanning `neo_build` will not
see this file.

## Scan 2026-08-21

- **Target:** `web/modules/contrib/neo_build` on `develop`, clean, v1.0.65 (commit-eligible per
  `.claude/drupal.md`).
- **Size:** 18 PHP classes + `.module`/`.install` ≈ 4,750 lines of PHP; Node toolchain
  (`tools/`) ≈ 1,080 lines; `neo_build_test` sub-module; Nightwatch helpers.
- **Churn (18 months):** 69 of 111 commits. `src/Commands/DrushCommands.php` 21,
  `neo_build.module` 8, `src/NeoBuild.php` 6, `neo_build.install` 5, `tools/neo-cli.cjs` 4,
  `src/NeoBuildCollection.php` 4. Active module — worth the evening.
- **phpcs (Drupal, DrupalPractice), whole module:** 5 findings in PHP sources — 4 `\Drupal::`
  warnings in `DrushCommands.php` (299, 300, 448, 729), 1 class-prefix warning in
  `tests/TestSite/NeoTestSiteSetup.php`. The other 2,280 are JS (`neo_build_test/dist/lib/cdn.min.js`
  alone: 2,263) — noise that makes a whole-module sweep unreadable.
- **phpstan:** the contract's gate command **aborts** on this site — the Neo-generated
  `phpstan.neon` includes `vendor/mglaman/phpstan-drupal/extension.neon` while
  `phpstan/extension-installer` is also installed; PHPStan 2.2.6 refuses the double include and
  exits 1 without analysing. Run with a temp config instead: **level 1 (the gate's level): 8
  real errors** — the module would fail its own gate if it were in `paths:` (it is not, see #2).
  **Level 6: 155** — 84 `missingType.iterableValue`, 25 `missingType.return`, 10
  `missingType.parameter`, 7 `\Drupal::` in classes, 29 logic/shape findings. Per file:
  `NeoCss` 30, `DrushCommands` 24, `NeoBuildCollection` 19, `NeoExtensionList` 11,
  `EntityPrintAssetRenderer` 10, `neo_build.module` 10.
- **drupal-check:** not installed (`vendor/bin/drupal-check` absent) — skipped.
- **Tests:** 0 PHPUnit tests. Nine classes carry real behaviour (`NeoBuild`, `NeoExtensionList`,
  `NeoLibrary`, `NeoExtension`, `NeoManifest`, `NeoCss`, `NeoBuildCollection`,
  `NeoInlineCssGenerator`, the prepare body of `DrushCommands`) — 0/9 covered. What exists is
  for *other* modules' browser tests: 4 Nightwatch commands, 1 assertion, a shared
  `TestSetupInterface`. `phpunit.xml` has no `neo_build` suite; `unit` tickets run by path
  (`ddev phpunit web/modules/contrib/neo_build/tests/src`).
- **Blast radius baseline:** `NeoBuildEvent` subscribers in 5 siblings (neo_icon, neo_font,
  neo_modal, neo_alchemist, neo_color) calling the collection's `addTailwind*` API;
  `NeoBuildInlineEvent` subscribers in 6 (neo_font, neo_alchemist, neo_color, neo_tooltip,
  neo_form, neo_loader) calling `addCssValue`/`addCacheTags`/`getThemeName`; `neo_build`
  service injected by neo_color (`PalletForm`, `PalletAccessControlHandler`);
  `NeoBuild::getNeoState()` called statically by neo_alchemist `BuildAdvisor`;
  `neo_build/front|back` libraries depended on by `neo_front`/`neo_back`. This site: 18 neo
  extensions, 84 `neo:` libraries across 18 `*.libraries.yml`, 16 `*.info.yml` with `neo:`.
- **No `CONTEXT.md`, no ADRs** in this site — vocabulary below is the module's own
  (README/SKILL): *scope*, *neo: library*, *entrypoint*, *dev mode / HMR*, *prod build*,
  *manifest*, *prepare* (the `drush neo:build` step that writes `neo.json`,
  `neo.tsconfig.json`, `phpstan.neon` and `tailwind.neo.css`), *primary file*
  (the scope's `tailwind.neo.css` owner), *collection* (`NeoBuildCollection`).

---

### The prepare step lives inside a Drush command

**Strength:** Strong
**Where:** `src/Commands/DrushCommands.php` (`neoBuild()` 73–152, `buildTailwindCss()`
163–235), `src/NeoBuildCollection.php` (`OutputInterface` ctor arg 21/122, `dt()` at 339,
816, 834; `toNeoJson()`/`toTsJson()`/`toStanYaml()` 914–950), `drush.services.yml`.
**Friction:** The hottest file in the module (21 of 69 commits) is a 792-line command class
with 11 constructor dependencies, 5 `\Drupal::` calls (4 phpcs warnings), 24 phpstan-6
findings including two calls to `LibraryDiscovery::clearCachedDefinitions()` (deprecated
11.1, removed in 12) and `getRoot()` returning `false` against a `string` contract. The
*prepare* contract — scoped extensions → `tailwind.neo.css` → `neo.json` /
`neo.tsconfig.json` / `phpstan.neon` → `exo_build:build` invalidation — exists only as a
command body: not callable from PHP, not testable, and every sibling `NeoBuildEvent`
subscriber depends on it. `NeoBuildCollection` is a data bag that also prints: it takes
`OutputInterface` and calls Drush's `dt()` (defined in `vendor/drush/drush/includes/output.inc`,
not autoloaded under PHPUnit), and it owns four unrelated artifacts (vite/tailwind, TS include
list, phpstan config, stylelint globs) behind ~45 public methods — shallow: a reader must know
which `add*` feeds which file.
**Change:** A `neo_build.preparer` service — `prepare(string $scope): PrepareResult` — that
builds the collection, dispatches `NeoBuildEvent`, and hands the result to one generator per
artifact (`NeoJson`, `TsConfig`, `PhpStan`, `TailwindCss`). The collection loses the output
interface and `dt()` and becomes pure data; the drush command becomes a thin shell that calls
`prepare()` and prints. `neo:build`'s name, aliases and output lines stay.
**Blast radius:** internals, with one public edge — the collection's `addTailwind*`,
`addTailwindThemeItem`, `addTailwindVariants`, `addTailwindSource`, `addTailwindUtility`,
`addTailwindComponents`, `addTailwindBase` are called by 5 sibling subscribers and must keep
their signatures; the ctor is only called by neo_build and is free. Expand–contract: add the
service beside the command, make the command delegate, then delete the private methods.
**Verified by:** unit (generators, collection), kernel (prepare for a scope writes the three
root files and the primary `tailwind.neo.css`) — by path, no suite in `phpunit.xml` yet.
**Status:** planned → docs/plans/neo-build-preparer/ (spec 2026-08-22; absorbs #2, the `convertProperties` / `$extensionsToAdd` / `neo_build_test` items of #5, the entity_print shim → `neo_build_entity_print` submodule of #5, and the `all()` return fix of #6)
**Note:** absorbs #2 (make the `phpstan.neon` generator fix its first ticket) and the
`NeoCss::convertProperties` / `$extensionsToAdd` items of #5.

### Generated `phpstan.neon` breaks the gate and skips `neo_build`

**Strength:** Strong
**Where:** `src/NeoBuildCollection.php::toStanYaml()` 940–950, `DrushCommands::neoBuild()`
116–119 and 146; the site's tracked `phpstan.neon`.
**Friction:** `toStanYaml()` appends `includes: vendor/mglaman/phpstan-drupal/extension.neon`
whenever that file exists. This site also has `phpstan/extension-installer`, which registers the
same file, and PHPStan 2.x aborts: *"This file is included multiple times … exit 1"* — the
contract's phpstan gate is dead as written (verified 2026-08-21; `/drupal-setup` recorded it as
available). Paths come from `NeoExtensionList::all()` — only extensions with `neo:` info or a
`neo:` library — so `neo_build` itself (and any PHP-only neo package) is never analysed; at the
gate's own level 1 it carries 8 errors (`EntityPrintAssetRenderer` ×4 `class.notFound`,
non-ignorable; `DrushCommands` ×2 deprecated; `NeoExtensionList` ×2 undefined variable).
**Change:** Include `extension.neon` only when `phpstan/extension-installer` is absent (or drop
the include and require extension-installer, documented); always add `neo_build`'s own path and
decide the rule for PHP-only neo packages (opt-in `neo: { phpstan: true }` or every
`jacerider/*`). Revisit the `Drupal calls should be avoided` ignore while there.
**Blast radius:** public — `phpstan.neon` is tracked in every site and rewritten on the next
prepare in all of them; sites without extension-installer must still get the include.
**Verified by:** unit (generator), lint (run the contract's gate command after a prepare and
assert exit 0).
**Status:** planned → docs/plans/neo-build-preparer/ (absorbed by #1: `extension.neon` only when extension-installer is absent; analysed = Neo extensions ∪ enabled `package: Neo` ∪ modules/custom; nested extensions with missing dependencies excluded; `Drupal calls` ignore kept)

### `NeoCss` — 1,162 untested lines with dead branches

**Strength:** Strong
**Where:** `src/NeoCss.php`; sole consumer `DrushCommands::buildTailwindCss()`.
**Friction:** The module's largest class is pure PHP — no Drupal dependency — and has the
module's most phpstan-6 findings (30). `convertProperties()` is unused (148, `method.unused`);
`if ($this->hasLayeredRules() && FALSE)` (988) permanently disables the `@layer` declaration
block; two parallel storages "for backward compatibility" (`rules`/`mediaQueries` vs `layers`)
duplicate `addProperty()`, `removeRule()` and `toCss()` logic; `sort()` returns `1` when only A
has `apply` *whether or not* the dependency check passed (566–575), so the dependency branch is
dead and the comparator is not a total order; `addVariant()` is the one non-fluent mutator;
`removeImport()`/`removeSource()` are copies. Its output is every scope's primary
`tailwind.neo.css` in every site — and nothing asserts a byte of it.
**Change:** Characterisation tests first (`toCss()` for variables, layers, nested rules,
`apply` ordering, variants, minify); then delete the dead branches, fold the non-layered path
into a default layer, make `sort()` an honest weight-then-dependency order.
**Blast radius:** internals (no sibling references `NeoCss`). Output ordering of
`tailwind.neo.css` may shift — diff this site's `front`/`back` before and after.
**Verified by:** unit.
**Status:** planned → docs/plans/neo-build-tailwind-stylesheet/ (spec 2026-08-22; was blocked on
docs/plans/neo-build-preparer/, which completed the same day — ticket-writing can start). The interview overturned three claims above and the
spec follows the evidence: (1) the non-layered path **must not** fold into a layer — it is where
every `@utility` lands, and Tailwind 4 requires them top-level; (2) the comparator's dependency
branch is not merely bypassed, it is unreachable — it runs only over layered rules and every
`apply` rule is a top-level `@utility`, so `sort()` reduces to weight-then-selector rather than
becoming "honest"; (3) the trailing `@import` is load-bearing, not a bug — it gives theme
`@theme` blocks precedence over module ones, which `rhls/front` and `jost/front` depend on
(ADR 0001). Also settled: media queries and the base/utilities/custom layers are removed (0
`@media` and only `@layer components` across all 14 stylesheets on the 7 sites), camelCase
conversion and nested selectors are removed (unexercised everywhere), 16 of 23 public methods
are pruned, and the class is renamed to say it renders one artifact. `addTailwindBase()` leaves
the collection and `neo_font` changes with it — a documented exception to the preparer spec's
frozen-signature list. Output is expected byte-identical; a diff is a bug.

### The build CLI reports success whatever Vite did

**Strength:** Strong
**Where:** `tools/neo-cli.cjs` — `execAndShow()` 72–79 swallows the exit status; `runVite()`
225–235 resolves unconditionally; `runViteProd()` 208–217 calls `cli()` without awaiting and
prints "All builds completed successfully" unconditionally; `cli()` 566–571 exits 0 in `.then()`
regardless; `runNightwatch()` 472–476 trusts `npm run deploy`'s exit.
**Friction:** A failed Vite/esbuild transform leaves stale `dist/` and exits 0 — a known trap
(recorded: *"`npm run deploy` says 'All builds completed successfully' and exits 0 even when a
transform failed; grep the log, verify the bundle"*). The Nightwatch runner's own "never test
stale assets" guard is void for the same reason, and a deploy pipeline cannot detect a broken
build.
**Change:** Propagate exit codes: `execAndShow()` returns status, `runVite()` rejects on
non-zero, `runViteProd()` awaits each scope and stops at the first failure, cleanup still runs
but the process exits non-zero.
**Blast radius:** public behaviour of every site's build — a build that used to "pass" may now
fail; that is the point. No API.
**Verified by:** build (the contract's build gate): `ddev npm run build:front` with a
deliberately broken `.ts` must exit non-zero, then restore. **Flagged:** no PHP tier covers
Node code; this is a manual build-gate check, not a PHPUnit test.
**Status:** planned → docs/plans/neo-build-exit-codes/ (spec 2026-08-22; fatal steps = dev-mode
toggle, prepare, compile, type check — signal exits are not failures; stop at the first failing
scope; build cleanup always unlocks but the compiled-versions stamp only happens on success; no
escape hatch; also absorbs the `getNeoStatus()` blind spot that lets `guardTestAssets()` pass on an
unreadable status. Every ticket is `lint` tier with scripted build-gate checks — a Node test
runner was declined.)

### Dead weight: routes, processors, plugins and fixtures nothing reaches

**Strength:** Strong
**Where / evidence:**
- `src/PathProcessor/PathProcessorNeoBuildAsset.php` rewrites `/api/neo/asset/*` — no route
  defines `/api/neo/asset` anywhere in the codebase (0 hits).
- `src/Controller/NeoBuildViteConfigController.php` + route `/api/neo/vite.config.json` read
  `DRUPAL_ROOT/../.neo/vite.config.json`; nothing writes `.neo/` (the `plugin/` era that did
  was deleted).
- `vite-dev-client` branch in `NeoBuild::processLibraries()` 59–65 — the library is commented
  out in `neo_build.libraries.yml`; no sibling declares one.
- `tools/neo-vite-glob-plugin.ts` — imported by nothing (`vite.config.ts` uses `neoVite` and
  `neoVitePost` only) and hard-codes `/var/www/html/web/themes/front/src/css/front.css` (31)
  in a package shared by ~30 sites.
- `NeoCss::convertProperties()` (unused), `$extensionsToAdd` (`NeoExtensionList` 65, never
  defined), the commented canvas block in `hook_module_implements_alter`, the commented
  messenger in `hook_library_info_alter`.
- `exo_build:build` / `exo_build:build:dev` cache tags (`NeoBuildInlineEvent` 57–61,
  `DrushCommands` 151) — the predecessor's name; works, misleads.
- `src/Asset/EntityPrintAssetRenderer.php` + `NeoBuildServiceProvider` extend
  `Drupal\entity_print\Asset\AssetRenderer`; `entity_print` is not installed here → phpstan
  `class.notFound` is **non-ignorable** in any site without it.
- `modules/neo_build_test` ships `dist/lib/cdn.min.js` (6,831 lines → 2,263 of the 2,285 phpcs
  errors in a whole-module sweep), its `libraries.yml` documents the retired *groups* concept
  (`$settings['neo']['groups']`, `neo: { group: custom }`), and no test references the module.
**Change:** Delete the first five outright. Rename the tags with a one-release dual-invalidate
(`NeoInlineCssGenerator` persists monitored tags in state; sibling subscribers add their own via
`addCacheTags`). Move the entity_print shim into an optional `neo_build_entity_print`
submodule (or `class_exists` guard + path-scoped phpstan exclude). Make `neo_build_test` a real
fixture for a kernel test or drop its `dist/`.
**Blast radius:** internals, except the entity_print shim — sites with `entity_print` need the
submodule enabled (update hook + release note; expand–contract: ship submodule, auto-enable
where entity_print is present, then remove the service-provider alter).
**Verified by:** lint (phpstan level 1 over the whole module reaches 0 non-deprecated errors),
kernel for the shim if kept.
**Status:** planned → docs/plans/neo-build-dead-weight/ (spec 2026-08-22; the remainder after
neo-build-preparer absorbed `convertProperties`, `$extensionsToAdd`, the entity_print shim and
`neo_build_test`: five outright deletions — path processor, vite-config controller + route,
`vite-dev-client` branch + libraries file, glob plugin, the two commented blocks — plus
`exo_build:build` → `neo_build:build` with constants on the preparer and an update hook that
regenerates the inline CSS. No dual-invalidate: no site carries both `neo_build` and `exo`.
**Evidence correction:** the *live* `canvas` block in `hook_library_info_alter` is not dead —
`canvas` is installed on a sibling site — only the commented one in `hook_module_implements_alter`
goes.)

### `NeoExtensionList` / `NeoBuild`: hidden state and a confirmed TypeError

**Strength:** Strong
**Where:** `src/NeoExtensionList.php::all()` 49–89, `getLibrary()` 104–113;
`src/NeoBuild.php::processLibraries()` 43–56, static state helpers 233–273,
`getViteDevServerUrl()` 226–228, `getNeoSetting()` 257–273.
**Friction:** `all()` with no scope returns the *undefined* `$neoExtensions` once the built list
is cached — **confirmed 2026-08-21**: second call → `TypeError: Return value must be of type
array, null returned`. Latent only because every caller happens to call it once per process
(`neo_build_requirements`, `neoBuild()` whose second call is scoped, `neoBuildCleanup()`); the
status report page plus any other un-scoped caller in one request will 500. `getLibrary()` has
no return on two paths (`return.missing` ×2). `processLibraries()` constructs a `NeoManifest`
(`file_exists` + read + `json_decode` of the **active theme's** manifest) on every call — once
per extension during library discovery (257 modules + 11 themes on disk) — so libraries
discovered during an admin-theme request resolve against the back theme's `dist/`. State is
reached statically (`\Drupal::state()` ×4; `NeoBuild::getNeoState()` is called from
neo_alchemist `BuildAdvisor` and 10× inside `DrushCommands`); `getViteDevServerUrl()` reads
`$_ENV['DDEV_PRIMARY_URL_WITHOUT_PORT']` unguarded; `getNeoSetting()` overwrites `host` and
`https` from `$_SERVER`, making those `$settings['neo']` keys dead. "Is the dev server up?" is
answered three ways (`DrushCommands::devServerAnswering()`, `neo-cli.cjs devServerRunning()`,
`NeoBuild::getViteDevServerUrl()`).
**Change:** `all()` returns the built cache; `getLibrary()` returns `?NeoLibrary` on every
path; one lazily-loaded manifest per theme per request; `StateInterface` injected with the
static helpers kept as thin wrappers for siblings (expand–contract); a single `DevServer` value
(url, port, answering) owned by one class and used by status, rewrite and the CLI's JSON.
**Blast radius:** public edge — `NeoBuild::getNeoState()/setNeoState()` (neo_alchemist) and the
`neo_build` service's `isDevMode()` (neo_color) keep their names.
**Verified by:** unit (`NeoExtensionList` with mocked extension lists — the `all()` regression
test first), kernel (library alter end-to-end for a `neo:` library in dev and prod).
**Status:** planned → docs/plans/neo-build-hidden-state/ (spec 2026-08-22; the `all()` return fix
shipped with docs/plans/neo-build-preparer/. The remainder is specced: a `neo_build.manifest_resolver`
service owning active scope → dist root → per-theme manifest, resolving by the library's scope rather
than the active theme, warning only when a *built* scope lacks the entrypoint; a `neo_build.dev_server`
service retiring the `:5173` hardcode and unifying the two PHP/Node probes; `StateInterface` injected
with the three statics kept as docblock-deprecated wrappers and `BuildAdvisor` moved to `@?neo_build`;
`preventAlter` made an instance flag; `getLibrary()` given `?NeoLibrary`; the dead `host`/`https`
settings deleted end to end. ADR 0002 records deriving the render-time scope instead of persisting it.
**Not** absorbed: the scope plugin type (#7), left untouched. Spec amended 2026-08-22 to absorb the
surviving part of #8 after that candidate was rejected — the dev server reads the DDEV origin through
`getenv()` and refuses when it is absent, at `neo:build:dev:enable`, on the status report and in
`neo-vite.cjs`'s `buildServer()`; it depends on the dev-mode toggle being a fatal step, which
docs/plans/neo-build-exit-codes/ already built.)

### Scope is a plugin type that nothing consults

**Strength:** Worth exploring
**Where:** `src/ScopePluginManager.php` + `neo_build.neo_build_scopes.yml`; hardcoded
`['front', 'back']` in `neo_build.module` `hook_library_info_build()` 79,
`NeoInlineCssGenerator::generate()` 62, `NeoExtension` default scope 64,
`DrushCommands::neoTemplate()` 720–723; admin-theme pruning in `neoBuildScopes()` 298–306.
**Friction:** The plugin manager validates the `neo:build` argument and supplies labels; every
behaviour that varies by scope hardcodes the two names. Enabling the commented-out `shared`
scope would produce no CSS file and no library and nobody would be told. Deletion test:
removing the plugin type relocates a two-line constant; keeping it means five call sites should
read from it.
**Change:** Decide: (a) make scopes real — generator, library build, extension defaults and the
template command read the manager — or (b) delete the plugin type for a constant. (b) unless a
third scope is planned; that is a grill question.
**Blast radius:** internals; `drush neo-scopes --format=json` is consumed by `neo-cli.cjs` and
must keep its shape.
**Verified by:** unit/kernel.
**Status:** planned → docs/plans/neo-build-scope-constant/ (spec 2026-08-22; option (b) chosen —
the plugin type, its YAML, its service and its alter hook are deleted for a backed `Scope` enum
carrying id, label, description and theme name. No site in nine has ever added a scope, nothing
implements the alter hook, and every declared `neo: scope:` value is front or back.)
**Evidence corrections:** the count was five call sites; it is seven. The plugin type does *not*
buy nothing — it is the build CLI's only source of truth for the scope list, and the enum inherits
that role. Two frictions the candidate did not name are absorbed: (1) `NeoBuildInlineEvent` calls
the scope a *theme name* and `neo_form` reads it as a theme id, working only because scope ids and
theme machine names collide — renamed outright, `neo_form` moves with it and narrows its settings
form to the two scopes; (2) the admin-theme pruning in `neoBuildScopes()` makes the front scope
unreachable from the build CLI on any site whose default theme is also its admin theme —
`carpenters-vr` and `nasrcc-oowl` — while `drush neo front` still prepares it; the pruning is
deleted, taking the command's only theme-manager dependency with it. Also settled: scope identity
(a scope's id **is** its theme's machine name) is promoted to a rule; the dead `NEO_SCOPE` export
is deleted; the corrected active-scope rule is settled here and implemented by
docs/plans/neo-build-hidden-state/, with ADR 0002 amended in place. An ADR for closing the set was
declined — not hard to reverse.

### DDEV assumptions baked into the runtime

**Strength:** Speculative
**Where:** `NeoBuild::getViteDevServerUrl()` (`DDEV_PRIMARY_URL_WITHOUT_PORT`),
`tools/neo-vite.cjs` `buildServer()` (`DDEV_PRIMARY_URL` origin, `.ddev.site` CORS regex),
`DrushCommands::neoBuildInstall()` (`.ddev/config.yaml` edits, `DDEV_PROJECT`),
`devServerAnswering('localhost')`.
**Friction:** A non-DDEV environment gets `":5173/"` as the dev server URL and a CORS regex that
rejects it. README says the module "was built to be used with DDEV" — a documented constraint,
not an accident, and every known site is DDEV.
**Change:** One `$settings['neo']['dev_server_url']` with DDEV as the default source — only when
a non-DDEV site appears.
**Blast radius:** public config key; expand–contract trivial (new key, DDEV fallback).
**Verified by:** unit.
**Status:** rejected — the trigger the candidate set itself is unmet, and two of its three sites
were stale. Checked 2026-08-22 across 45 local sites: every site carrying `neo_build` runs DDEV,
the four non-DDEV checkouts (`ashenrayne`, `busted-ne`, `exo-skeleton`, `wps-v1`) have no
`neo_build`, no site sets `$settings['neo']` at all, no site uses a hostname outside `.ddev.site`,
and neither the sites nor the package have CI. A settings key and a fallback branch in both PHP
and Node that no environment can exercise would be debugged the day the first non-DDEV site
appears anyway. `neoBuildInstall()` is already non-DDEV-safe (`file_exists()` on
`.ddev/config.yaml`, `is_dir()` on `.ddev`, and a `getenv('DDEV_PROJECT')` branch on its closing
message), and the port hardcode this shares code with belongs to #6. What survived is a guard, not
portability, folded into docs/plans/neo-build-hidden-state/ (spec amended 2026-08-22): the dev
server service reads the origin through `getenv()`, `drush neo:build:dev:enable` refuses and names
the variable when it is absent, `neo:build:status` reports that cause instead of `":5173/"`, and
`buildServer()` in `neo-vite.cjs` refuses instead of composing `"undefined:5173"`. The `.ddev.site`
CORS regex is deliberately unchanged — once the server refuses without the variable, the regex is
unreachable off DDEV. An ADR was declined: not hard to reverse. Do not re-suggest without a real
non-DDEV target.

---

## Review 2026-08-22 — `/drupal-review neo-build-tailwind-stylesheet`

Three candidates raised by the two-axis review of `feature/neo-build-tailwind-stylesheet`
(`neo_build` 7 commits off `develop`, `neo_font` 1). None is a defect in what the plan asked
for — the plan's byte gate held and no acceptance criterion was falsely checked. All three are
things the plan's own removals left behind or newly exposed, verified in this checkout rather
than inferred. Numbering continues the 2026-08-21 scan.

### camelCase and nested selectors survived on evidence, with nothing recording why

**Strength:** Strong
**Where:** `src/Generator/TailwindStylesheet.php` — `convertPropertyName()` (154),
`processNestedProperties()` (287), `normalizeNestedSelector()`, `formatRule()`'s recursion;
`addRule()` (363) calls the pair unconditionally. Consumer:
`web/themes/contrib/neo_theme/neo_base/neo_base.info.yml`.
**Friction:** The `neo-build-tailwind-stylesheet` spec ordered both removed — "*`convertPropertyName()`,
`processNestedProperties()`, `normalizeNestedSelector()` and `formatRule()`'s recursion go*" —
on the finding that neither had a user across seven sites, and Out of Scope explicitly declined
"*Keeping camelCase or nested-selector support against a future need*". Ticket 05 refused the
removal on hard evidence: the byte gate moved 46 lines, because `neo_base` — the shared base
theme every site inherits — declares its form utilities exactly that way:

```yaml
    .form-label:
      display: block
      marginBottom: calc(var(--spacing))
      fontSize: var(--form-item-label-font-size, var(--text-sm))
    .form-item-border:
      borderColor: 'var(--form-item-border)'
      '&:hover':
        borderColor: 'var(--form-item-border-hover)'
```

The refusal was correct and was honestly marked `[!]`. **The protection is what is missing.**
Ticket 02 deliberately excluded camelCase and nesting from the characterisation suite, so the one
stylesheet behaviour now *proven* load-bearing on all seven sites is the only one the new 265-line
suite does not pin. Neither method's docblock says a word about `neo_base`. The evidence lives
solely in `docs/plans/neo-build-tailwind-stylesheet/tickets/05-*.md` — inside `/docs`, which
`.gitignore` line 140 excludes, so it exists on one machine and reaches no other developer. The
next reader of the class meets two private helpers with no caller-facing justification and the
spec's own instruction to delete them.
**Change:** Characterisation tests for both paths — a camelCase property emitted kebab-cased, and
a `'&:hover'` key emitted as its own nested rule — plus a docblock on each method naming
`neo_base.info.yml` as the live consumer and the seven-site blast radius. No behaviour change.
**Blast radius:** none as proposed (tests and docblocks only). The behaviour being protected has
every site's form styling behind it.
**Verified by:** unit.
**Status:** planned → docs/plans/neo-build-flat-declarations/ (spec 2026-08-22) — **the interview
reversed the proposal.** Rather than pin the machinery and explain it, the plan migrates its one
consumer and deletes it: every info.yml `utilities:` block in `neo_theme` moves into an import
entrypoint, `convertPropertyName()`, `processNestedProperties()`, `normalizeNestedSelector()` and
`formatRule()`'s recursion go, and prepare refuses a camelCase name or an array value with a
message naming the extension, the selector and the key. ADR 0003 records the rule.
**Evidence corrections:** the candidate's premise — that the protection is what is missing — was
right about the gap and wrong about the remedy, because it did not weigh the migration target.
`neo_base/src/css/_utilities.css` is an `import: true` entrypoint already holding **forty-plus
`@utility` blocks with nested `&:hover` written as plain CSS**, next door to the nine utilities
saying the same thing in YAML; the info.yml route was the minority spelling, not the only one.
Three further facts settled the plan: outside `neo_theme`, across every `neo:` block on all nine
sites, there are **zero** camelCase keys and **zero** nested selectors, so the consumer surface is
one package; `neo_build` and `neo_theme` have no dependency between them, so a new `neo_build`
beside an old `neo_base` is installable today and fails silently, which is why the refusal is fatal
and a Composer conflict backs it; and `.gitignore:140` excludes `/docs`, so the docblock and README
— not an ADR — are the record that travels. The seven-site figure the candidate inherited is nine.
Also verified in the container: the `'@apply …': {}` form the README and skill both document emits
an at-rule followed by an empty block, and is refused by the same rule that refuses nesting.

### `getTailwindInfo()` still offers a `base` key that is now silently dropped

**Strength:** Moderate
**Where:** `src/NeoExtension.php:213-221` (defaults and docblock), consumed by
`src/Preparer.php:227-232`.
**Friction:** Removing `addTailwindBase()` closed the subscriber route, but the *info.yml* route
is still advertised and now fails silently. `getTailwindInfo()` keeps `'base' => []` among its
defaults and its docblock still promises "*base: Base styles to include*", while the preparer
dispatches by method name:

```php
foreach ($extension->getTailwindInfo() as $key => $data) {
  $method = 'addTailwind' . ucfirst($key);
  if (method_exists($collection, $method)) {
    $collection->$method($data);
  }
}
```

With `addTailwindBase()` gone, `method_exists()` is FALSE and a `neo: base:` block in any
extension's info file is discarded with no notice, no warning and no failure — prepare reports
success. No info.yml on this site uses it; the module ships to roughly thirty. `method_exists()`
dispatch means every future collection method removal has the same shape.
**Change:** Drop `base` from the defaults and the docblock; and make the loop's `else` a prepare
warning naming the unhandled key, so the next removal is loud instead of quiet. The prepare result
already carries notices and warnings.
**Blast radius:** a documented info.yml key leaves — but it reaches nothing today, so removing it
changes no output. The warning is new prepare output.
**Verified by:** unit.
**Status:** open

### A `--` key in component data fatals the build instead of being refused

**Strength:** Moderate
**Where:** `src/Generator/TailwindCssGenerator.php:61-67`; `TailwindStylesheet::addRule()` (363).
**Friction:** The plan removed the CSS generator's component-variable branch on the reasoning that
a custom property in component data is a caller error rather than something to emit as a bare
declaration inside `@layer components`. Refusing it is right; the refusal is a `TypeError`:

```php
// Component data is rules only. A `--` key here would have to be emitted
// as a bare declaration inside `@layer components`, which is not valid
// CSS; custom properties belong in the theme, which the loop above routes
// to the stylesheet's `@theme` block.
foreach ($collection->getTailwindComponents() as $key => $value) {
  $css->addRule($key, $value, 'components');
}
```

`addRule(string $selector, array $properties, ?string $layer = NULL)` takes an array, and a
variable's value is a string. Reproduced in the container: `addRule('--card-pad', '2rem',
'components')` throws `TypeError: Argument #2 ($properties) must be of type array, string given`
— uncaught, inside `drush neo:build`. The old branch routed exactly that to `addCssVariable()`,
and the deleted `TailwindCssGeneratorTest` case exercised `'--card-pad' => '2rem'` specifically.
The comment is also inaccurate: the theme loop above reads `getTailwindTheme()` only, so a `--`
key arriving in *component* data is not "routed by the loop above" — it is routed nowhere.
**Change:** Guard the loop — skip a `--` key with a prepare warning naming the extension, or throw
an `\InvalidArgumentException` that says what is wrong. Either way a subscriber gets a message
rather than a stack trace. Fix the comment's second sentence while there.
**Blast radius:** turns an uncaught fatal into a named failure or a warning; only reachable by a
subscriber passing a custom property in components, which none does today.
**Verified by:** unit.
**Status:** open
