# The verification ladder

Four tiers. Every ticket declares exactly one, and the executor enforces whatever that tier
requires. This is the load-bearing difference from both source repos, which each gate work on a
passing test and have no path for work that has no seam.

TDD can gate maybe 40% of Drupal work. The rest — views, field and form displays, block layout,
menus, recipes, Twig, Neo components — has no unit-testable seam, and pretending otherwise
produces either a fake test or an ungated commit.

## The ladder

**Cumulative.** `lint` is the floor under all of them.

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

### Skip versus fail

The difference is whether the site can run the gate at all, and it is decided by the contract,
never by probing:

- **The tool is absent** (`rhls` has no `phpunit.xml`; a site with no build step) → **SKIP**,
  with the contract's reason.
- **The tool is present and the ticket did not meet it** → **FAIL**.
- **The ticket declares a tier this site cannot run** → **FAIL**, and it should never have got
  this far: pre-flight verifies every gate the plan's tiers require before the run starts.

`unit` is the one exception to skipping, and the reason is worth keeping: silently downgrading a
`unit` ticket to `lint` lands untested code under a passing report, and the tier was somebody's
judgement that this particular work needs a test. A site with no test suite gets that judgement
routed away at planning time by the contract's default-tier table, not absorbed at verify time.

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
