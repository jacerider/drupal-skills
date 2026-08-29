# 04 — /drupal-spec

**Blocked by:** 01 (site contract format)
**Target:** aro (this repo)
**Verification:** Run on a real feature request against a live site; the resulting spec is complete enough that ticket-writing needs no further questions.
**Prior art:** Four sources, and this ticket is mostly assembly.
- `reference/mattpocock-skills/skills/engineering/to-spec/SKILL.md` — the spec template. Take it nearly as-is.
- `reference/mattpocock-skills/skills/productivity/grilling/SKILL.md` — round-based frontier interviewing, with recommendations attached to every question.
- `reference/mattpocock-skills/skills/engineering/domain-modeling/` — glossary and ADR discipline, including `CONTEXT-FORMAT.md` and `ADR-FORMAT.md`. The three-part ADR test comes from here.
- `reference/hcf/skills/plan-create/SKILL.md` Phases 1–2 — codebase discovery, the permutation and hidden-axis brainstorm, and the must-answer vs. will-default question format. **mattpocock has no equivalent and it is the better front-end**; this is where the two genuinely combine.

## What to build

The interview that produces a spec. It discovers the codebase first — existing entity types,
bundles, fields, views, and the patterns the feature must conform to — then asks grounded
questions in rounds, working the frontier: every question whose prerequisites are already
settled, asked together, each with a recommended answer.

Questions stay on scope, data model, integration, and architecture. Not field naming, not UI
minutiae. A "must answer" is a decision that would force a rewrite if assumed wrong; anything
safe to assume is stated as a default the user can override.

As terms resolve it maintains the owning repository's `CONTEXT.md` glossary inline — never
batched to the end. It offers an ADR only when a decision is hard to reverse, surprising without context,
and the result of a genuine trade-off. All three, or no ADR.

Output is `docs/plans/<plan>/spec.md` in the format this plan's own spec demonstrates.

## Acceptance criteria

- [x] Explores the codebase before asking anything.
- [x] Asks in rounds, each question numbered and carrying a recommendation.
- [x] Separates must-answer questions from stated defaults.
- [x] Updates `CONTEXT.md` at the moment a term resolves, not at the end.
- [x] Challenges a term that conflicts with the existing glossary rather than accepting it.
- [x] Offers an ADR only when all three criteria hold, and says which one fails when it declines.
- [x] Writes a spec matching the established format, including Out of Scope.
- [x] Handles a fully-specified request by skipping the interview instead of asking anyway.

## Implementation notes

- The live-feature interview run is deferred to ticket 10's trial, per this plan's testing
  decisions; authoring criteria are checked here.
- Trial addition: Step 0b, the improvement-candidate entry mode —
  `/drupal-spec {module} {n}` reads a `/drupal-improve` backlog entry as a partially
  specified request, interviews over the refactor design tree, writes the spec, and
  maintains the backlog status. Killing a candidate honestly is a valid outcome.
- Trial finding (wps, 2026-08-23): after eleven plans the site `CONTEXT.md` was 389 lines,
  ~95 % `neo_build`/`neo_font` internals, sectioned per spec ("settled by the X spec" ×9),
  its entries carrying history and rationale; all three site ADRs were `neo_build`
  decisions. Resolved: contexts follow repositories — a package's `CONTEXT.md` and
  `docs/adr/` live at the package root and travel with it, the site file keeps the site's
  domain, entries cluster by concept at definition grain, and the skill offers once to move
  misplaced sections. Format and placement are vendored in `CONTEXT-FORMAT.md`.
- Trial finding (wps/coss, 2026-08-28): ADRs do travel — `neo_alchemist`'s 0002, committed
  in the package and released in 1.1.4, is byte-identical on coss — and they earn their
  place (`neo_image` 0011 is what stops every future scan re-proposing a collapse that is
  wrong for `private://`). But "a paragraph is enough" produced eighteen ADRs of 46–125
  lines in two days, five sections each, every one linking a `docs/plans/` path that exists
  on one site only. `CONTEXT-FORMAT.md` now gives the shape: forty lines at most, the
  decision as the title, `Issue:` as the cross-site reference, `Plan:` naming the site. The
  eighteen are left as committed history.
