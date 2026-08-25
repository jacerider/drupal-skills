# 05 — The Composer conflict and the record that travels

**Blocked by:** 03 (Prepare names the extension at fault), 04 (Delete the conversion machinery)
**Target:** neo_build, wps (site)
**Tier:** lint
**Status:** complete

## What to build

The guard that fires before a build, and the statement of the rule in the places that reach other
machines.

**The Composer conflict.** `neo_build`'s `composer.json` gains
`conflict: { "jacerider/neo_theme": "<1.1" }`. Sites without `neo_theme` are unaffected; a site with
an older one cannot install the pair at all, which is the earlier and better failure than a build
that refuses. It cannot bite this site before release — Composer resolves a VCS package's metadata
from its tag, not from the working checkout — so nothing here should be expected to break, and
nothing should be "fixed" if `composer install` stays quiet.

**The README.** Its COMPONENTS section documents the feature with Tailwind 3 dot-path values
(`backgroundColor: colors.white`, `borderRadius: borderRadius.lg`) and the `'@apply …': {}` key form,
which no site uses and which emits an at-rule followed by an empty block — verified in the container.
Under the flat declaration rule that key form is an array value and is refused by the same check that
refuses nesting. The section loses all of it and gains the rule, with the import-entrypoint remedy for
anything needing a state, a pseudo-element or a nested selector, and an example that actually works:
`apply: '@apply …'`, which is what all eight real uses across `neo_theme` wrote.

**The skill.** `install/skills/neo-build/SKILL.md` carries the same `'@apply …': {}` example and gets
the same treatment. The `.claude/skills/neo-build` copy in this site is generated from that source and
is regenerated to match — never edited directly. That copy is why the site is a target.

**The release note.** `CHANGELOG.md` is where this package's record lives. The note names the three
things a reader needs: the machinery is gone, the removed forms are now refused with the extension
named, and the Composer conflict stops the incompatible pairing at install. It states the release
order the plan assumes — `neo_theme` 1.1.0 first, `neo_build` after — and it says where to put a rule
that needs a state, because that is the question the refusal will prompt.

**Why the README and the CHANGELOG rather than the ADR.** `.gitignore:140` excludes `/docs` in this
site repository, so ADR 0003 and this plan reach no other machine. The package files travel with the
module to roughly thirty sites; the ADR is the local record, not the authority.

ADR 0003 is already written, and candidate #9 in `docs/improvements/neo_build.md` is already marked
`planned` — both by `/drupal-spec`. Neither is this ticket's work.

## Acceptance criteria

- [x] `neo_build`'s `composer.json` conflicts with `jacerider/neo_theme` below 1.1
- [x] the README's COMPONENTS section states the flat declaration rule with the import-entrypoint
      remedy, and its example carries no camelCase, no Tailwind 3 dot-path value and no
      `'@apply …': {}` key
- [x] the `neo-build` skill source states the same rule and carries the same corrected example
- [x] the site's `.claude/skills/neo-build` copy is regenerated and identical to the skill source
- [x] `CHANGELOG.md` carries a release note naming the removal, the refusal and the conflict, and the
      release order it assumes


## Verification record

**The conflict.** `"conflict": { "jacerider/neo_theme": "<1.1" }`, added after `require`.
`composer validate` reports the file valid. As the ticket predicted, it cannot bite this site
before release — Composer resolves a VCS package's metadata from its tag, not the working
checkout — so nothing here changed and nothing was "fixed" to make it quiet.

**The README.** The COMPONENTS section's example carried all three refused forms:
`'@apply mt-6 …': {}` (an array value), and `backgroundColor: colors.white` /
`borderRadius: borderRadius.lg` / `boxShadow: boxShadow.xl` (camelCase names with Tailwind 3
dot-path values that no site uses). It now shows `apply: '@apply …'` and flat kebab-case
properties, states the rule and both refused forms, and carries a worked import-entrypoint
example — the library flag and the CSS file together, since "move it to an import entrypoint"
is not actionable without both.

**The skill.** `install/skills/neo-build/SKILL.md` carried the same `'@apply …': {}` form and got
the same treatment. The site's `.claude/skills/neo-build/SKILL.md` was regenerated with
`drush neo:build:install` — never edited directly — and `cmp` reports it byte-identical to the
source. It is tracked in the site repository, so it is committed as this ticket's deliverable
rather than reported as untracked.

The regeneration needed a `ddev mutagen sync` before the host saw it: `ddev drush` writes inside
the container, and the first `cmp` compared a stale host copy. Worth knowing, because the
difference looks like a failed regeneration.

**The CHANGELOG.** A note at the top naming the three things: the machinery is deleted, the removed
forms are refused with the extension named and prepare failing rather than warning, and the
Composer conflict stops the pairing at install. It states the release order the plan assumes —
`neo_theme` 1.1.0 first, `neo_build` after — and says where a rule needing a state goes, because
that is the question the refusal will prompt.

**Not this ticket's work, and left alone:** ADR 0003 and candidate #9 in
`docs/improvements/neo_build.md`, both already written by `/drupal-spec`.

**Gate.** `lint` passes with nothing to lint: the ticket changed only Markdown and JSON, so no file
survives the PHP extension filter. No enrollment drift from editing the skill body — confirmed by
the `verify` phase call, and expected, since step bodies are deliberately not hashed.
