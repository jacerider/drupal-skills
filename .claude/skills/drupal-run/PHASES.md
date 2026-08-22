# Pipeline phases

The authoritative reference for how a site adds its own steps to a run. The pipeline uses
**convention over configuration**: instead of a central registry, each step declares its own
membership in its own frontmatter. No core skill holds a list of site steps, and adding one
never means editing a global skill.

Ported from HCF's `HOOKS.md`. Where this file departs from it, the departure is marked and
reasoned.

## The five phases

There are exactly **five**. A phase is a named moment in a run at which enrolled steps fire.

| Phase | Fires |
|---|---|
| `pre-run` | Once, after pre-flight succeeds and before the first ticket |
| `pre-ticket` | Before each ticket's implementation begins |
| `verify` | After each ticket's implementation, to decide whether it passed |
| `pre-commit` | After `verify` passes, before that ticket's commits |
| `post-run` | Once, after the last ticket, before the report is written |

### Why five and not HCF's eight

HCF has `pre-batch` and `post-batch`, which fire around each batch of parallel workers. This
pipeline runs **serially** by default, so a batch is a single ticket and those two phases would
be `pre-ticket` and `verify` wearing different names. An API with a hook that can never fire
misleads whoever reads it next, so they are gone rather than aliased.

HCF's `pre-plan` and `post-plan` are gone too: planning happens in `/drupal-spec` and
`/drupal-tickets`, which are interactive and human-driven. A phase exists to let a site
customise **unattended** execution.

`post-implementation` and `pre-commit` collapse into one. HCF separates them because it
commits once at the end of a whole plan; this pipeline commits once per ticket per repository,
so "after the work" and "before the commit" are the same instant.

## Frontmatter schema

A step enrolls itself by adding these keys to its own YAML frontmatter, alongside whatever
else it already declares.

```yaml
---
name: neo-component-check
description: "..."
# --- phase enrollment ---
phase: verify   # runs after every ticket
order: 100      # integer; lower runs first; default 100
tier: always    # which verification tier this belongs to; default always
---
```

| Key | Type | Default | Meaning |
|---|---|---|---|
| `phase` | string | (none) | The phase that enrolls this step. One of the five above. |
| `order` | integer | `100` | Run order within a phase. Lower first. Equal values tie-break on `name`. |
| `tier` | enum | `always` | `lint` · `unit` · `config` · `visual` · `always`. Only meaningful at `verify`. |
| `name` | string | (derived) | The identity used for override and for the resolved listing. |

`name` falls back to the filename without `.md`, except for a `SKILL.md`, where it falls back
to the **containing directory**. A declared `name` always wins, so a skill can be renamed
without moving it.

### The `tier` key

This replaces HCF's `mode` (`single`/`batch`), which described how to spawn parallel workers —
a concept this pipeline does not have.

`tier` is what lets the executor map a ticket's declared tier onto gates without any core skill
holding a list of gate names. A ticket declaring `tier: config` runs every `verify` step whose
tier is `lint`, `config`, or `always`, because the tiers are cumulative and `lint` is the floor
under all of them.

`always` is the default because it is the right answer for a site's own step: a check a site
wants on its work is a check it wants on every ticket, not on one tier's worth.

Outside `verify`, `tier` is inert. It is not an error to declare one — a step may legitimately
move between phases — but it decides nothing at `pre-run` or `post-run`.

### The enrollment rule

**If a step declares a `phase`, it runs.** There is no conditional evaluation, and there is
deliberately no `requires:` or `condition:` key — a declared phase is an unconditional
enrollment. To stop a step from running, remove its `phase` key or override it; do not go
hunting for a condition to toggle.

A step with **no** `phase` key is simply not enrolled. That is the normal state of almost every
skill on a site.

A `# phase:` that is commented out is **not** enrollment. Parsing is anchored at start-of-line
inside the first `---` block, which is what lets a gate ship dormant.

## Sources and precedence

