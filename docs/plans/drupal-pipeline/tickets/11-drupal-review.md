# 11 — /drupal-review

**Blocked by:** 01 (site contract format)
**Target:** aro (this repo)
**Verification:** Run against a branch with a known planted defect on each axis; both are found.
**Prior art:** `reference/mattpocock-skills/skills/engineering/code-review/SKILL.md` — the two-axis split and the parallel sub-agent structure. Take the shape as-is; the Drupal content of the Standards axis is what we add. `reference/hcf/agents/standards-enforcer.md` for a second take on enforcement.

## What to build

A review of a branch on two independent axes, run as two separate passes because they fail
differently and conflating them lets one hide the other.

**Standards** — does this follow Drupal coding standards, the conventions already present in
this codebase, and the site's own patterns? Beyond what phpcs catches: injected services
rather than `\Drupal::`, correct plugin and hook usage, update hooks where schema moved,
translation and escaping in Twig.

**Spec** — does it do what the originating spec or ticket actually asked for? Not "does it
work" but "is this the thing that was specified", including the acceptance criteria that were
marked passing.

Usable on any branch, not only ones the pipeline generated — so it is worth having even
before `/drupal-run` is trusted.

## Acceptance criteria

- [x] Takes a review target: a commit, branch, tag, or merge-base.
- [x] Runs the two axes as separate passes and reports them side by side.
- [x] Standards axis catches Drupal-specific issues phpcs does not.
- [x] Spec axis reports acceptance criteria marked passing that are not actually met.
- [x] Reviews across all repositories the branch touches, not just the site repo.
- [x] Distinguishes confirmed defects from things worth a second look.
- [x] Reports nothing when there is nothing to report, rather than manufacturing findings.

## Implementation notes

- The planted-defect verification runs on a real branch alongside ticket 10's trial.

## Implementation notes (continued)

- **Trial finding (wps, neo-build-tailwind-stylesheet):** the first live review produced
  strong findings and left the user asking "now what?" — the report ended at the findings
  list. Step 5 added: state live-or-latent per confirmed finding (that call decides
  adopt-now versus fix-first, since nothing publishes until pkg push), then triage every
  finding into backlog candidates, fix-before-adopt, or out-loud acceptance.
