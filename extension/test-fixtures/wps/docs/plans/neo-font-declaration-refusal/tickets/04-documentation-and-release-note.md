# 04 — The documentation and the release note

**Blocked by:** 03 (Prepare refuses a declaration it cannot build)
**Target:** neo_font, wps
**Tier:** lint
**Status:** complete

## What to build

Three places currently promise the behaviour this plan removed, and one place has no record of the
change at all.

**The README** tells a local-font author that a missing file "throws an error during discovery".
It does not any more. Replace that with what actually happens — the font is dropped and logged, and
the next build refuses — and give the file a short section of its own on what a bad declaration
costs, so the answer is findable by someone who did not come looking at the local-fonts paragraph.

**The module's skill file** says the same thing twice: that a missing `src` "throws a
`PluginException` at discovery (i.e. breaks cache rebuild), not silently", and that a bad local
`src` "throws during discovery and can wedge the cache rebuild until fixed". Both become wrong in
the same direction. Its gotchas list is also where an author is most likely to meet this, so it is
where the severity rule belongs in one sentence: a problem the font cannot survive is a **font
declaration refusal**, dropped and logged at discovery and fatal at prepare; a problem the font
survives is a **font declaration report**.

**The release note.** `neo_font` has no `CHANGELOG.md`; create one, with this as its first entry.
The site's `docs/` is gitignored and does not travel, and this behaviour reaches roughly thirty
sites: a site that white-screens on a bad declaration today will render instead, which is better
but different, and a maintainer needs to be able to find out why from the package. The entry says
what a declaration problem now does at each of the two stages, that no site's emitted CSS changes
while its declarations are sound, and that nothing newly refuses — every one of these conditions
already failed, harder. Do **not** write a deprecation cycle into it: nothing is being removed and
nothing is being tightened. Match `neo_build`'s `CHANGELOG.md` shape — a `##` heading stating the
change as a sentence, then prose, no version number and no date.

**The installed skill copy.** The module's skill source and the site's copy under `.claude/skills/`
are required to be identical, and the copy is produced by the Neo skill-install command rather than
hand-copied. That is what makes this ticket a two-repository change.

Leave the shipped example font file alone. `neo-font-selector-collision` ticket 02 rewrites it, and
two plans editing one file is how a merge reverts a fix.

## Acceptance criteria

- [x] the README no longer says a missing font file throws during discovery, and says what happens
      instead at both stages
- [x] the module's skill file loses both throw-at-discovery passages and states the refusal/report
      rule once
- [x] `CHANGELOG.md` exists with one entry covering the change, describing no deprecation cycle
- [x] the entry records that a sound site's emitted CSS is unchanged and that nothing newly refuses
- [x] the module's skill source and the site's installed copy are identical afterwards, the copy
      regenerated rather than hand-edited
- [x] the shipped example font file is untouched

## Run log

### Attempt 1 — implementer

```
IMPLEMENTED 04
CHANGED web/modules/contrib/neo_font: README.md install/skills/neo-font-dev/SKILL.md CHANGELOG.md
CHANGED .: .claude/skills/neo-font-dev/SKILL.md
MESSAGE web/modules/contrib/neo_font: 📝 docs(font): record what a bad declaration now costs at each stage
MESSAGE .: 📝 docs(skills): regenerate the neo-font-dev skill copy
NOTES: The skill file carried a third stale throw claim beyond the two the ticket named — "the id guard, which still throws" — fixed alongside them; `drush neo:build:install` regenerates every module's skill copy but only the neo-font-dev one differed.
```

### Attempt 1 — verifier

```
VERIFIED 04: GATE lint: PASS — no PHP-lintable files changed, all 6 criteria proved against the code · PRECOMMIT: ok
```
