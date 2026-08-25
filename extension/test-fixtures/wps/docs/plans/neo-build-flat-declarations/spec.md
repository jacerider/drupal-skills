# Spec: Flat Tailwind declarations in info.yml

**Plan:** `neo-build-flat-declarations`
**Created:** 2026-08-22
**Status:** ready
**Source:** improvement candidate #9 in `docs/improvements/neo_build.md` (Review 2026-08-22,
strength Strong), four interview rounds. The interview **reversed the candidate**: it proposed
pinning the machinery with tests and explaining it in docblocks; the decision taken is to
migrate its one consumer and delete it.

## Problem Statement

The Tailwind stylesheet accepts two spellings of the same thing. A property name written
`marginBottom` is converted to `margin-bottom`; a key whose value is an array becomes a nested
rule. Both are conveniences from the Tailwind 3 JavaScript-config era, expressed in YAML,
where neither has a reason to exist — and the same declarations are already written as plain
CSS forty-plus times over in the very theme that uses the YAML form.

The `neo-build-tailwind-stylesheet` plan ordered this machinery removed, having found that no
generated stylesheet on any site contained camelCase or a nested rule. The byte gate refused
the removal, correctly: the output was clean *because the converter cleaned it*. Thirteen
properties would have shipped as invalid camelCase and every nested selector would have
collapsed to the literal string `Array`, breaking every form control on every site.

That refusal left the worst of both. The machinery stayed, and the only record of why lives in
a plan ticket under `docs/`, which this site gitignores — one machine, no other developer.
Nothing in the package says a word about it. Meanwhile the package's own README and the
`neo-build` skill both document the feature with Tailwind 3 values (`backgroundColor:
colors.white`) and a key form no site uses, which emits an at-rule followed by an empty block.

The silent-failure risk is live rather than theoretical. `neo_build` and `neo_theme` are
separately versioned packages with no dependency between them, so a site can pair a new
`neo_build` with an old base theme. Today that pairing produces invalid CSS and a build that
reports success.

## Solution

One way to write Tailwind data in an info file: flat declarations, kebab-case property names,
plus the `apply:` key. Anything with a state, a pseudo-element or a nested selector is written
as real CSS in an import entrypoint — where the base theme already keeps the great majority of
its utilities.

`neo_theme` moves every info.yml `utilities:` block into an import entrypoint, so none of its
three info files declares Tailwind data any more. `neo_build` then deletes the conversion
machinery outright and refuses the removed forms loudly: prepare throws, naming the extension,
the selector and the key, and says what to write instead. A Composer conflict stops the bad
pairing one step earlier still.

## User Stories

1. As the maintainer of `neo_base`, I want every utility the theme defines to live in one
   place and one syntax, so that I am not choosing between YAML and CSS for the same job.
2. As a module author adding a Tailwind utility, I want the info file to accept exactly one
   shape, so that a form that happens to parse cannot produce CSS that silently does nothing.
3. As a module author who needs a `:hover` state, I want to be told where that belongs, so
   that I write it as CSS rather than discovering a YAML nesting convention.
4. As a developer updating `neo_build` on a site whose base theme is behind, I want the build
   to stop and name the extension at fault, so that I never ship a site whose form controls
   silently lost their styling.
5. As that same developer, I want Composer to refuse the incompatible pair outright, so that
   the failure arrives before a build rather than during one.
6. As the next reader of `TailwindStylesheet`, I want the class to do one thing to a property
   name — nothing — so that I can predict the emitted bytes from the input without tracing a
   converter and a recursion.
7. As a developer reading the package README or the `neo-build` skill, I want the documented
   example to be a form that actually works, so that following the docs does not produce
   malformed CSS.
8. As the person who audits this module next, I want the reason this machinery went to live in
   the package itself, so that the record travels to every site rather than sitting in a
   gitignored directory on one machine.

## Implementation Decisions

**The rule.** An extension's `neo:` block may declare Tailwind data only as flat declarations
with kebab-case property names, plus the `apply:` key. A property name carrying an uppercase
letter, or a value that is an array, is refused. This is the **flat declaration rule**, and it
is recorded in ADR 0003.

**What leaves `neo_build`.** `convertPropertyName()`, `processNestedProperties()`,
`normalizeNestedSelector()` and the recursion in `formatRule()` are deleted from
`Generator/TailwindStylesheet`. Property names are emitted verbatim; the class stops touching
them at all. The rule storage, comparator, `@theme` block, layer handling and emit order are
untouched — this plan changes what the stylesheet accepts, not what it renders.

