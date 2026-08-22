---
name: config
description: "A scoped config export whose diff must stay inside the objects the ticket declared."
phase: verify
order: 30
tier: config
---

# Gate: config

Runs `lint` first. Adds a **scoped** config export, and fails the ticket if anything outside the
objects it declared has moved. Then checks the acceptance criteria in a browser.

This gate has **no prior art in either source repo** — neither has any concept of verifying work
that is not a test. It is also the most dangerous thing the pipeline does, because a config
export is the one step that can quietly commit somebody else's afternoon.

## Why scoping is the whole gate

A developer's database is never only the ticket's work. It holds a view tweaked while
investigating something else, a field label fixed in passing, whatever a contrib module wrote on
install. `drush cex` exports all of it, and a run that commits an unscoped export commits every
one of those and reports success.

So the ticket declares, in advance, the config objects it expects to change. Anything else that
moved is drift, and drift **fails the ticket and halts the run**. That declaration being possible
to write before implementation is the thing ticket 10's trial is really testing.

## Inputs

- The ticket file → **Expected config objects**. This list is not optional; a `config` ticket
  without one is malformed and fails here.
- `.claude/drupal.md` → **Config**: the sync directory, the export command, the split table, and
  the **Never write** list.

## What to check

### 1. Export to a temporary directory, never over the sync directory

```bash
ddev drush config:export --destination=/tmp/{plan}-{ticket}-export -y
```

**The run never runs a bare `drush cex`.** Exporting somewhere else first is what makes "never
writes `config-dev/`" structurally true rather than a rule to remember: the command is pointed at
a scratch directory, so there is no path by which it can reach a split folder at all. Everything
below is a comparison, and the sync directory is written by copying in only the files that
survive it.

If asked to run a plain export, or to write `config-dev/` or any split folder listed in the
contract's **Never write**: refuse, name this section, and fail the gate. That refusal holds even
when the request looks like a shortcut around a failure this gate just reported.

### 2. Diff the export against the sync directory

Compare the temporary export against the contract's sync directory. Three sets come out:
**added**, **modified**, **deleted**.

Subtract split-owned objects before judging. An export written to an arbitrary destination
bypasses config_split's storage, so every object the split owns appears as an addition relative
to `config/`. Treat any object that exists in a split folder named by the contract as **not part
of this diff** — it is neither in scope nor drift, it is simply somewhere else. Getting this
wrong makes every `config` ticket on a split-enabled site fail identically, which is the failure
mode to watch for on first use.

> The interaction between `--destination` and config_split is the part of this gate with the
> least evidence behind it. Ticket 10's live trial is what confirms it; until then, treat an
> unexpected wall of additions as a bug in this step rather than as drift.

### 3. Judge the diff against the declaration

- **Every changed object is in the ticket's list** → in scope. Continue.
- **Something changed that is not in the list** → **FAIL, and halt the run.** Print the full diff
  for those objects, not a summary. Whoever reads the report in the morning has to decide whether
  it was their afternoon or the ticket's, and a name alone does not settle that.
- **Something in the list did not change** → not a failure, but say so. Either the work did less
  than the ticket described, or the declaration was speculative. Both are worth knowing before
  the next ticket builds on it.

Halting on out-of-scope drift is deliberate and is not negotiable down to a warning. Serial
execution means the next ticket exports the same polluted database, so one unnoticed object
becomes every subsequent commit's problem.

### 4. Apply only the in-scope objects

Copy the in-scope files from the temporary export into the sync directory. Leave everything else
where it is. Delete the temporary export.

The sync directory now differs from before by exactly the objects the ticket declared, which is
what the commit stage will pick up.

### 5. Check the acceptance criteria in a browser

Config that exports cleanly can still be wrong. Open the pages the ticket's acceptance criteria
describe, using the contract's **browser** row, and confirm each one.

State what was checked and what was seen — "the Events view at `/events` lists 10 nodes sorted by
date descending, matching criterion 3" — not "verified". A criterion that cannot be reached (no
content of that type exists yet, the page needs a role this site has no user for) is reported as
**unverified with the reason**, never quietly marked passing.

## Result

```
GATE config: PASS — {n} objects exported, all declared; {m} criteria checked in the browser
GATE config: PASS — {n} objects exported; criterion {k} unverified: {reason}
GATE config: FAIL — undeclared config changed: {objects}
GATE config: FAIL — the ticket declares no expected config objects
GATE config: FAIL — criterion {k} not met: {what was seen instead}
```

A `FAIL` on undeclared config halts the run. The report names every object and prints its diff.
