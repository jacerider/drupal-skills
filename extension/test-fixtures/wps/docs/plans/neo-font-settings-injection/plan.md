# Plan: neo-font-settings-injection

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Make the **font settings plugin** take the **font plugin manager** the way core supports. Today it
overrides the base settings plugin's constructor with a sixth required argument and stores the
manager in a private property — a property the serialization trait every settings plugin carries
cannot see and therefore cannot restore, and an argument the base class's own `create()` never
passes. Both are PHPStan level-6 findings on the same constructor, and both stop being possible once
the constructor override is deleted and `create()` assigns the manager onto a protected property
instead. The class gets shorter; the admin form is untouched.

## Run record

- **Snapshot:** neo-font-settings-injection-20260823-2110
- **Branches:** feature/neo-font-settings-injection in: web/modules/contrib/neo_font (was develop@25d1a88)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-settings-injection-20260823-2110
  git -C web/modules/contrib/neo_font checkout develop && \
    git -C web/modules/contrib/neo_font branch -D feature/neo-font-settings-injection
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  - `neo_font` `17474ec` — 🐛 fix(settings): inject the font plugin manager through create() (ticket 01)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | The font settings plugin takes its manager the way core supports | — | neo_font | unit | — | complete |

## Dependency graph

```
01
Frontier at start: 01
```

## Notes

One ticket, because this is one atomic thing: the two findings are two halves of the same
constructor, and a change that repairs one without the other leaves the class in a shape neither the
old nor the new pattern describes. There is no expand–contract sequence — the change *adds* support
for the base five-argument signature and removes a six-argument form that only the plugin's own
`create()` ever used, and no reference to the class exists anywhere outside its own file.

The ticket writes no config, so it carries no expected-config-objects list. It is not tagged
isolated: it is the only ticket in the plan, so there is nothing to run beside it, and the tag's cost
when wrong is a corrupted run.

**No `neo_settings` change, and no ordering against the other `neo_font` plans.** The base settings
plugin is read and not edited — its `@phpstan-consistent-constructor` annotation documents a real
constraint and its `create()` already supports the fix. `neo-font-role-resolver`,
`neo-font-selector-collision` and `neo-font-test-suite` touch no file this plan touches, and this
plan consumes nothing any of them adds; run it in any position. If one of them has already created
the module's unit test directory, this ticket's test joins it rather than starting a second layout.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.
