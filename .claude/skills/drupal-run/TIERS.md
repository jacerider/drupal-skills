# The verification ladder

Four tiers. Every ticket declares exactly one, and the executor enforces whatever that tier
requires. This is the load-bearing difference from both source repos, which each gate work on a
passing test and have no path for work that has no seam.

TDD can gate maybe 40% of Drupal work. The rest — views, field and form displays, block layout,
menus, recipes, Twig, Neo components — has no unit-testable seam, and pretending otherwise
produces either a fake test or an ungated commit.

## The ladder

**Cumulative downward to `lint`, and no further** — every tier runs `lint` first; the
tiers above it are alternatives to each other, not a stack.

| Tier | Adds | Gate |
|---|---|---|
| `lint` | phpcs and phpstan on changed files | [`gates/lint.md`](gates/lint.md) |
| `unit` | a PHPUnit test at a real seam, written first | [`gates/unit.md`](gates/unit.md) |
| `config` | a scoped `drush cex`, then a browser check | [`gates/config.md`](gates/config.md) |
| `visual` | a build, then a screenshot checked against the criteria | [`gates/visual.md`](gates/visual.md) |

A ticket declaring `tier: config` runs every `verify` step whose own `tier` is `lint`, `config`
or `always`. It does **not** run `unit` — the tiers above `lint` are alternatives to each other,
not a stack. A ticket that genuinely needs both a test and a config export is two tickets, or one
ticket at `unit` that names its config objects, and `/drupal-tickets` should have caught it.

## Resolution

Gates are not hardcoded anywhere. They are files declaring `phase: verify` and a `tier`, resolved
by `discover-phases.sh` like any other step. See [PHASES.md](PHASES.md).

That is what lets a site add its own: drop a file in `<site>/.claude/agents/` or a skill in
`<site>/.claude/skills/`, declare `phase: verify`, and it runs. Give it `tier: always` — the
default — and it runs for every ticket regardless of tier, which is what a site-wide check
usually wants.

To **replace** a bundled gate rather than add to it, give the file the gate's `name`. A site file
overrides a global file overrides a bundled gate, entirely.

## Who runs a gate

In a run, gates are executed by a **verifier subagent that did not write the code** — a
fresh context per ticket, handed the ticket, the contract, this file and the gate files by
path. The `unit` gate's revert-and-rerun check and the `visual` gate's screenshot judgement
rest on that independence: an author grading its own Red evidence is the thing this
arrangement ends. Full tool output goes to the ticket's verify log; only the `GATE` lines
travel back.

The mechanical part — the whole `lint` gate, and the `unit` gate's revert-and-rerun — is one
script, [`verify.sh`](verify.sh), so it runs the same way every night and costs the verifier
one command instead of sixty turns. The verifier's turns go to judgement: Red evidence,
over-implementation, the acceptance criteria, and the `config` and `visual` gates, which are
not mechanical.

## The result contract

Every gate ends with exactly one line, so the executor can branch without parsing prose:

```
GATE {name}: PASS[ — {note}]
GATE {name}: FAIL — {reason}
GATE {name}: SKIP — {reason}
```

- **PASS** — the gate ran and the ticket met it. A trailing note carries a partial skip or an
  unverified criterion; the ticket still passed, and the report still says what was not checked.
- **FAIL** — the gate ran and the ticket did not meet it. The executor retries the ticket once
  with this output in context, then halts the whole run.
- **SKIP** — the gate could not run, because the tool it needs is not available on this site.
  **Not a failure.** The reason is quoted from the site contract's `Available: no` row.

### What each tier requires of the site

Tier availability is settled **once, at pre-flight**, against this mapping — the contract's
Gates table has no row named `config` or `visual`, so this is where tier meets row:

| Tier | Requires from the contract |
|---|---|
| `lint` | phpcs `yes`. phpstan may be absent or partial — the gate reports the exclusion. |
| `unit` | `lint`'s, plus phpunit `yes`. |
| `config` | `lint`'s, plus browser `yes`. The export command comes from the Config section. |
| `visual` | `lint`'s, plus build `yes` and browser `yes`. |

Pre-flight refuses any ticket whose tier's requirements the contract does not meet, before the
run starts. The alternative — silently downgrading, say a `unit` ticket to `lint` — would land
unverified work under a passing report, when the tier was somebody's judgement that this work
needs that check. A site missing a tool gets that judgement routed away at *planning* time by
the contract's default-tier table, and refused at *pre-flight* if a ticket demands it anyway.

### Skip versus fail

It follows that the four tier gates never legitimately find their own tool missing mid-run —
pre-flight already proved it present. A tier gate that does anyway is evidence pre-flight was
bypassed, and that is a **FAIL**, never a quiet skip.

**SKIP is for the steps pre-flight does not vet**: a site-added `verify` step (`tier: always`,
usually) whose tool is not on this machine skips with the reason from the contract's
`Available: no` row — stated in the report, because a ticket that passed with a step skipped
passed a smaller gate than one that ran it. A *partial* absence inside a gate (phpstan missing
while phpcs runs) is a **PASS with a stated exclusion**, per the gate's own rules.

## Assigning a tier

`/drupal-tickets` proposes from the site contract's **Default tiers** table, which is written per
site because the judgement is per site. Rough shape:

- **`unit`** — PHP behind a real Drupal seam: a service, a plugin, an event subscriber, a form
  class, a queue worker. If the work has no such seam, it is not a `unit` ticket.
- **`config`** — anything that moves through the admin UI and lands in exported config. The
  ticket must enumerate its expected objects, and that list is not optional.
- **`visual`** — theme, Twig, Neo components, SCSS. Anything whose correctness is a matter of
  what it looks like.
- **`lint`** — everything else, and the honest answer whenever the tiers above would be
  ceremony: documentation, `.info.yml` edits, composer metadata.

A ticket may always declare a **higher** tier than its default. It may not declare one the site
cannot run.
