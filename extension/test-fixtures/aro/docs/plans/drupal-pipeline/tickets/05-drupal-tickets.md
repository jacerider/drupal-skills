# 05 — /drupal-tickets

**Blocked by:** 01 (site contract format), 04 (/drupal-spec)
**Target:** aro (this repo)
**Verification:** Run against a real spec; the resulting DAG is executable and every ticket is independently demoable.
**Prior art:**
- `reference/mattpocock-skills/skills/engineering/to-tickets/SKILL.md` — vertical slice rules, blocking edges, and the expand–contract sequencing for wide refactors. Take all three; the expand–contract passage is worth reading in full before writing anything.
- `reference/hcf/skills/plan-create/SKILL.md` Phases 4–5 — task sizing heuristics, dependency rules, cycle validation, and the ASCII dependency visualisation shown before approval.

The tier and target-repo fields are ours; neither source has them.

## What to build

The skill that turns a spec into tickets. Each ticket is a **vertical slice** — a narrow but
complete path through every layer, demoable on its own, sized to fit one fresh context
window. Not a horizontal layer that proves nothing until the next one lands.

Each ticket declares three things the executor needs and cannot infer: the tickets that
**block** it, the **repository** it targets, and its **verification tier**.

Tier assignment is the judgement call that makes the whole pipeline work. PHP logic with a
real seam gets `unit`. Site-building gets `config`, and the ticket must enumerate the config
objects it expects to change. Theme and Neo work gets `visual`. Everything else sits on the
`lint` floor.

Wide refactors are the exception to vertical slicing: sequence them expand → migrate in
batches → contract, each batch its own ticket, so the site stays working between them.

Before writing anything it presents the breakdown and the dependency graph for approval.

## Acceptance criteria

- [x] Every ticket declares blocked-by, target repo, and tier.
- [x] `config` tickets enumerate expected config objects; the list is not optional.
- [x] Validates the graph is acyclic and reports any cycle with the path that forms it.
- [x] Tickets whose work cannot collide are tagged isolated; everything else is not.
- [x] Presents the breakdown and graph for approval before writing files.
- [x] Writes numbered files to `docs/plans/<plan>/tickets/` in dependency order.
- [x] A wide refactor is sequenced expand–contract rather than forced into one slice.

## Implementation notes

- The real-spec run producing an executable DAG is ticket 10's trial; authoring criteria
  checked here. The ticket file format extends the dogfood format with `Tier:`, `Status:`,
  `Isolated:` and `## Expected config objects` — the fields the executor branches on.
