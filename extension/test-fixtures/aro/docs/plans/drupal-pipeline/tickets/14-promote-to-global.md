# 14 — Promote to global

**Blocked by:** 10 (end-to-end trial)
**Target:** aro (this repo) and `~/.claude/skills/`
**Verification:** After promotion, a session started in a different site can run the full pipeline with no project-local skill files present.
**Prior art:** None directly — both source repos distribute as plugins rather than as global skills. `reference/mattpocock-skills/scripts/` is worth a look for how it packages, in case plugin distribution becomes worth revisiting later.

## What to build

The promotion step and the script that makes it repeatable.

While in development the skills live in this repo's `.claude/skills/`, which means they are
only visible to sessions started here. Promotion copies them to `~/.claude/skills/`, where
every site sees them.

A copy, not a symlink. Skill discovery through symlinks is not behaviour this pipeline's
reliability should rest on, and a broken symlink fails in a way that is tedious to diagnose
at 2am.

The script must be safe to re-run and must never silently overwrite a global skill that has
diverged — if the global copy differs from what was last promoted, it says so and stops.

## Acceptance criteria

- [ ] `bin/sync.sh` copies every skill from `.claude/skills/` to `~/.claude/skills/`.
- [ ] Re-running is safe and reports what changed.
- [ ] Refuses to overwrite a global skill that has diverged from the last promotion.
- [ ] `--dry-run` shows what would change without doing it.
- [ ] A promoted pipeline runs from a site with no project-local skill files.
- [ ] The known cost is recorded in the spec: no version pinning, nothing shareable.
