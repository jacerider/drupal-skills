# Plan: neo-font-test-suite

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Give `neo_font` the test suite it has never had, and the harness that suite needs. A **font fixture
module** and test theme declare a controlled set of font definitions; on top of them, coverage of
the eight behaviour-bearing units the two sibling `neo_font` plans do not reach — **definition
processing**'s remaining refusals and its three derivations, local-font processing, **generic
resolution** and the label sort, the **font stack**, **font face** merging, the admin preview, and
the **Google font link**. The plan changes no production code: a behaviour a test finds wrong is
characterised and written up as a backlog candidate, so the net can land beside any other plan
without a release note.

## Run record

- **Snapshot:** neo-font-test-suite-20260823-1730
- **Branches:** feature/neo-font-test-suite in: web/modules/contrib/neo_font (was develop@720c34c)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-test-suite-20260823-1730
  git -C web/modules/contrib/neo_font checkout develop && \
    git -C web/modules/contrib/neo_font branch -D feature/neo-font-test-suite
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:**
  - neo_font `9c91670` — ✅ test(font): add font fixture extensions and cover discovery over them (01)
  - neo_font `7545b3a` — ✅ test(font): cover local font provider resolution, refusals and source rewrite (02)
  - neo_font `1d21675` — ✅ test(font): cover definition processing refusals and derivations (03)
  - neo_font `46003f5` — ✅ test(font): cover the font stack, face merging and the admin preview (04)
  - neo_font `ef8066f` — ✅ test(font): cover the Google font URL and its three head links (05)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | Font fixtures, and discovery over them | — | neo_font | unit | — | complete |
| 02 | Local font processing resolves a provider and refuses a bad face | 01 | neo_font | unit | — | complete |
| 03 | Definition processing refuses and derives | — | neo_font | unit | — | complete |
| 04 | The font plugin's stack, faces and preview | — | neo_font | unit | — | complete |
| 05 | The Google font link | 01 | neo_font | unit | — | complete |

## Dependency graph

```
01 ─┬─► 02
    └─► 05
03
04
Frontier at start: 01, 03, 04
```

## Notes

No ticket writes config, so none carries an expected-config-objects list. Every ticket is the
contract's `unit` tier: 01, 02 and 05 include kernel tests, 03 and 04 are unit tests only, and the
site's gate is `ddev phpunit` for both. The suite runs by path —
`ddev phpunit web/modules/contrib/neo_font/tests/src` — and no ticket edits the site's PHPUnit
configuration, so the site repo is never a target.

**Nothing is tagged isolated.** 03 and 04 would each qualify on the three tests taken literally —
no config, no drush, no shared file — but all five tickets land in one package checkout that the
run commits to per ticket, so running any two in parallel races on the same git repository. The
cost of the omission is a slower run; the cost of the tag would be a corrupted one.

**Run this plan after both sibling `neo_font` plans.** Not a hard dependency — no ticket here blocks
on a ticket there — but `neo-font-selector-collision` adds a seventh constructor argument to the
font plugin manager, and every manager test in tickets 03 and 05 constructs it. Landing this plan
first means editing those tests when that plan arrives. The recommended order is
`neo-font-role-resolver`, then `neo-font-selector-collision`, then this.

**Where 03 may find a class already there.** `neo-font-selector-collision` ticket 01 adds unit
coverage of the same method. If it has landed, 03's criteria join the test class it created rather
than opening a second one over the same seam.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.

- **Adopted:** 2026-08-23 — `feature/neo-font-test-suite` fast-forwarded onto `develop` in
  `web/modules/contrib/neo_font` and the feature branch deleted. `develop` is now
  `ef8066f`, 5 commits ahead of `origin/develop`. **Not pushed.**
