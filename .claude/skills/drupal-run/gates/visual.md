---
name: visual
description: "A Neo build and a screenshot checked against the ticket's acceptance criteria."
phase: verify
order: 40
tier: visual
---

# Gate: visual

Runs `lint` first. Adds a build and a screenshot, so that visual work is checked visually rather
than assumed.

No prior art in either source repo. Theme, Twig, Neo component and SCSS work has no unit-testable
seam, and a ticket that compiles is not a ticket that looks right.

## Inputs

- The ticket file, for its acceptance criteria and the pages they describe.
- `.claude/drupal.md` → **Gates**, for the build and browser rows.

## What to check

### 1. Build

Run the contract's build command. A non-zero exit is a fail; report the build output verbatim,
because a Vite or SCSS error names the file and line and a paraphrase does not.

Watch for a build that succeeds while emitting warnings about a missing partial or an unresolved
import. Those compile and then render nothing, which is exactly the failure a screenshot catches
and a green exit code does not.

A build usually rewrites `config/neo_build.info.yml`, which is committed and shared. That change
belongs in the site repository's commit for this ticket. It is not config drift, and the `config`
gate's scope check should not see it — but if a ticket is both `config` and `visual`, name it in
the ticket's expected objects so nothing has to reason about the exception.

### 2. Screenshot

Open each page the acceptance criteria describe, using the contract's **browser** row, and
capture a screenshot with Chrome DevTools.

Capture at the widths the criteria imply. A criterion about a responsive layout needs more than
one; a criterion about a component in isolation needs the page that renders it, not the whole
front page.

### 3. Check the screenshot against the criteria

You did not build this — the gate runs in a verifier subagent that did not implement the
ticket — so look at the screenshot as a reviewer would, not as an author hoping it worked.

**State what was checked against, and what was seen.** Per criterion, one line naming the
criterion, the page and viewport, and the observation:

> Criterion 2 — "the card grid is three across above 1024px": `/programs` at 1280px shows three
> cards per row with even gutters. Met.

"Screenshot captured" is not a check. A screenshot nobody compared to anything is an artefact,
and this gate exists precisely because visual work is the kind most easily assumed correct.

Report a criterion that cannot be reached as **unverified with the reason** — no content of that
type exists, the component only renders for an authenticated role — never quietly as passing.

### 4. Absent tooling

A site with no build step or no way to drive a browser cannot run this gate — and a ticket
must never have been assigned `tier: visual` there: the contract's default-tier table routes
theme work to `lint`, and pre-flight refuses a `visual` ticket before the run starts (see
TIERS.md's availability mapping).

Reaching this gate with the tooling absent means pre-flight was bypassed. **Fail, do not
skip** — a screenshot nobody could take is work nobody looked at, and a passing report must
not cover it.

## Result

```
GATE visual: PASS — built clean; {n} criteria checked against {m} screenshots
GATE visual: PASS — criterion {k} unverified: {reason}
GATE visual: FAIL — build failed: {output}
GATE visual: FAIL — criterion {k} not met: {what the screenshot shows instead}
GATE visual: FAIL — this site cannot build or screenshot; the ticket should not carry tier: visual
```
