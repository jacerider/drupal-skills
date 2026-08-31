---
name: drupal-triage
description: "Triage a bug or a request: classify it, check it is not already built or already declined, reproduce a bug before believing it, and either write a ready-for-agent brief into the module's backlog or say exactly what is missing. Use when something is broken or wanted and the next step is not yet a spec."
argument-hint: "[module] [\"the bug or request, in your words\"]"
disable-model-invocation: true
---

# /drupal-triage

The intake. A bug report or a request arrives as a sentence; this skill turns it into one of
five defensible states and, when the work is ready for an agent, a **brief** that
`/drupal-spec` can start from cold — no interview, because a reproduced bug with a named
cause and testable criteria is already fully specified.

Vendored from mattpocock's triage state machine and standalone by design: the roles, the two
checks before recommending, reproduce-before-triaging and the durable brief are its; what
changed is where the record lives (a backlog entry, not a tracker), that the interview stays
in `/drupal-spec`, and that reproduction uses the site contract.

**Versus `/drupal-improve`'s targeted scan:** that grades an *architecture finding* — a
duplicated hunk, a wide interface — and hands it to a design interview. A page that does
not work, a button that does nothing, a behaviour someone wants: that is triage. A finding
that reads as a bug report sent to `/drupal-improve` is redirected here.

Read `$SITE/.claude/drupal.md` first: the browser row is how a UI claim is reproduced, the
Repositories rule says whether a module is a commit-eligible checkout, the Default tiers
table says how a fix will be verified.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Roles

Two **category** roles — `bug` (something documented or evidently intended does not
happen) and `enhancement` (something new or better). Five **state** roles:

| State | Meaning | Written as |
|---|---|---|
| `needs-triage` | being evaluated — the state of this conversation | never written |
| `ready-for-agent` | fully specified; an unattended run can do it | `**Status:** open` with a `**Brief:**` |
| `needs-info` | the reporter must answer something first | `**Status:** open — needs info: {the questions}` |
| `ready-for-human` | needs judgement, access or hands an agent has not got | `**Status:** open — ready for human: {why}` |
| `wontfix` | will not be done | `**Status:** rejected — {reason}`; already built: `rejected — already built: {where it lives}` |

A triaged request carries exactly one of each. The backlog keeps its three statuses and no
fourth — the state is the note after the dash, which `issues.sh`, `/drupal-improve` and the
sidebar already read past. Every state is a **backlog entry** in the site's
`docs/improvements/{module}.md` (site-only work: `docs/improvements/{site}.md`, as
`/drupal-review` files it), so the package's GitHub issue, `/drupal-spec`, the tickets, the
run and the sidebar all work unchanged. There is no tracker and no other file.

## Invocation

- **`/drupal-triage neo_loader "the Test loader button on the settings form does nothing"`**
  — triage that request for that module.
- **`/drupal-triage "…"`** — the module is inferred: a route path in the text →
  `grep -rl` it in `*.routing.yml`; a form, setting or plugin name → the module declaring
  it; nothing → site-only. Say which was chosen and why in one line.
- **Bare `/drupal-triage`** — *what needs attention*: every backlog entry whose status note
  reads `needs info:` or `ready for human:`, across `docs/improvements/*.md`, oldest first,
  one line each; then ask which to pick up (its answers are now in the conversation, or the
  user is the human it was waiting for). None → say so; do not invent work.
