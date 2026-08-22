# 01 — Baseline: commit the site's current build outputs

**Blocked by:** None — can start immediately.
**Target:** wps (site)
**Tier:** lint
**Status:** complete

## What to build

**Context.** This site tracks its build outputs. `web/themes/front/dist` and
`web/themes/back/dist` are committed (93 and 98 files), and so are `neo.tsconfig.json`,
`phpstan.neon` and the compiled-versions record `config/neo_build.info.yml`. Every prod build
rewrites some or all of them. The site's last committed build predates the currently installed
package versions — the contract records three lagging entries in the compiled-versions record
(`neo_alchemist` `1.0.131` vs `1.1.0`, `neo_icon` `1.0.89` vs `1.1.0`, `neo_modal` `1.0.80` vs
`1.0.81`) — so the *first* build this plan runs rewrites far more than any ticket's own change.

This ticket absorbs that churn on its own, before any behaviour changes. Two things depend on
it: ticket 02's site commit is then its own asset diff rather than a `feat` subject over an
unrelated rebuild, and ticket 04 can assert "the compiled-versions stamp did not happen" without
having to distinguish it from "the baseline moved".

**What to do.** Nothing is edited. Run the full prod build across every scope on the unmodified
tree, then commit the resulting site-repo diff — build outputs only.

Use the **full** build, never a single-scope one: a single-scope build rewrites
`neo.tsconfig.json` for that scope alone and silently drops the other scope's entries. If a
single-scope build is run for any reason, finish with a full build before committing.

Nothing in `neo_build` changes in this ticket. The pipeline workspace (`docs/`, `CONTEXT.md`,
`.claude/`) is never staged.

## Acceptance criteria

- [x] the full prod build completes across every scope, prints the success line and exits 0 — today's behaviour, unchanged
- [x] the compiled-versions record no longer lags any installed package version
- [x] `neo.tsconfig.json` carries both scopes' entries, not one scope's
- [x] the committed diff is build outputs only, and the site tree is clean outside the pipeline workspace afterwards
