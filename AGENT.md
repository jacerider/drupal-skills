# Drupal Agent Pipeline — development repo

This repo is where the `/drupal-*` skill set is **written and tested** before it is promoted
to `~/.claude/skills/`. It is not a Drupal site and contains no Drupal code.

> **Name collision:** `aro` is also a `jacerider` Drupal module. This directory is not a
> clone of it. If that changes, this project moves.

## Layout

```
.claude/skills/          skills under development — visible only to sessions started here
docs/plans/<plan>/       plans, in the format the pipeline itself emits
  ├── plan.md            status, ticket table, dependency graph, run record
  ├── spec.md            the spec
  └── tickets/NN-*.md    one file per ticket
reference/               read-only checkouts of the two source repos (gitignored)
extension/               VSCode sidebar over the format below — see extension/README.md
bin/sync.sh              promotion: copy skills to ~/.claude/skills (ticket 14)
```

**The extension parses the format this repo defines**, so a change to either belongs in the
same commit as the change to the other. It is read-only and never writes a plan, ticket or
backlog file — the run owns that ledger. Its parsers are tested against real plans copied into
`extension/test-fixtures/`; `node extension/out/preview.js <site>` prints the derived tree as
text without launching an extension host, which is the fastest way to see whether a format
change still parses. Promotion (ticket 14) copies only `.claude/skills/drupal-*` and does not
touch this directory.

## Adapt — do not rewrite

**This project is an adaptation of two existing repos.** Both are checked out at `reference/`
and **every ticket names the specific file it starts from**. Read that file before writing
anything. Several tickets are close to direct ports — ticket 02 (phase discovery) and ticket
12 (triage) especially — and rewriting them from scratch would be strictly worse than porting
work that is already correct and already tested.

```bash
git clone --depth 1 https://github.com/markshust/hcf.git reference/hcf
git clone --depth 1 https://github.com/mattpocock/skills.git reference/mattpocock-skills
git -C reference/hcf pull        # refresh
```

The spec's **Prior Art** section holds the full idea-to-source mapping, and a matching list of
what we deliberately do **not** take and why. That second list matters as much as the first:
each entry is a place where copying would import a bug or a mismatch, and without the
reasoning written down it looks like an oversight worth "fixing" later.

Where a ticket says there is no prior art — the `config` and `visual` tiers, the multi-repo
commit fan-out, the snapshot pre-flight — that is the genuinely new work. Neither source repo
has any concept of verifying something that isn't a test, or of a working tree containing more
than one repository.

## The development loop

1. **Write** a skill in `.claude/skills/<name>/SKILL.md`. It is picked up by sessions started
   in this directory.
2. **Trial** it on a real site by copying it into that site's `.claude/skills/`. Authoring can
   be checked here; behaviour cannot — the pipeline operates on a DDEV site with a real
   database, so anything touching runtime behaviour is unverified until it has run there.
3. **Promote** with `bin/sync.sh` once ticket 10's end-to-end trial passes. Copy, never
   symlink — skill discovery through symlinks is not something this pipeline's reliability
   should rest on.

## Conventions

- **Vocabulary is fixed.** A **plan** is a container directory holding one **spec** and N
  **tickets**. Do not reintroduce "task" (HCF's word) or "issue" (Drupal.org's word) — they
  were retired deliberately so no word means two things.
- **This plan dogfoods its own format.** `docs/plans/drupal-pipeline/` is written in the exact
  structure `/drupal-tickets` will generate. If the format is awkward to work from here, that
  is a finding: fix the format before writing the skill that emits it.
- **Every ticket declares** blocked-by, target, and verification. A Drupal plan declares a
  tier instead of a plain verification; this plan builds skills, not Drupal code, so it does
  not.
- Skills are **standalone**. Do not add a dependency on `mattpocock-skills` or any other
  plugin — the pipeline runs unattended against production sites and must not depend on
  something that can be uninstalled underneath it.
- **Orchestrators stay thin.** Anything that loops over units of work (`/drupal-run`,
  `/drupal-backlog`) spawns a fresh subagent per unit, briefs it by pointers (paths, never
  pasted content), and reads one structured line back. A session that does the work itself
  across many units fills its context and degrades exactly when it matters most.

## Two hazards worth not rediscovering

**Never `git add -A` at a Drupal site root.** `web/modules/contrib/` is gitignored there, so
such a commit captures none of the package work while appearing to succeed. This is the exact
bug in HCF's orchestrator and the reason the commit stage fans out per repository. Any
simplification of that stage must preserve per-repository staging.

**A DDEV snapshot restores the database only.** Not exported config, not built assets, not the
git state of package checkouts. Pre-flight covers all four legs or the run is not recoverable.

## Reference

Design record and the full comparison that produced it:
https://claude.ai/code/artifact/484bfcca-289a-4672-a25f-650b4ad423d6