**What leaves `neo_theme`.** Every info.yml `utilities:` block moves into an import
entrypoint, in all three themes:

- `neo_base` — all eighteen utilities move to `neo_base/src/css/_utilities.css`, which already
  holds forty-plus `@utility` blocks including nested `&:hover`. Nine of them use camelCase or
  nesting and are the reason for the plan; the other nine move with them so the theme has one
  home rather than two.
- `neo_back` — its two `apply:`-only utilities move to its existing
  `neo_back/src/css/_utilities.css`.
- `neo_front` — has no import entrypoint of its own, so it gains one: a `global-utilities`
  library flagged `neo: { import: true }` pointing at `neo_front/src/css/_utilities.css`,
  mirroring its two siblings. Its two `apply:`-only utilities move there.

Each theme's `neo:` block keeps its remaining keys (`scope`, and `group` on `neo_base`) and
loses `utilities:` entirely. Nothing else in the info files changes.

**The declaration refusal.** The check lives in `TailwindStylesheet::addRule()`, the one gate
every rule passes through, so a build event subscriber passing a camelCase name or an array
value is caught on the same terms as an info file. The stylesheet throws
`\InvalidArgumentException`. The preparer, which knows which extension's data it is reading,
catches and rethrows with the extension named, so the message carries extension, selector, key
and the remedy: write kebab-case, or move the rule to an import entrypoint. Prepare **fails**;
it does not warn and continue, because a build that cannot emit correct CSS must not emit a
build.

