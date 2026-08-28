# The site contract — `.claude/drupal.md`

One committed file per site, telling a global skill set how **this** site works. Every
`/drupal-*` skill reads it; none of them ask the questions it answers. It is written by
`/drupal-setup` and hand-edited freely afterwards.

**Location is fixed:** `<site root>/.claude/drupal.md`. Not configurable, so no skill has to
resolve it, and no two skills can resolve it differently. Plans are fixed the same way, at
`<site root>/docs/plans/<plan>/`.

**Markdown, not JSON.** Half of what a run needs to know is nuance a schema cannot hold: *why*
a split is off-limits, *which* packages are safe to commit to today, what "the browser check"
means on a site with no login. The file is read by an agent and edited by a human, and both
are better served by prose than by a validator.

Missing is meaningful. A gate this site does not have is written down as **absent, with a
reason** — never omitted. An omitted row reads as "nobody got round to it"; `Available: no`
reads as a decision, and it is the difference between a gate being skipped and a run halting
because it cannot tell.

---

## Template

Every heading below is required and appears in this order. A section with nothing to say
carries `None.` rather than being deleted — a reader must be able to tell "no splits" from
"splits not investigated".

````markdown
# Site contract: {site name}

{One or two sentences: what this site is, who it is for, where it deploys.}

**Contract written:** {YYYY-MM-DD} by `/drupal-setup`
**Site root:** {absolute path}

## Site

