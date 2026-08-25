# Plan: neo-font-selector-collision

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Make `neo_font` say something when a font definition's selector claims a font role's name. Today
only a colliding *id* is refused, while a colliding *selector* — the half that reaches CSS — is
accepted and one of the two entries silently destroys the other. Discovery learns to report the
collision, naming the font, the selector and the role; nothing the build emits changes. The shipped
example and the README stop teaching the shape that causes it, and say that a collision will be
refused in a future release.

## Run record

- **Snapshot:** neo-font-selector-collision-20260823-1630
- **Branches:** feature/neo-font-selector-collision in: `.` (was master@71c7f2f3),
  `web/modules/contrib/neo_font` (was develop@2e02579)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-selector-collision-20260823-1630
  git -C . checkout master && git -C . branch -D feature/neo-font-selector-collision
  git -C web/modules/contrib/neo_font checkout develop && \
    git -C web/modules/contrib/neo_font branch -D feature/neo-font-selector-collision
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  - `neo_font` `b9e0e0e` — ✨ feat(font): report a font selector that claims a font role's name (ticket 01)
  - `neo_font` `720c34c` — 📝 docs(font): stop shipping a selector that claims a font role's name (ticket 02)
  - `wps` (site) `924ea8b1` — 📝 docs(skills): regenerate the neo-font-dev skill copy from the module source (ticket 02)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | Discovery reports a selector that claims a role name | — | neo_font | unit | — | complete |
| 02 | The example and README stop teaching the unsafe shape | 01 | neo_font, wps | lint | — | complete |

## Dependency graph

```
01 ─► 02
Frontier at start: 01
```

## Notes

Neither ticket writes config, so neither carries an expected-config-objects list, and neither is
tagged isolated — 02 blocks on 01, so there is nothing to run in parallel with.

**This plan lands the reporting half only.** Promoting the report to a refusal is deliberately not a
ticket here: the two halves have to reach sites in different *releases*, and a run produces one
working tree, so a plan carrying both would never yield a released version that only reported. The
promotion gets its own plan once this one has shipped. The backlog entry records that.

**Run `neo-font-role-resolver` first if both are queued.** Not a hard dependency — this plan touches
no subscriber and changes no emission — but that plan decides *what happens* in a collision, and it
is worth having decided before the documentation here describes one. Both plans also add to the
module's service file and its unit test directory. The warning message deliberately says nothing
about which entry wins, so either order is correct.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.
