# 12 — /drupal-triage

**Blocked by:** 01 (site contract format), 10 (end-to-end trial)
**Target:** aro (this repo)
**Verification:** Move three real incoming requests through the machine; each ends in a defensible state with a brief good enough to hand to a run.
**Prior art:** `reference/mattpocock-skills/skills/engineering/triage/` — the whole directory, including its `AGENT-BRIEF.md` and `OUT-OF-SCOPE.md` reference docs. **This is close to a direct port.** The role vocabulary, the state transitions, the redundancy and prior-rejection checks, and the reproduce-before-triaging rule are all already right. What changes: it targets local plans rather than a tracker, `ready-for-agent` hands off to `/drupal-spec`, and the codebase search is by Drupal domain concept — entity type, bundle, view mode — rather than by wording.

## What to build

The intake state machine, built only after the interview path has proven itself.

Two category roles — `bug`, `enhancement`. Five state roles — `needs-triage`, `needs-info`,
`ready-for-agent`, `ready-for-human`, `wontfix`. Every triaged request carries exactly one of
each.

Before recommending anything it does two checks against the codebase: **redundancy** — is this
already built, searched by domain concept rather than by the request's wording — and **prior
rejection** — has something like this already been declined. A request that is already
implemented is a `wontfix` pointing at where it lives, not a new plan.

For a bug it reproduces the claim before writing anything. A confirmed reproduction makes a
far stronger brief, and a failure to reproduce is itself the answer.

`ready-for-agent` means a brief exists that `/drupal-spec` can start from cold.

## Acceptance criteria

- [ ] Applies exactly one category role and one state role.
- [ ] Runs the redundancy check by domain concept and reports where it looked.
- [ ] Reproduces a bug before triaging it, and reports what happened either way.
- [ ] Escalates an under-specified request to an interview rather than guessing.
- [ ] Writes an agent brief on `ready-for-agent` that is sufficient without the conversation.
- [ ] Records rejected enhancements so the same request is not re-litigated later.
- [ ] Flags an unusual state transition and asks before applying it.
