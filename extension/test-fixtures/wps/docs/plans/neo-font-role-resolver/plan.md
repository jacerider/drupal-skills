# Plan: neo-font-role-resolver

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-23

## Objective

Give `neo_font`'s role map a single owner. A new role resolver service instantiates the declared
fonts and answers which font serves each font role; both build subscribers become consumers that
inject the resolver and nothing else, emitting the same Tailwind theme data and the same inline
CSS as before. The module gains its first unit tests in the process.

## Run record

- **Snapshot:** `neo-font-role-resolver-20260823-1620`
- **Branches:** `feature/neo-font-role-resolver` in: `web/modules/contrib/neo_font`
  (was `develop`@`f40a27a`)
- **Pre-flight resolution:** `neo_font` began on `feature/neo-build-tailwind-stylesheet`, the
  unadopted third leg of the completed `neo-build-tailwind-stylesheet` plan (its other two legs —
  the site repo and `neo_build` — were already merged, and tag `1.1.0` had been cut from that
  feature branch). Adopted on the user's instruction before branching:
  `git checkout develop && git merge --ff-only feature/neo-build-tailwind-stylesheet` (fast-forward
  `e4e5a2f`→`f40a27a`), then `git branch -d`. This run therefore branches from `develop`@`f40a27a`,
  which now equals tag `1.1.0`. Not pushed; `origin/develop` is still one commit behind at
  `6a848f7`.
- **Pre-existing site dirt (untouched by this run):** None — the site repo was clean at
  `master`@`71c7f2f3`. It is **not a target** of this plan, so nothing is committed there. Ticket
  02 runs a production asset build, which is expected to modify site-repo files it owns
  (`config/neo_build.info.yml`, built `dist` assets, possibly `phpstan.neon`); any such change is
  **created by this run and left uncommitted**, and the report says so rather than attributing it
  to the user.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-font-role-resolver-20260823-1620
  git -C web/modules/contrib/neo_font checkout develop && \
    git -C web/modules/contrib/neo_font branch -D feature/neo-font-role-resolver
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
  To also undo the pre-flight adoption above:
  `git -C web/modules/contrib/neo_font reset --hard e4e5a2f` on `develop`.
- **Commits:** (appended as the run makes them)
  | Repository | Commit | Subject | Ticket |
  |---|---|---|---|
  | neo_font | `47f5b8f` | ✨ feat(font): add a role resolver that owns the font role map | 01 |
  | neo_font | `2e02579` | ♻️ refactor(font): make both build subscribers consume the role resolver | 02 |
- **Adopted:** on the user's verdict after the report, `feature/neo-font-role-resolver` was
  fast-forwarded into `develop` (`f40a27a`→`2e02579`) and the feature branch deleted. `neo_font`
  now sits on `develop`, clean, **3 commits ahead of `origin/develop`** — this run's two, plus the
  pre-flight `Version bump: 1.1.0`. Nothing was pushed; `pkg push` remains the user's decision.

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | The role resolver owns the role map | — | neo_font | unit | — | complete |
| 02 | Both build subscribers consume the resolver | 01 | neo_font | unit | — | complete |

## Dependency graph

```
01 ─► 02
Frontier at start: 01
```

## Notes

Both tickets target `neo_font` only; the site repo carries this plan's files and nothing else.
Neither ticket writes config, so neither carries an expected-config-objects list.

Pre-flight, not planning: the `neo_font` checkout sits on `feature/neo-build-tailwind-stylesheet`,
one commit ahead of `develop`, while the site contract lists it as commit-eligible on `develop`.
Resolve that before the run starts.