- **A quick override** — "move neo_loader 8 to ready for human" — edits the note, after
  confirming what will change. An unusual transition is flagged first: `rejected` → anything
  is `/drupal-spec`'s reopen path (say so, print it, stop); `planned` → anything means a plan
  exists (name it; that plan's ledger is where the change belongs).

**Site names never reach a package's backlog entry or issue.** Write route paths
(`/admin/config/neo/neo-loader`), never the host; the publish step scrubs as a backstop, and
a scrubbed sentence reads worse than one written right.

## Step 1: Read what exists

The contract; the module's `CONTEXT.md` and `docs/adr/` at its package root, and the site's
`CONTEXT.md` — the entry is written in that vocabulary; the backlog; and the package's issues,
`.claude/skills/drupal-improve/issues.sh list {module}` (`LOCAL` → the file alone). An entry
or issue that *is* this request — open, planned or rejected — ends the triage: say which,
quote its status, print the next command (`/drupal-spec {module} {n}` for an open one; the
plan for a planned one; the reopen path for a rejected one).

## Step 2: Classify

`bug` or `enhancement`, with one sentence of why. "The loader disappears before the test
fires" is a bug because the button exists to show the loader; "the loader should also test
a colour" is an enhancement. When it is genuinely both, the bug is triaged and the
enhancement becomes a second request.

## Step 3: Redundancy — by domain concept

Search the codebase for the behaviour **by what Drupal calls it**, not by the request's
words: the route and its controller or form, the plugin type and its plugins, the service,
the config key and its schema, the hook or event, the Twig function. Read the code that
answers. Report **where you looked** in one line — the reader must be able to see that
"not found" was earned. Already built → `rejected — already built: {where it lives}`; that
is a `wontfix` pointing at the thing, not a new plan.

## Step 4: Prior rejection

A `rejected` entry in the backlog, a closed `rejected` issue on the package, or an ADR that
declines this shape of change — matched by concept, not wording — is quoted, then asked
about (AskUserQuestion): **the decision stands** (Recommended — the entry gets one line
naming the prior decision, nothing else is written) / **reopen it** — which is the
`/drupal-spec` reopen path: print `/drupal-spec {module} {n}` and stop.

## Step 5: Reproduce a bug before writing anything

A bug is triaged on what happened, never on the claim.

- **UI:** the contract's browser row — Chrome DevTools against the site, a session from
  `ddev drush uli` when the page needs one. Open the page, do the steps, watch what happens
  (a screenshot, the console, the network tab when a request is involved). Then read the
  code path those steps exercised and name the cause when it is visible — which hook,
  which JS behaviour, which condition.
- **Backend:** `ddev drush` for a command or a service call, `ddev phpunit` for a test that
  already exists, a one-off script only when nothing else reaches it.

Three outcomes, each written into the entry as `**Reproduced:**`:

- **confirmed** — the steps, what was observed, the code path, the cause if found.
- **not reproduced** — what was tried and what happened instead → `needs info`, with the
  questions whose answers would change the attempt (which role, which content, which
  browser, since which release).
- **cannot reproduce here** — needs data, a role, a service or an environment this site
  has not got → `ready for human`, saying what.

An enhancement is not reproduced; its equivalent is Step 3's "where it would go".

## Step 6: Decide, and recommend before applying

State the category and state you recommend, with the reasoning and the one-paragraph
codebase summary that matters (where it lives, what it touches, the tier a fix verifies
at). Then ask (AskUserQuestion), the recommendation first:

- **`ready-for-agent`** — a confirmed bug with a visible cause, or an enhancement the
  request already settles (scope, data model, integration points — `/drupal-spec`'s own
  test for a fully specified request).
- **`needs info`** — the reproduction failed, or the request cannot be acted on without an
  answer. The questions are specific: never "please provide more information".
- **`ready for human`** — judgement, access, a design call, manual testing an agent cannot
  do. Say which.
- **`wontfix`** — already built, or not wanted; the reason is the one a future reader needs.
- **Escalate to the interview** — an enhancement too vague for a brief and too real to
  reject: print `/drupal-spec {module} "{the request}"` and stop. Triage never grills;
  the interview exists exactly once, in `/drupal-spec`.

## Step 7: Write the entry

The entry is `/drupal-improve`'s Step 3 shape with three fields it does not have. Every
downstream reader keys on field names, so nothing else has to change:

```markdown
### {the request, as a behaviour, in glossary vocabulary}

**Category:** bug | enhancement
**Strength:** Strong | Worth exploring | Speculative
**Where:** {route, form, plugin, service, hook — no file paths, no line numbers}
**Friction:** {what happens now, with the reproduction quoted}
**Change:** {what should happen, edge cases and error conditions named}
**Blast radius:** internals only | public API — {what sites touch}
**Verified by:** {the tier a fix verifies at — unit for a seam, visual for a page}
**Reproduced:** {confirmed — steps, observed, code path, cause | not reproduced — what
was tried | cannot reproduce here — what it needs}
**Brief:**
- **Key interfaces:** {by name — service ids, plugin ids, hooks, JS behaviours, config
  keys, routes; what each does now and what it should do}
- **Acceptance criteria:**
  - [ ] {specific, independently testable — the ticket carries these verbatim}
  - [ ] …
- **Out of scope:** {the adjacent thing an agent would otherwise touch}
**Status:** open
```

The brief is **durable**: the entry may wait weeks and the code will move, so it names
interfaces and behaviour, never files, lines or the current implementation's structure.
`needs info` and `ready for human` entries carry the same fields with the note on the
status line and no `Brief:`; a `wontfix` is the same entry with `rejected — {reason}`.

**Append** it — its ordinal is the next number and nothing above it moves — then publish:
`.claude/skills/drupal-improve/issues.sh publish-candidate --module {module} --candidate {n}`.
A `bug` entry's issue carries GitHub's `bug` label. A rejection publishes the same way, so
the package's issue closes with the reason and no site re-litigates it. `LOCAL` on stdout —
a site-only entry, or no `gh` login — is one line, and nothing waits on it.

## Step 8: Hand off

End with the one command the state implies:

- `ready-for-agent` → `/drupal-spec {module} {n}` — and say the interview will be skipped:
  the spec is written from the brief.
- `needs info` → the questions, restated; the entry is where the answers go.
- `ready for human` → why it cannot be delegated, and what would make it agent-ready.
- `wontfix` → where the built thing lives, or the recorded reason.

## Done when

The entry carries exactly one category and, as its status note, exactly one state; the
redundancy check said where it looked; a bug was reproduced or the entry says why it could
not be; a `ready-for-agent` brief stands on its own without this conversation; the issue
was published or `LOCAL` was said; and the user holds the next command. Everything written
is the site's uncommitted workspace, like every other skill's output.