- **DDEV project:** {name from .ddev/config.yaml}
- **Base URL:** {https://{project}.ddev.site}
- **Docroot:** {web}
- **Drupal:** {major version}
- **Hosting:** {Pantheon | self-hosted | other — this decides how config sync resolves}

## Gates

| Gate | Available | Command |
|---|---|---|
| phpcs | yes/no | `{command}` |
| phpstan | yes/no | `{command}` |
| phpunit | yes/no | `{command}` |
| build | yes/no | `{command}` |
| browser | yes/no | `{how a page is opened and checked}` |

{One `**{gate}:**` line per gate, stating what it actually runs and any nuance —
which standard, which config file, what a file argument looks like. A gate marked
`no` states **why**, and what a ticket needing it should do instead.}

{Site-specific extra gates go here too, as their own rows. They are not part of the
four tiers; they run because a file declares `phase: verify`.}

## Config

- **Sync directory:** {path, and how Drupal derives it}
- **Export command:** {scoped export command}
- **Import command:** {command}

| Split | Folder | Status | A run may write it |
|---|---|---|---|
| {id} | {folder} | {enabled/disabled where} | **no** — {reason} |

**Never write:** {explicit list of directories a run must not touch, with the reason.}

## Repositories

The repositories a run may commit to. A run commits **inside** each one; it never stages
from the site root, because `web/modules/contrib/` is gitignored there.

| Repository | Path | Branch | May commit |
|---|---|---|---|
| {site} | `.` | {branch} | yes |
| {package} | `web/modules/contrib/{name}` | {branch} | yes / **no** — {reason} |

{How this list is kept current, and what to run when a package is not eligible.}

## Default tiers

The tier a ticket gets when its author does not say otherwise. `/drupal-tickets` proposes
from this table; a ticket may always declare a higher tier than its default.

| Kind of work | Tier |
|---|---|
| {PHP with a real seam — services, plugins, event subscribers} | unit |
| {site-building — views, displays, blocks, menus, recipes} | config |
| {theme, Twig, Neo components, SCSS} | visual |
| {everything else} | lint |

## Safety

- **Snapshot:** `{command}` — restores the database only.
- **Restore:** `{command}`
- **Dev mode:** {how to tell whether the site is in a build/dev mode, and the command
  that exits it. A run refuses to start while it is active.}
- **Pre-commit hooks:** {which repositories have one and what it refuses.}

## Notes

{Anything a run would get wrong without being told. Free prose, no schema.}
````

---

## Fields

### Site

| Field | Purpose |
|---|---|
| **DDEV project** | Names the container for every `ddev` command, and the snapshot namespace. Pre-flight fails loudly if it does not match the running project. |
| **Base URL** | Where the `visual` gate and the `config` tier's browser check point a browser. |
| **Docroot** | Where Drupal lives relative to the site root. Not always `web`. |
| **Drupal** | Major version. Decides which coding standard and which deprecation set apply. |
| **Hosting** | Pantheon derives `config_sync_directory` conditionally in `settings.pantheon.php`; a self-hosted site usually sets it outright. Recording the target saves every later skill from re-deriving it. |

### Gates

One row per gate, plus a prose line per gate underneath. The table answers *does this exist
and what do I run*; the prose answers *what does running it actually mean here*.

`Available` is the load-bearing column. **`no` is a valid, complete answer** — it is what
makes a site with no phpstan representable. A gate marked `no` must say why and what a ticket
that wanted it should do instead, because three consumers quote this row verbatim: planning
routes work away from the tier that needs it, pre-flight refuses a ticket that demands it
anyway, and a site-added verify step whose tool is missing skips with this row as its stated
reason.

The five named gates are the ones the four tiers need. `browser` is not a tool so much as a
capability — record how a page gets opened and whether a login is needed, because a run with
no way to reach an authenticated page cannot verify a `config` ticket's acceptance criteria.

Extra gates are welcome as extra rows. They are enrolled by a file declaring `phase: verify`,
not by appearing here; the row exists so a human reading the contract knows the gate is part
of this site's definition of done.

### Config

The dangerous section. The `config` tier runs an export and fails the ticket if anything
outside the ticket's declared objects moved, so it needs the export command, the sync
directory, and above all the list of things a run must never write.

**Never write** is not derived from the split table — it is stated outright. A split can be
disabled and still off-limits; a directory can be off-limits without being a split at all.
Stating it means a run never has to reason about which case it is in.

### Repositories

A run's working tree holds several git repositories: the site, plus every `jacerider/*`
package installed from source. Each gets its own commit. This table is the allow-list.

`May commit: no` needs a reason, and a package sitting at a detached HEAD is the usual one —
Composer installs at the released tag, and committing there strands the commit on no branch.
That package is excluded until somebody runs `pkg work <name>`.

**The table holds two different things, with different owners.** The *policy* — may a run
commit here, and why not — is the contract's alone; no tool can infer that
`views_ajax_history` will never be a target or that a package is deliberately held back. The
*mechanical columns* — checkout or not, which branch, detached — are a cache of what the
working tree answers live, and they go stale the moment Composer runs: `composer require`
adds a package this table has never heard of, `composer update` re-detaches ones it lists as
`develop`.

Three touchpoints keep the cache honest, and all three name the same remedy rather than
guessing:

1. **After any Composer change** — `pkg setup --apply`, then re-run `/drupal-setup`: drift
   mode reports the new, gone, and changed rows and updates the table on confirmation. This
   is the normal path for a growing site, not an exception.
2. **At planning** — `/drupal-tickets` treats an on-disk checkout missing from this table as
   a stale cache, not as forbidden work, and says to re-run setup.
3. **At pre-flight** — `/drupal-run` re-verifies every target live before branching and
   refuses on a mismatch, so a stale `develop` row can never start a run from a detached tag.

Nothing machine-edits this table silently. Drift mode shows the diff and asks — the policy
half is hand-written judgement, and a tool that "fixes" the table can erase it.

**Documentation follows the repository; work state stays in the site.** A package's glossary
(`CONTEXT.md`) and decisions (`docs/adr/`) live at the package root and travel with it to
every site — stable, curated, the class of file its README already is. The site's own domain
lives at the site root. What does *not* travel is work state: `docs/plans/` and
`docs/improvements/` are one site's ledger, and a package ships to every site that installs
it. The cross-site record of a package's work is its GitHub issues, labelled `improve`, kept
by `/drupal-improve`'s `issues.sh` from the local files. This table is the map for all of it;
nothing else lists the repositories. Rules: `/drupal-spec`'s `CONTEXT-FORMAT.md`.

### Default tiers

Tier assignment is a judgement call, and the judgement is site-specific — a site with no
custom PHP has no use for a `unit` default, and a site with no build step cannot default
anything to `visual`. The table is where that judgement lives, so `/drupal-tickets` proposes
from evidence rather than from a hunch.

The kinds of work are this site's kinds, in this site's words. Add rows freely.

### Safety

Everything pre-flight needs to make an overnight run recoverable, and everything it needs to
refuse to start.

**A snapshot restores the database only.** Not exported config, not built assets, not the git
state of the package checkouts. The line says so in the file, next to the command, because
that is the leg most easily forgotten at 2am.

**Dev mode** is a refusal condition, not information. Neo's DEV mode leaves a `_neo.lock`
file, the pre-commit hook refuses while it exists, and a run that discovers this at commit
time has already done a night's work it cannot land.

---

## Worked examples

Three real sites, deliberately chosen to differ. All three are Drupal 11 running Neo, which is
the point: the variation the format has to absorb is not the framework, it is the tooling
around it.

| | [`wps`](examples/wps.drupal.md) | [`jost`](examples/jost.drupal.md) | [`rhls`](examples/rhls.drupal.md) |
|---|---|---|---|
| Hosting | Pantheon | self-hosted, GitLab CI | Pantheon |
| phpcs / phpstan | bare binaries | bare binaries | **GrumPHP** |
| Extra gate | — | — | stylelint |
| `unit` tier | available | available | **absent** — no `phpunit.xml` |
| Package repositories | 24, all eligible | 23 checkouts, 18 eligible | **none** — site repo only |

Between them they exercise every field that can vary: two ways of invoking the same gate, a
gate this pipeline never defined, a tier that is simply unavailable, a repository table that
degenerates to one row, and two different derivations of the config sync directory.

Read them for the cases that are easy to get wrong:

- **`rhls`** answers "what does absent look like?". No `phpunit.xml`, so its `unit` row says
  `no` and its default-tier table routes PHP work to `lint`. A ticket arriving with
  `tier: unit` is rejected at pre-flight rather than silently downgraded. Nothing about any
  of that is an error state, and a run never stops to ask.
- **`jost`** answers "why not just detect it?". A `grumphp.yml` sits at its root configuring
  four tasks, and GrumPHP is not installed — no `vendor/bin/grumphp`, and the standard it
  names is not on disk. Detection reads the file and concludes a gate exists. The contract
  records that it does not, and why. On `rhls` the identical file backs a gate that genuinely
  runs.
- **`jost`** also answers "is a git checkout enough?". No: five of its packages are at a
  detached HEAD (`pkg work` fixes those), and one is `drupal/views_ajax_history`, a real git
  repository that will never be a commit target because it is not ours. Two different reasons
  for `May commit: no`, and neither substitutes for the other.