Three sources, scanned lowest-precedence first. A later source **overrides** an earlier one of
the same `name`, entirely — there is no field-level merge.

| Precedence | Source | Origin | Kind |
|---|---|---|---|
| 1 | `<drupal-run>/gates/*.md` | `pipeline` | `gate` |
| 2 | `~/.claude/agents/*.md` | `global` | `agent` |
| 2 | `~/.claude/skills/*/SKILL.md` | `global` | `skill` |
| 3 | `<site>/.claude/agents/*.md` | `site` | `agent` |
| 3 | `<site>/.claude/skills/*/SKILL.md` | `site` | `skill` |

Top-level only, never recursive, `.md` only. Skills are read exactly one directory down,
because that is how Claude Code lays a skill out.

**A site file beats a global file beats a bundled gate.** That is the whole mechanism by which
a site replaces a gate: drop a file in `<site>/.claude/agents/` carrying the gate's `name` and
your own instructions.

> **Departure from HCF.** HCF treats `$HOME` as a hard boundary so that `~/.claude` is never
> mistaken for a project. That still holds for *site* resolution here, but `~/.claude` is
> additionally scanned as its own **global** source, because global is where these skills are
> promoted to (see the `/drupal-setup` promotion notes). The two are compared physically, so a
> site whose root is `$HOME` cannot enroll the same file twice under two origins.

## Discovery routine