**What counts as refusable.** A property name containing an uppercase letter, unless it begins
`--` (custom properties are case-sensitive and are the caller's business). A property value
that is an array. Everything else passes through as before; vendor-prefixed names such as
`-webkit-font-smoothing` are unaffected.

**The Composer guard.** `neo_build`'s `composer.json` gains
`conflict: { "jacerider/neo_theme": "<1.1" }`. Sites without `neo_theme` are unaffected; sites
with an older one cannot install the pair at all, which is the earlier and better failure.

**Release order.** `neo_theme` releases first as a **minor, 1.1.0** — nothing about the
compiled output changes, but the boundary is what the conflict is written against and the bump
is the signal that the base theme's declarations moved. `neo_build` releases after, carrying
the removal, the refusal and the conflict together. Releases are the user's call and are not
part of this plan's work; the plan states the order the tickets assume.

**Documentation.** The README's COMPONENTS section and the `neo-build` skill both lose the
camelCase example, the Tailwind 3 dot-path values and the `'@apply …': {}` key form, and gain
the flat declaration rule with the import-entrypoint remedy. The skill's source is
`install/skills/neo-build/SKILL.md` and the `.claude/skills` copy is regenerated to match. The
class docblock's "Basic usage" example loses its camelCase and nested lines and states the
rule. ADR 0003 is this site's record; the README is the copy that travels.

**Repositories.** `neo_theme` (info files, libraries, CSS), `neo_build` (stylesheet, preparer,
tests, composer.json, README, skill source), and the site repo for the rebuilt
`web/themes/*/dist`, the regenerated `.claude/skills` copy and whatever
`config/neo_build.info.yml` picks up on the first build — the contract notes that record lags
three installed packages and will be rewritten by any build.

**What stays.** The info.yml `utilities:` and `components:` route itself, which is how a module
without a CSS entrypoint contributes Tailwind data; the `apply:` key; and the emit order and
`@import`-last rule of ADR 0001.

## Testing Decisions

**unit** — the refusal, in a new test class beside the characterisation suite (not inside it:
that suite documents excluding camelCase and nesting by construction, and its value is that it
stays unedited). Cases: an uppercase property name throws; an array value throws; a `--`
prefixed name with uppercase does not; `-webkit-`-style names do not; the message names the
selector and the key.

**unit** — `TailwindStylesheetCharacterisationTest` passes **unedited**. It was written to
survive removals untouched and excludes both removed capabilities on purpose, so an unedited
green run is the proof that the deletion changed nothing for flat data. Any edit to that file
in this plan is a behaviour change wearing a green tick.

**kernel** — the preparer names the extension. `PreparerTest` already runs the real preparer
against the `neo_build_test` fixture module and theme in a temporary project root, so a fixture
declaring a camelCase utility gives a real end-to-end assertion on the message. The fixture
must not carry the bad declaration outside this test, or every other prepare assertion fails
with it.

**visual** — forms in both scopes at https://wps.ddev.site, since the nine migrated utilities
are exactly the ones that style labels, descriptions, backgrounds, borders and the focus,
hover and checked states of every form control. `ddev drush uli` for anything behind a
permission.

**build** — the migration's proof is the compiled `dist/` CSS, captured before the move and
compared after, for both scopes. The generated `tailwind.neo.css` necessarily changes — the
moved text arrives through the trailing `@import` block instead of the top-level rules section
— so the byte gate moves down a level. Byte-identical `dist/` passes. A diff that is only rule
ordering passes on a rule-by-rule review that shows nothing but position moved, with the
visual pass deciding. Anything else fails.

**lint** — phpcs (`Drupal,DrupalPractice`) and phpstan on the changed PHP. The site's phpstan
gate command works again on this site since the `neo-build-preparer` plan; `neo_build` is in
`paths:` now, so a clean pass is a real pass.

The YAML-to-CSS move itself has no tier above the `dist` comparison and the visual pass, and
that is stated here rather than left for ticket-writing to discover: there is no seam to unit
test in a theme's info file, and no config object to enumerate.

## Out of Scope

- **Improvement candidates #10 and #11** — the `base` key that `getTailwindInfo()` still
  advertises and now silently drops, and the `--` key in component data that throws a
  `TypeError` out of the CSS generator. Both are in the same file family and both stay open.
  #11 is tempting to absorb, since it is also a refusal in `addRule()`'s vicinity — but it
  concerns the `$properties` argument itself rather than a value inside it, and folding a
  second behaviour change into a migration whose proof is byte-equality would blur what the
  `dist` comparison is testing.
- **Migrating any other extension's info.yml Tailwind data.** There is none: across all nine
  sites, `neo_base`, `neo_front` and `neo_back` are the only extensions declaring `utilities:`,
  `components:` or `base:` at all.
- **Removing the info.yml Tailwind route.** A module with no CSS entrypoint needs it. The rule
  narrows what it accepts; it does not deprecate it.
- **A deprecation release for `neo_build`** that warns while still converting. Declined in
  round 2: the Composer conflict provides the protection an intermediate release would, without
  the tracking obligation.
- **Verifying the build on a second site.** Declined in round 4. No site among the nine
  redefines any migrated utility — checked — and `mnair-shop`'s `neo_theme` checkout tracks
  `master`, so getting the change there before release means branch surgery on a shared
  package. The Composer conflict and the runtime refusal are what protect it.
- **`neo_front.libraries.yml`'s malformed scope key.** Its `global` library declares
  `neo: { scope: { scope: front } }` where its siblings declare `neo: { scope: back }`. Noticed
  while reading; it is not this plan's business and is left alone.

## Further Notes

**The evidence, gathered 2026-08-22.** Nine local sites run `neo_build` and all nine carry
`neo_base`. Every one depends on the camelCase conversion (22–25 keys); eight of the nine also
depend on nesting (7 selectors). Outside `neo_theme`, across every `neo:` block in every info
file on all nine sites: **zero** camelCase keys and **zero** nested selectors. The consumer
surface is one package.

**`mnair-shop`, named in round 1 as the site of concern.** It declares nothing of its own —
its exposure is the shared `neo_base`, same as everywhere. What is different is that its
`neo_theme` checkout tracks `master` while every other site is on `develop`, and it sits at
`1.0.148` against `1.0.170` here. It is therefore the most likely site to meet a new
`neo_build` beside an old base theme, which is the case the Composer conflict and the runtime
refusal exist for.

**The `'@apply …': {}` form, verified in the container.** The README and skill both document
`.card: { '@apply rounded-lg border shadow-xl p-6': {} }`. Run through the stylesheet it emits
`@apply rounded-lg border shadow-xl p-6 {` followed by an empty block. All eight real uses
across `neo_theme` write `apply: '@apply …'` instead. Under the flat declaration rule the
documented form is an array value and is refused by the same rule that refuses nesting — one
check retires both the malformed example and the machinery.

**Two branches nobody reaches.** `normalizeNestedSelector()`'s `:hover` → `&:hover` prefixing
has no live consumer — every nested key in `neo_base` already starts with `&` — and
`convertPropertyName()`'s `&` and `:` guards are unreachable, because a key containing either
is an array value routed to the nested branch before the converter sees it. Both leave with the
methods that contain them; neither needs its own justification.

**Where the record has to live.** `.gitignore:140` excludes `/docs` in this site repo, and
`CONTEXT.md` with it. Plans, tickets and ADRs written by this pipeline reach no other machine.
That is why the durable statement of this rule is the package README and the class docblock,
which travel with the module to roughly thirty sites, and why ADR 0003 is described as the
local record rather than the authority.
