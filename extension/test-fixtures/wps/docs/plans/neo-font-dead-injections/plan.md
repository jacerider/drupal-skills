# Plan: neo-font-dead-injections

**Status:** in_progress
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Delete what the **font plugin manager** does not read: the injected file system and file URL
generator, the `public://neo-fonts` directory property, and the commented-out block that is the last
trace of the local-font-copying step all three survived. Close the three findings sitting in the
lines that opens — the orphaned `@var` docblock, the discovery annotation that disagrees with the
`isset()` beside it, and the module's single phpcs warning. Nothing observable changes; the one
failure this can produce, the class and its service definition drifting apart, is what the test
pins. The module's skill file stops documenting a property the module no longer has.

## Run record

- **Snapshot:** neo-font-dead-injections-20260823-2249
- **Branches:** feature/neo-font-dead-injections in: `.` (was master@c794a6c7), `web/modules/contrib/neo_font` (was develop@17474ec)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-dead-injections-20260823-2249
  git -C /Users/jacerider/Sites/augustAsh/wps checkout master && \
    git -C /Users/jacerider/Sites/augustAsh/wps branch -D feature/neo-font-dead-injections
  git -C /Users/jacerider/Sites/augustAsh/wps/web/modules/contrib/neo_font checkout develop && \
    git -C /Users/jacerider/Sites/augustAsh/wps/web/modules/contrib/neo_font branch -D feature/neo-font-dead-injections
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  - `neo_font` `c0e86ef` — ♻️ refactor(font): stop injecting what the font manager never reads (ticket 01)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | The manager declares only what it uses | — | neo_font | unit | — | complete |
| 02 | The skill stops documenting a property that is gone | 01 | neo_font, wps | lint | — | pending |

## Dependency graph

```
01 ─► 02
Frontier at start: 01
```

## Notes

Neither ticket writes config, so neither carries an expected-config-objects list, and neither is
tagged isolated — 02 blocks on 01, so there is nothing to run in parallel with.

**Ticket 01 is one ticket on purpose.** Removing a positional argument from the service definition
without removing the parameter — or the reverse — shifts the remaining arguments along the parameter
list and the container raises a type error on every request. The class edit and the service-file edit
are one change and are never split.

**Run this plan first of the five `neo_font` plans.** The module has no tests today, so a deletion
landing first is a deletion no test has to be rewritten around; landing it after
`neo-font-selector-collision` means editing every manager-constructing test in three sibling plans.
The manager's agreed final constructor is app root, module handler, theme handler and cache
backend, with that plan's `neo_font` logger channel appended fifth. The sibling tickets that call
the logger a *seventh* argument, and list a file system and a file URL generator among their mocks,
are stale prose once this lands — no criterion of theirs counts arguments, so their files are left
as written.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.