Phase resolution is performed by **`discover-phases.sh`**, which sits beside this file. Callers
run it and read its output. **Never enumerate step files by hand, and never write a glob loop
to do it** — that is the failure this script exists to eliminate. In HCF the routine was prose,
every session improvised its own bash, one of those scripts had a syntax error, the partial
output was consumed as a complete enumeration, and every hook silently resolved empty
(<https://github.com/markshust/hcf/issues/4>).

Let `PHASE` be the phase being run:

```bash
"{skill-base-dir}/discover-phases.sh" --phase=<PHASE> --expect="$RUN_FINGERPRINT"
```

`{skill-base-dir}` is the **`Base directory for this skill`** value stated when the skill
loads. It is given verbatim, so no path inference is involved.

Then, by result:

| Exit | stdout | Meaning | What the caller does |
|---|---|---|---|
| `0` | non-empty | Steps are enrolled | **Print the output verbatim** — it is the auditable resolved order — then run each step in the order listed |
| `0` | **empty** | Empty phase | [Empty-phase fast path](#empty-phase-fast-path) — return silently |
| `1` | — | Runtime error: the gates dir or the site root is unresolvable | **Stop.** Surface stderr verbatim |
| `2` | — | Bad arguments, including a malformed `--expect` | **Stop.** Surface stderr verbatim |
| `3` | — | A step file declares an invalid `phase`, `order` or `tier` | **Stop.** Surface stderr verbatim; it names the file and the fix |
| `4` | — | Enrollment changed mid-run ([drift](#drift-detection)) | **Halt the run.** Surface stderr verbatim |

**Only exit 0 with empty stdout is an empty phase.** Any non-zero exit is an error to report
loudly, never a phase to skip silently. Conflating the two is what made HCF's original bug
invisible for so long.

**If the script is missing or not executable, that is a hard failure.** Say so and stop. There
is no prose fallback: reconstructing the routine by hand is exactly what this design ends.

### Running a resolved step

The `kind` column says how:

| Kind | How it runs |
|---|---|
| `gate` | Read the file and follow it. It is instructions, not an agent. |
| `agent` | Spawn it as a subagent, passing the ticket and the site contract. |
| `skill` | Invoke it as a skill by `name`. |

The `path` column is absolute and is what makes `gate` runnable without any lookup.

### Empty-phase fast path

A phase is **empty** when the script exits **0** with **empty stdout**. A non-zero exit is not
an empty phase.

When a phase is empty:

- **Return immediately.**
- Perform **no logging and no narration.** This means more than suppressing the resolved-order
  line: do not name the phase, do not say it is empty or being skipped, do not explain *why* it
  is empty, and do not say the discovery script returned no steps. The entire routine for an
  empty phase is silent and internal.
- Do **no work** — no staging, no diffing, no subagent spawns.

A filtered query on an empty phase prints zero bytes precisely so there is nothing to echo. The
common failure is thinking out loud: narrating that no step declared this phase is the same
narration wearing a different hat.

The script itself is louder than its callers on purpose. Run with **no** `--phase`, it prints
an explicit `(empty — …)` marker for every unenrolled phase, because that mode exists for a
human debugging by hand. The silence rule governs what skills emit, not what the script will
tell you when you ask it directly. That unfiltered view is the fastest answer to "why didn't my
step fire?".

### Sort and tie-break

Fully deterministic, because a pipeline that resolves differently on different runs cannot be
reasoned about:

1. By `order`, ascending. A missing `order` is `100`.
2. For equal `order`, by `name`, **case-insensitive**, ascending — `Apple` before `banana`.

`LC_ALL=C` is set on every sort, or the tie-break differs between a macOS `en_US.UTF-8` box and
a Linux `C` one.

### Validation is fatal and global

An invalid `phase`, `order` or `tier` **aborts with exit 3**, naming every offending file and
the fix. Validation is global: a bad value in a `post-run` step aborts a `pre-run` query, so the
problem surfaces at the earliest possible moment rather than six tickets into an overnight run.

> **Departure from HCF.** HCF treats a non-numeric `order` as a warning and falls back to
> `100`. Here it is fatal. HCF's leniency is right for an interactive tool; this pipeline runs
> unattended, and a step silently moving to the end of its phase is a different pipeline than
> the one the plan was reviewed against. A typo should stop the run, not reorder it.

A **duplicate `name` within one source** is milder: it warns and resolves last-wins. Across
sources it is not a duplicate at all — it is the override mechanism.

## Drift detection

Enrollment must not change partway through a run, or the back half executes a different
pipeline than the plan was built against.

`--fingerprint` prints a stable digest of the fully-resolved enrollment across **all five
phases**:

```
drupal-phases-fingerprint-v1 <64-hex>
```

Pre-flight writes this to `docs/plans/<plan>/.phase-fingerprint`, and every phase call during
the run passes it back as `--expect=<value>`. If enrollment changed, the script exits **4**,
names what changed, and the run halts.

The digest covers each step's `origin`, `name`, `phase`, `order`, `tier` and `kind` — never
paths, mtimes or sizes, so it is stable across machines. Including `origin` matters: without
it, shadowing a bundled gate with a site file carrying identical enrollment keys but entirely
different instructions would be a silent gate swap.

**Step body content is deliberately not hashed.** Editing a gate's prose or its description is
not drift. Hashing bodies would fire on every typo fix and make the mechanism unusable. Drift
answers "did the pipeline change?", not "did this file change?".

**Never reconstruct, abbreviate, or recall a fingerprint from memory.** It is only ever produced
by running the script, and written by redirecting a fresh invocation. A hallucinated digest
fails every subsequent phase call with bogus drift and bricks the run.

**A botched write is not drift.** An empty, truncated or malformed `--expect` value exits **2**,
not 4, because halting a run with a drift message that names a change which never happened
sends whoever reads the report in the morning to entirely the wrong place.

**Self-inflicted drift.** A plan whose own subject matter is step files will legitimately change
enrollment mid-run and halt itself. That is correct but surprising; the escape hatch is to
delete `.phase-fingerprint` and re-run to re-baseline, which the exit-4 message says.

## Debugging

```bash
# What is enrolled everywhere, with explicit empty markers.
.claude/skills/drupal-run/discover-phases.sh

# One phase, machine-readable.
.claude/skills/drupal-run/discover-phases.sh --phase=verify --json
```

The unfiltered view is the first thing to run whenever a step does not fire. If the step is not
listed, the reason is in its frontmatter; if it is listed, the reason is in the caller.
