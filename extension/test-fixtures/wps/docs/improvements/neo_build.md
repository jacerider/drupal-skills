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
**Not** absorbed: the DDEV env var (#8) and the scope plugin type (#7), both left untouched.)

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
**Status:** open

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
**Status:** open
