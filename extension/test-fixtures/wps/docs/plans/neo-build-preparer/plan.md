# Plan: neo-build-preparer

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-22
**Source:** `docs/improvements/neo_build.md` candidate #1 (absorbing #2 and named items of #5/#6)

## Objective

Prepare — the step that turns the site's Neo extensions into the build's inputs — becomes a
service (`neo_build.preparer`) with a testable prepare result, one read-only generator per
artifact, a pure-data collection, and a thin `neo:build` shell. On the way the generated
`phpstan.neon` is corrected so the site's phpstan gate actually runs and covers `neo_build` and
every `package: Neo` extension; the `entity_print` shim moves into an optional submodule; the
`NeoExtensionList` TypeError and the unused `NeoCss` method are removed. Every artifact prepare
writes on this site is byte-identical before and after, except the intended `phpstan.neon` change.

## Run record

- **Snapshot:** neo-build-preparer-20260822-0152
- **Branches:** feature/neo-build-preparer in: web/modules/contrib/neo_build (was develop@d4513cf), . (site, was master@7b8c6020)
- **Pre-existing site dirt (untouched by this run):** None.
- **Fingerprint:** docs/plans/neo-build-preparer/.phase-fingerprint (captured at pre-flight)
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-build-preparer-20260822-0152
  git -C web/modules/contrib/neo_build checkout develop && git -C web/modules/contrib/neo_build branch -D feature/neo-build-preparer
  git -C . checkout master && git -C . branch -D feature/neo-build-preparer
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:** (appended as the run makes them)
  - neo_build `8a0d132` — ✨ feat(phpstan): generate phpstan.neon through a resolver and a generator — ticket 01
  - wps `6d80c158` — 🔧 chore: regenerate phpstan.neon with the corrected rules; add the neo_build phpunit suite — ticket 01
  - neo_build `55be14c` — ✨ feat(phpstan): add the exclusion rule and the neo_build_entity_print submodule — ticket 02
  - wps `c2267b25` — 🔧 chore: regenerate phpstan.neon with the exclusion rule — ticket 02
  - neo_build `6654dc4` — 🐛 fix(extension-list): return the built list on every un-scoped all() call — ticket 03
  - neo_build `65722c7` — ♻️ refactor(build): render neo.json, neo.tsconfig.json and tailwind.neo.css through generators — ticket 04
  - neo_build `5f2787b` — ✅ test(fixture): make neo_build_test a kernel fixture — ticket 05
  - neo_build `20d2659` — ✨ feat(build): make prepare a service with a testable result; neo:build becomes a shell — ticket 06
  - neo_build `26a3361` — ♻️ refactor(commands): inject the services the remaining Drush commands reached for statically — ticket 07
  - neo_build `77065bd` — 📝 docs(build): document the generated PHPStan configuration and what prepare writes — ticket 08
  - wps `c90acaad` — 📝 docs(skills): regenerate the neo-build skill copy from the module source — ticket 08

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | PHPStan artifact: corrected rules and its generator; the site gate comes alive | — | neo_build, wps | unit | complete |
| 02 | `neo_build_entity_print` submodule and the exclusion rule | 01 | neo_build, wps | unit | complete |
| 03 | `NeoExtensionList::all()` returns the built list | 01 | neo_build | unit | complete |
| 04 | Artifact generators for `neo.json`, `neo.tsconfig.json` and `tailwind.neo.css` | 01 | neo_build | unit | complete |
| 05 | `neo_build_test` becomes the kernel fixture | 01 | neo_build | lint | complete |
| 06 | The preparer and the prepare result; the collection goes pure; `neo:build` becomes a shell | 04, 05 | neo_build | unit | complete |
| 07 | Command class tidy: the other commands take injected services | 06 | neo_build | lint | complete |
| 08 | Docs: README section, module skill doc, regenerated site skill copy | 02, 06 | neo_build, wps | lint | complete |

No ticket is isolated; everything runs serially.

## Dependency graph

```
        ┌─► 02 ──────────────┐
        ├─► 03               │
01 ─────┼─► 04 ──┬─► 06 ──┬─► 07
        │        │        └─► 08
        └─► 05 ──┘
Frontier at start: 01
```

Validated 2026-08-22: acyclic, every blocker exists, frontier non-empty.

## Notes for the run

- **01 is first for a mechanical reason.** The contract's phpstan command aborts on this site
  today (double `extension.neon` include), and the `lint` gate runs that command on every
  ticket's changed files. 01 regenerates the site's `phpstan.neon` with the corrected rules, so
  every later ticket's gate can actually run. Nothing may be reordered ahead of it.
- **Byte-identity is per ticket and self-contained.** 01, 04 and 06 each capture
  `neo.json`, `neo.tsconfig.json` and both `tailwind.neo.css` files — prepare `front` then
  `back`, the order the npm CLI uses — to a temporary location outside both repositories
  *before* changing anything, and reproduce them byte-for-byte after. All four are tracked in
  the site repo, so identity also means no unexpected site-repo diff. `neo.json` is gitignored.
- **Prepare is safe to run inside a ticket** (`ddev drush neo front`, `ddev drush neo back`):
  it writes the four artifacts and a state key, nothing else. **Do not run** `neo-install`
  (rewrites root scaffolding), `neo-dev-enable/disable/cleanup` (writes the compiled-versions
  config, hooks and the lock file) or `npm run deploy` — no ticket needs a Vite build.
- The package's `version:` field is never touched; release tooling owns it.
- A whole-tree phpstan run over `neo_build` is expected red after 01 (the shim, non-ignorable)
  until 02 and 03 land; a whole-tree run also reports ~22 pre-existing findings in the packages
  the new rule admits — recorded in the spec as out of scope.
