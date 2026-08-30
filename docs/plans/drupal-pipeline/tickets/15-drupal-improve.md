# 15 — /drupal-improve

**Blocked by:** 01 (site contract format), 04 (/drupal-spec)
**Target:** aro (this repo)
**Verification:** Run against one real `jacerider/*` package from within a site; the candidates carry real evidence and the chosen one starts `/drupal-spec` without further questions.
**Prior art:** `reference/mattpocock-skills/skills/engineering/improve-codebase-architecture/SKILL.md` — the scan-then-pick loop, the strength grades, and the record-rejections discipline. Not taken: the CDN HTML report, and its calls into `codebase-design`/`grilling`/`domain-modeling` — everything is vendored.

## What to build

The one skill that generates intake instead of carrying it. From within a site, scan a
module — typically a `jacerider/*` package checkout — for improvement candidates, grade them,
keep a per-module backlog, and hand the chosen candidate to `/drupal-spec` with the scan's
evidence as its discovery.

The gates deliberately scope to changed files; this scan is the one place full-module sweeps
belong — phpcs across the whole module, phpstan above the gate's level, deprecation checks
where the site offers them, plus git-history hot spots and test-coverage gaps at real seams.

A shared package runs on every site that installs it, so every candidate weighs blast radius: internals versus
public API, and expand–contract for anything sites depend on.

## Acceptance criteria

- [x] Scans a named module, or finds hot spots from the package's git history when none is named.
- [x] Runs the full-module sweeps the gates don't: phpcs whole-module, phpstan at a raised level, deprecations when available — findings graded as candidates, never as gate failures.
- [x] Every candidate carries evidence, blast radius, the tier its tickets would verify at, and a strength grade.
- [x] Uses `CONTEXT.md` vocabulary and does not re-litigate ADRs.
- [x] Maintains `docs/improvements/<module>.md` as a backlog — open, planned (with plan link), rejected (with reason) — and re-scans never re-propose rejected candidates.
- [x] Renders a self-contained HTML report (inline CSS, no CDN) to the temp directory and opens it; the committed backlog stays the durable record.
- [x] A pick ends with the exact `/drupal-spec {module} {n}` command; the grilling itself lives in `/drupal-spec`'s candidate entry mode, so the frontier mechanic has one home.
- [x] Fully standalone: no reference to any installed plugin.

## Implementation notes

- The live scan of one real package is the ticket's verification and runs from a site;
  authoring criteria checked here, matching how tickets 03–09 recorded the same split.
- **Trial findings (wps, neo_build):** the first live scan wrote the backlog but never
  grilled — the handoff to `/drupal-spec` was a dead end, since a user-invoked skill cannot
  be launched by the model — and the dropped HTML report was missed in practice. Both
  folded back: the report returned as Step 3b, self-contained rather than CDN-built,
  presentation-only beside the committed backlog; the grilling first landed here, then
  moved to `/drupal-spec {module} {n}` (its Step 0b) on a second finding — vendoring the
  frontier mechanic twice would drift, and a backlog candidate is exactly the partially
  specified request that skill exists to close. The intermediate "brief" is gone: the
  grilling's output is the spec itself.
- **Trial finding (wps + coss, 2026-08-28):** six site-local backlogs on wps and one on
  coss, none visible from any other site, and 46 plans with no cross-site record. Resolved
  with `issues.sh`: one GitHub issue per unit of work on the package repository, rendered
  from the local files, closed when git proves adoption; a one-time `backfill` for the two
  existing sites. Backlogs in the package tree were rejected — one site's work state would
  ship to every consumer — and issues as the ledger were rejected (the site repos are not
  on GitHub; the ledger is machine-written and re-read every loop).
