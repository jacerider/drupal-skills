# 03 — /drupal-setup

**Blocked by:** 01 (site contract format), 02 (phase discovery script)
**Target:** aro (this repo)
**Verification:** Run against two real sites with different layouts; the emitted `.claude/drupal.md` is correct for both without hand-editing.
**Prior art:** `reference/hcf/skills/project-setup/SKILL.md` for the detect-then-write shape, and `reference/hcf/skills/project-update/SKILL.md` for how it handles re-running against an already-configured project and migrating a stale config. The drift-rather-than-overwrite behaviour comes from there.

## What to build

The once-per-site skill that produces the site contract. It inspects the site rather than
interviewing about it: finds the DDEV project, reads `composer.json` and `phpunit.xml`,
locates the config sync directory and any config_split configuration, detects phpcs, phpstan,
and Neo, and identifies which `jacerider/*` packages are source checkouts eligible to receive
commits.

It then runs phase discovery and prints the resolved pipeline, so the first thing you see
after setup is exactly what will fire during a run and in what order.

Where detection is ambiguous it asks. Where it is confident it states what it found and moves
on — setup should not become another interview.

## Acceptance criteria

- [ ] Writes a complete `.claude/drupal.md` matching the ticket 01 format.
- [ ] Correctly detects the Pantheon `config/` layout and the `dev` split on `wps`.
- [ ] Lists only packages that are genuine git checkouts, not detached-HEAD tag installs.
- [ ] Prints the resolved pipeline for all five phases after writing the contract.
- [ ] Re-running on a configured site reports drift rather than silently overwriting.
- [ ] Refuses to run outside a Drupal site and says why.
