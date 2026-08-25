# Plan: neo-font-declaration-refusal

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Stop a bad font declaration from taking a site down. Today every way a `*.neo.font.yml` entry can be
wrong is a plugin exception thrown out of discovery, and `neo_font` runs discovery on **every page
render** — so one wrong font path returns a stack trace for every request, anonymous ones included,
and takes every other extension's fonts with it. Move the consequence to where the author is
standing: discovery logs the problem and **drops** that one font, and **prepare** refuses the build,
naming the extension, the font and the reason for every problem it found. All eight of the module's
checks become **font declaration refusals**; the **selector–role collision** stays the only **font
declaration report**. On a site whose declarations are sound, nothing emitted changes.

## Run record

- **Snapshot:** neo-font-declaration-refusal-20260823-2058
- **Branches:** feature/neo-font-declaration-refusal in: web/modules/contrib/neo_font (was develop@dc84528), . (site, was master@924ea8b1)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-declaration-refusal-20260823-2058
  git -C web/modules/contrib/neo_font checkout develop && git -C web/modules/contrib/neo_font branch -D feature/neo-font-declaration-refusal
  git -C . checkout master && git -C . branch -D feature/neo-font-declaration-refusal
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  - neo_font `8927fa0` — 🐛 fix(font): drop a refused font declaration instead of throwing (ticket 01)
  - neo_font `841768e` — 🐛 fix(font): drop a broken local font declaration instead of throwing (ticket 02)
  - neo_font `0974600` — ✨ feat(font): refuse at prepare a declaration that cannot build a font (ticket 03)
  - neo_font `25d1a88` — 📝 docs(font): record what a bad declaration now costs at each stage (ticket 04)
  - wps (site) `c794a6c7` — 📝 docs(skills): regenerate the neo-font-dev skill copy (ticket 04)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | A refused declaration drops the font, not the page | — | neo_font | unit | — | complete |
| 02 | A local font's problems drop it too | 01 | neo_font | unit | — | complete |
| 03 | Prepare refuses a declaration it cannot build | 01, 02 | neo_font | unit | — | complete |
| 04 | The documentation and the release note | 03 | neo_font, wps | lint | — | complete |

## Dependency graph

```
01 ─► 02 ─► 03 ─► 04
Frontier at start: 01
```

## Notes

No ticket writes config, so none carries an expected-config-objects list. The chain is linear and
nothing is tagged isolated — there is nothing to run beside anything else.

**Run this plan last of the four `neo_font` plans**: `neo-font-role-resolver`, then
`neo-font-selector-collision`, then `neo-font-test-suite`, then this. Two reasons, one firm and one
a judgement call. The firm one: `neo-font-selector-collision` adds the plugin manager's `neo_font`
logger channel as a seventh constructor argument, and this plan's logging needs exactly that channel
— if that plan has landed, reuse it and inject nothing new; if it has not, add it in the same shape.
The judgement call: this plan restructures **definition processing**, and `neo-font-test-suite`'s
characterisation tests over the derivations, the source rewrite and **generic resolution** are the
net that restructuring wants — all of which survive this change untouched. The price is seven
criteria of that plan to re-word, enumerated in the spec's Further Notes.

**Nothing here changes what a healthy site emits.** Every declaration on this site is sound, so the
generated stylesheet, the inline CSS and the **Google font link** are byte-identical afterwards. No
ticket needs a production asset build and none is visual; the only observable change needs a broken
declaration, which is what ticket 03's fixture is for.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.
