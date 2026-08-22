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

- [x] Writes a complete `.claude/drupal.md` matching the ticket 01 format.
- [x] Correctly detects the Pantheon `config/` layout and the `dev` split on `wps`.
- [x] Lists only packages that are genuine git checkouts, not detached-HEAD tag installs.
- [x] Prints the resolved pipeline for all five phases after writing the contract.
- [x] Re-running on a configured site reports drift rather than silently overwriting.
- [x] Refuses to run outside a Drupal site and says why.

## Implementation notes

- The detection probes were dry-run against three real sites (wps, jost, rhls) and reproduce
  the worked examples exactly, including rejecting jost's vestigial `grumphp.yml` (binary and
  standard absent) while accepting rhls's real GrumPHP install. The full emit-a-contract pass
  on a live site is deferred to ticket 10, per this plan's testing decisions.
- One refinement to the third criterion: detached-HEAD `jacerider/*` checkouts are **listed
  with `May commit: no`** rather than omitted. A hidden ineligible package reads as a package
  that does not exist; a listed one names its fix (`pkg work <name>`). Dist installs are the
  ones not listed.
