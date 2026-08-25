# 01 — `neo_theme` declares every utility in CSS

**Blocked by:** None — can start immediately.
**Target:** neo_theme, wps (site)
**Tier:** visual
**Status:** complete

## What to build

Every info.yml `utilities:` block in `neo_theme` moves into an import entrypoint, so that after this
ticket none of the three themes declares Tailwind data in an info file at all. This is the migration
the whole plan turns on: it is what makes the refusal in 02 safe to land, and it is the only ticket
whose proof is compiled CSS.

**`neo_base`** — all eighteen utilities move to `neo_base/src/css/_utilities.css`, which already holds
forty-plus `@utility` blocks including nested `&:hover`. Nine of them use camelCase property names or
nested selectors and are the reason this plan exists; the other nine move with them, so the theme has
one home for its utilities rather than two. Write them in the file's existing house style: an
`@utility <name>` block per class with the leading `.` dropped, kebab-case property names, `apply:`
becoming a bare `@apply …;` line, and each nested key becoming a real nested selector.

**`neo_back`** — its two `apply:`-only utilities move to its existing
`neo_back/src/css/_utilities.css`, which today holds only a `@theme` block.

**`neo_front`** — has no import entrypoint of its own, so it gains one: a `global-utilities` library
flagged `neo: { import: true }` pointing at `neo_front/src/css/_utilities.css`, mirroring the library
its two siblings already declare. Its two `apply:`-only utilities move there.

Each theme's `neo:` block keeps its remaining keys — `scope` in all three, and `group` on `neo_base` —
and loses `utilities:` entirely. Nothing else in the info files changes, and nothing in
`neo_front.libraries.yml` changes beyond the added library: its `global` library's malformed
`neo: { scope: { scope: front } }` is noted in the spec as out of scope and stays exactly as it is.

**`.card` is the one semantic change.** `neo_base` and `neo_back` both declare it. Today the
collection's deep merge collapses them into a single `@utility card` carrying `neo_back`'s `apply` in
the back scope. After the move there are two blocks in two imported files, and the generated
stylesheet imports `neo_base`'s before `neo_back`'s, so `neo_back`'s definition is inlined second.
The back scope's `dist/` comparison is what proves that resolves the same way — a card that lost its
border, background or shadow on an admin page is what a wrong answer looks like.

## Acceptance criteria

- [x] `neo_base`'s eighteen utilities are declared in its import entrypoint, in flat CSS, with every
      camelCase name written kebab-case and every nested key written as a real nested selector
- [x] `neo_back`'s two utilities are declared in its existing import entrypoint
- [x] `neo_front` has an import entrypoint and a `global-utilities` library declaring it, mirroring
      the library its two siblings declare
- [x] no `*.info.yml` in `neo_theme` declares `utilities:`, and each `neo:` block keeps its remaining
      keys
- [x] both scopes' compiled `dist/` CSS is byte-identical to what was committed before the move, or
      differs only by rule position on a rule-by-rule review
- [x] forms render unchanged in both scopes: labels, descriptions, backgrounds, borders, and the
      focus, hover and checked states of every control

## Verification notes

Capture both scopes' `dist/` **before** touching anything — the comparison has no baseline
afterwards. The generated `web/themes/{front,back}/src/css/tailwind.neo.css` will differ, and that is
expected rather than a failure: the moved text arrives through the trailing `@import` block instead
of the top-level rules section. Those two files live in the site repository, along with `dist/`, which
is why the site is a target here.

Never finish on a single-scope build: a single-scope build rewrites the tracked `neo.tsconfig.json`
for that scope alone and silently drops the other scope's entries.

The visual pass is the deciding one if `dist/` moved. Anything behind a permission needs
`ddev drush uli` first, per the contract's browser gate.


## Verification record

**Baseline.** A full `ddev npm run deploy` was run *before* any edit and left the site tree
completely clean, so the committed `dist/` was proven equal to what current source builds — HEAD
itself is the baseline, and every post-change byte is attributable to this ticket alone.

**`dist/` review — passes on a rule-by-rule review, not byte-identical.** Six files changed. The
review was mechanical, not visual-only:

- **7 rules reordered, zero effective-style change.** `.card` (back) plus the six rules that
  `@apply` it — `.view-empty`, the two `.view-header/.view-footer` rules, both `.horizontal-tabs`
  panels, `.password-suggestions`, `.views-ui-dialog .views-override`. Same property set, same
  values; the *last-wins* value of every property is identical before and after. The two rules
  mixing a shorthand with its longhands (`padding`/`padding-bottom`, `margin`/`margin-top`) keep
  the shorthand ahead of its longhands in both versions.
- **`.card` resolved exactly as the plan predicted.** Back scope computes to `display:block`,
  `border 1px solid rgb(226,219,219)` (base-200), `border-radius 4px`, `background #fff`, and a
  real `shadow-sm` (`rgba(0,0,0,.1) 0 1px 3px 0, rgba(0,0,0,.1) 0 1px 2px -1px`) — `neo_back`'s
  full definition, inlined second. The failure mode the plan named (a card that lost its border,
  background or shadow) did not occur.
- **Not predicted by the plan: 16 standalone helper classes are no longer emitted.** `m-form`,
  `min-w-4`, `min-h-4`, `rounded-2xl`, `py-px`, `leading-normal`, `font-ui`, `mx-auto!`,
  `text-[10px]`, `md:btn-md`, `md:pt-6`, `md:mb-6`, `lg:pt-14`, `modal:m-0`, plus the two utility
  names nothing referenced in markup, `form-description` and `max-height-neo`. These were emitted
  only because their names appeared as literal text inside the `@apply` strings of the info-file
  utilities in the generated `tailwind.neo.css`, which content-scanning picked up. Moving the
  declarations into an import entrypoint ends that side-effect. A token-boundary search over
  **8,322** source files (twig/php/module/theme/inc/js/ts/yml across `web/themes`,
  `web/modules/contrib`, `web/modules/custom`, `web/profiles`) found **zero** uses of any of them
  as a class. The `@apply` expansions are untouched — `.badge`, `.ui`, `.form--inner`,
  `.container-center`, `.local-action` all still carry their inlined declarations.
- **Every migrated utility survives with identical declarations.** `card`, `badge`, `ui`,
  `container-center`, `container-content`, `local-action`, `form-label`, `form-item-bg`,
  `form-item-border` (8 rules), `form-item-border-radius`, `form-item-focus` (2 rules), `text-md`,
  `min-h-displace`, `page-title-spacing-t/b`, `form--inner` — identical counts in both scopes.

**Forms, both scopes.** All 9 `form-item-*` rules — including every `:hover`, `:focus`,
`:checked`, `:checked:hover` and `::placeholder` state — are **byte-identical** before and after in
both `front.css` and `back.css`, so the interactive states are provably unchanged rather than
merely observed. Visually: `/admin/config/system/site-information` and
`/admin/config/development/performance` (back) and `/contact-us` (front) at 1440px show bold
labels with required markers (`display:block; font-weight:700; font-size:14px; margin-bottom:4px`),
muted descriptions, 2px base-300 borders on white input backgrounds with 4px radius, and checked
toggles filled with the primary colour.

**Generated stylesheets.** `web/themes/{front,back}/src/css/tailwind.neo.css` lost the 20
info-file utility blocks and the front one gained
`@import ".../neo_front/src/css/_utilities.css"` — the expected consequence of the move.
