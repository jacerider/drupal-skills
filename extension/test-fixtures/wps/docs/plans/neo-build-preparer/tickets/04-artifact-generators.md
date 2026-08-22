# 04 — Artifact generators for `neo.json`, `neo.tsconfig.json` and `tailwind.neo.css`

**Blocked by:** 01 (PHPStan artifact: corrected rules and its generator; the site gate comes alive)
**Target:** neo_build
**Tier:** unit
**Status:** complete

## What to build

**Context.** Today the command builds the Tailwind CSS by *draining* the collection — clearing
imports, sources, `--` theme variables, base, components, utilities and variants as it goes —
and only then serialises what is left to `neo.json`. The Node-side Tailwind plugin reads
`neo.json`'s `tailwind.base/components/utilities/variants/theme`, which are empty (and `--`-free)
precisely because of that drain. The spec turns the ordering accident into the **partition rule**
(see `CONTEXT.md`) and makes every generator read-only.

**Three generators** behind the interface ticket 01 established, each read-only over the
collection:

- **`neo.json`** — applies the partition rule: the CSS-owned Tailwind keys (base, components,
  utilities, variants, source, import) are emitted empty; the theme is emitted without its `--`
  keys; list-valued keys are re-indexed as today; host, port, https, dev, root, docRoot,
  neoRoot, primaryRoot, primaryFile, scope, ignored, the Vite entrypoints, stylelint globs and
  icon data are carried as given; pretty-printed exactly as today.
- **`neo.tsconfig.json`** — the include list: the module's own typings first, then the TS
  entrypoints and their typings in collection order; pretty-printed as today.
- **`tailwind.neo.css`** — the header comment and the `@plugin` line pointing at the module's
  Tailwind plugin, then the `NeoCss` body fed the imports, sources, `--` theme variables, base,
  components, utilities and variants **without emptying the collection**; destination beside the
  primary file. **No primary file → no artifact**, and a reason the caller can print — never a
  file at the docroot root (today `dirname('')` lands it at `web/./tailwind.neo.css`).

**Wiring.** The command writes these three through the generators (order no longer matters);
the collection loses its two JSON serialisers and the drain-based CSS build; its `clear*` methods
may stay. The command prints a `⚠ [neo]` warning when the CSS generator reports no primary
file. Delete `NeoCss::convertProperties()` — unused — and change nothing else in `NeoCss`
(backlog #3 owns the rest).

**Byte-identity.** Before changing anything, capture all four artifacts from a `front` then
`back` prepare to a temporary location outside both repositories; after the change the same
sequence reproduces them byte-for-byte and the site repo shows no diff.

## Acceptance criteria

- [x] it leaves the CSS-owned Tailwind keys empty in neo.json and omits the `--` theme keys
- [x] it re-indexes the list-valued neo.json keys and carries flags, roots and scope as given
- [x] it writes neo.tsconfig.json with the module typings first and the TS entrypoints in collection order
- [x] it renders the CSS artifact with the header and the plugin line ahead of the NeoCss body
- [x] it routes variables, base, components, utilities and variants into NeoCss without emptying the collection
- [x] it produces no CSS artifact and reports the missing primary file for a scope without one

## Red evidence

Observed with `ddev phpunit web/modules/contrib/neo_build/tests/src/Unit` on 2026-08-22, before any
of this ticket's implementation existed (`Tests: 9, Assertions: 13, Errors: 5, Failures: 1.`):

- Criteria 1 — `NeoJsonGeneratorTest::testLeavesCssOwnedKeysEmptyAndOmitsVariableThemeKeys`:
  `Error: Class "Drupal\neo_build\Generator\NeoJsonGenerator" not found`
- Criterion 2 — `NeoJsonGeneratorTest::testReindexesListValuedKeysAndCarriesFlagsRootsAndScopeAsGiven`:
  `Error: Call to private method Drupal\neo_build\NeoBuildCollection::setPrimaryRoot() from scope …`
- Criterion 3 — `TsConfigGeneratorTest::testWritesModuleTypingsFirstThenEntrypointsInCollectionOrder`:
  `Error: Class "Drupal\neo_build\Generator\TsConfigGenerator" not found`
- Criterion 4 — `TailwindCssGeneratorTest::testRendersHeaderAndPluginLineAheadOfTheNeoCssBody`:
  `Error: Class "Drupal\neo_build\Generator\TailwindCssGenerator" not found`
- Criterion 5 — `TailwindCssGeneratorTest::testRoutesVariablesBaseComponentsUtilitiesAndVariantsWithoutEmptyingTheCollection`:
  `Error: Call to private method Drupal\neo_build\NeoBuildCollection::setPrimaryRoot() from scope …`
- Criterion 6 — `TailwindCssGeneratorTest::testProducesNoArtifactAndReportsTheMissingPrimaryFile`:
  failed — `getPrimaryFile()` returned `''` where NULL was asserted (today's getter hides "unset").

## Run notes (2026-08-22)

- **Green:** `ddev phpunit --testsuite neo_build` → OK (21 tests, 105 assertions). Unit gate
  mechanical check: the six implementation files stashed (tests kept) → 5 errors, 1 failure;
  restored → OK.
- **Byte-identity:** front-then-back prepare (with `ddev mutagen sync` after each) reproduced
  `neo.json`, `neo.tsconfig.json` and both `tailwind.neo.css` files byte-for-byte against the
  pre-01 baseline; `phpstan.neon` is identical to 02's output; the site repo shows no diff.
- **Partition rule as implemented:** a theme key beginning `--` whose value is a *string* is a CSS
  variable and goes to the stylesheet; a `--` key with a non-string value stays in `neo.json`'s
  theme — exactly what the old drain did (`is_string` guarded it), kept so byte-identity holds on
  every site, not only this one. Base and components route the same way.
- **Collection:** `toNeoJson()`/`toTsJson()` and the drain-based CSS build are gone; getters were
  added for host, port, https, ignored, TS includes, icon libraries, icons, Vite libs and
  stylelint; `setPrimaryRoot()`/`setPrimaryFile()` are public (06's preparer sets them) and
  `getPrimaryRoot()`/`getPrimaryFile()` return NULL while unset, which is what `neo.json` emits.
  The `clear*` methods stay.
- **Missing primary file:** `TailwindCssGenerator::generate()` returns NULL and `neo:build` prints
  `⚠ [neo] No primary CSS file in this scope (one that imports "tailwindcss"): tailwind.neo.css
  was not written.` Nothing is written at the docroot root.
- **NeoCss:** `convertProperties()` deleted (it was called only by itself); nothing else changed.
- **phpcs:** the 4 pre-existing `\Drupal calls` warnings in `DrushCommands.php` remain (ticket
  07); the new files are clean after three cosmetic fixes in `NeoJsonGeneratorTest`.
