# 13 — /drupal-handoff

**Blocked by:** 01 (site contract format), 10 (end-to-end trial)
**Target:** aro (this repo)
**Verification:** Hand a real interrupted run to a fresh session using only the handoff document; it resumes without asking a question already answered.
**Prior art:** `reference/mattpocock-skills/skills/productivity/handoff/SKILL.md`, and `reference/mattpocock-skills/skills/in-progress/claude-handoff/SKILL.md` for a second, less finished take. What we add is the four-legs state — snapshot, branches, exported config, built assets — which a generic handoff has no reason to know about.

## What to build

The document that lets a fresh context pick up a run in flight. Long plans exhaust a context
window; resumption currently means re-reading the plan and guessing at everything the
transcript held.

It captures what the ticket files cannot: which decisions were made mid-run and why, what was
tried and rejected, what the failure output actually meant, and the state of the four legs —
snapshot, branches, exported config, built assets.

The test of a good handoff is negative: the receiving session should never need to ask a
question that was already answered.

## Acceptance criteria

- [ ] States plan, current ticket, and which tickets are complete.
- [ ] Records the snapshot name, branch list, and the rollback command.
- [ ] Captures mid-run decisions and their reasoning, not just outcomes.
- [ ] Records what was tried and rejected, so it is not retried.
- [ ] Notes any working-tree state a fresh session would otherwise misread.
- [ ] Is readable cold, with no reference to the conversation that produced it.
