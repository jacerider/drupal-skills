# 01 — Site contract format

**Blocked by:** None — can start immediately.
**Target:** aro (this repo)
**Verification:** A hand-written `.claude/drupal.md` for one real site is unambiguous when read cold by an agent with no other context.
**Prior art:** `reference/hcf/skills/project-setup/SKILL.md` — generates `testing.md`, `code-standards.md` and `architecture.md`. Read what it captures and why; we collapse the three into one file. Also `reference/hcf/hooks/resolve-plans-dir.sh` for the pattern of resolving configured paths by script rather than by prose.

## What to build

The format of `.claude/drupal.md` — the single committed file that tells a global skill set
how one specific site works. Every other skill reads it, so its shape is the contract the
whole pipeline rests on.

It must carry: the DDEV project name; the commands for each gate (phpcs, phpstan, PHPUnit,
Neo build); which gates exist on this site at all; the config layout (sync directory, split
names, which splits are off-limits); the repositories a run may commit to; and the default
tier for each kind of work.

Written as markdown, not JSON — it has to be readable and hand-editable, and it has to hold
nuance a schema cannot.

## Acceptance criteria

- [ ] A documented template with every field named and its purpose stated.
- [ ] A worked example filled in for `~/Sites/augustAsh/wps`, including its Pantheon `config/`
      layout and the `dev` config_split.
- [ ] The format states explicitly which splits a run must never write.
- [ ] Absent optional gates are representable — a site with no phpstan is valid.
- [ ] A second example for a site with a different layout, proving the format generalises.
