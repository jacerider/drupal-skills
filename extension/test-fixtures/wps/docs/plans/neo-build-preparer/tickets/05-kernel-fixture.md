# 05 — `neo_build_test` becomes the kernel fixture

**Blocked by:** 01 (PHPStan artifact: corrected rules and its generator; the site gate comes alive)
**Target:** neo_build
**Tier:** lint
**Status:** complete

## What to build

**Context.** The module ships a test module, but it is stale: its libraries reference `.css`
entrypoints that exist on disk as `.scss`, it documents the retired *groups* concept, it carries
a `dist/` and a 6.8k-line vendored CDN bundle that only that `dist/` references, and nothing
tests with it. Ticket 06's kernel test prepares a scope against this fixture, so it must be
repaired first. It lives under the module's own directory and is therefore analysed by PHPStan
on every site: what remains must be clean.

**Make it a fixture.**

- A front-scoped Neo library and a back-scoped one, each with one CSS and one TS entrypoint
  that exist on disk; and one library whose CSS entrypoint is deliberately missing, to provoke
  the "missing entrypoint skipped" notice.
- A small test theme shipped with the fixture, declaring both scopes, whose CSS entrypoint is
  a *primary file* (it carries `@import "tailwindcss"`), so prepare has somewhere to put the
  CSS artifact and something to detect as primary.
- The module's package label stays `Neo Test` (not `Neo`), so it never joins the analysed set
  on a real site through the `package: Neo` rule.
- Drop the stale `dist/`, the vendored CDN bundle and the groups-era commentary. Keep the
  manual-browser route and controller only if they still work against the repaired libraries.
- Whatever PHP remains passes phpcs (Drupal, DrupalPractice) and phpstan level 1.

Confirm by hand in a kernel boot — not a committed test; 06 writes those — that enabling the
fixture module and installing its theme yields Neo extensions for both scopes with the expected
primary file.

## Acceptance criteria

- [x] the fixture declares a front-scoped and a back-scoped Neo library, each with one existing CSS and one existing TS entrypoint
- [x] one fixture library points at a CSS entrypoint that does not exist, to provoke the missing-entrypoint notice
- [x] a test theme ships with the fixture, declares both scopes, and its CSS entrypoint is a primary file
- [x] the stale dist/, the vendored CDN bundle and the groups-era commentary are gone, and the remaining PHP passes phpcs and phpstan level 1
- [x] the fixture's package label keeps it out of the analysed set on real sites

## Run notes (2026-08-22)

- **Fixture shape:** `neo_build_test.libraries.yml` now declares `front` (scope front; CSS + TS on
  disk), `back` (scope back; CSS + TS on disk) and `missing` (both scopes; CSS entrypoint absent on
  purpose). `themes/neo_build_test_theme` declares `neo: { scope: [front, back] }` and its one Neo
  library's CSS entrypoint imports `tailwindcss` — the primary file. Both keep `package: Neo Test`.
- **Dropped:** `dist/`, `lib/cdn.min.js` (+ `.d.ts`), the SCSS-era sources (`require/`, `include/`,
  `import/`, the `*Scss.scss` files), the `jitBrowserTailwind`/`require`/`include`/`contribScss`/
  `customCss`/`scope*Scss` libraries and the groups commentary. The route, controller and template
  at `/neo/test/vite` stay, attached to the repaired `front` library.
- **Hand confirmation (throwaway kernel test, run then deleted, not committed):** enabling
  `neo_build_test` and installing `neo_build_test_theme` → `extension.list.neo` lists both for
  `front` and for `back`; the module's `front`/`back` libraries are scope-exclusive; `front`/`back`
  CSS and TS exist on disk, `missing`'s CSS does not; the theme's CSS entrypoint exists at
  `modules/contrib/neo_build/modules/neo_build_test/themes/neo_build_test_theme/src/css/neoBuildTestTheme.css`
  and matches `/^@import\s+["']tailwindcss["']/m`. OK (1 test, 19 assertions).
- **Lint:** phpcs and phpstan clean on `TestController.php` and `neo_build_test.module`; whole-tree
  phpstan over neo_build has no findings. Existing suite still OK (21 tests, 105 assertions).
- **Note for 06:** the existence checks today are CWD-relative (`file_exists($path)`), which works
  under drush (CWD = docroot) but not under PHPUnit (CWD = site root); the preparer must check
  against the app root.
