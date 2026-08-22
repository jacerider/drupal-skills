---
name: drupal-setup
description: "Once per site: inspect a Drupal site, write its .claude/drupal.md contract, and print the resolved phase pipeline. Use when configuring a site for the /drupal-* pipeline, or re-run it to check a configured site for drift."
disable-model-invocation: true
---

# /drupal-setup

Produce the site contract. Inspect the site rather than interviewing about it; ask only where
the evidence is genuinely ambiguous. The output format is defined in
[SITE-CONTRACT.md](SITE-CONTRACT.md) and demonstrated by the three worked examples beside it —
read the format doc before writing anything.

The shape is ported from HCF's `project-setup` (detect, confirm, write) and `project-update`
(re-run reports drift, never silently overwrites).

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Step 0: Find the site root, or refuse

The site root is the nearest ancestor of the working directory holding **both** a
`composer.json` that requires `drupal/core`, `drupal/core-recommended` or
`drupal/core-composer-scaffold`, **and** a `.ddev/config.yaml`.

```bash
python3 - <<'PY'
import json, pathlib
d = pathlib.Path.cwd()
while d != d.parent:
    c, ddev = d / 'composer.json', d / '.ddev' / 'config.yaml'
    if c.is_file() and ddev.is_file():
        req = json.loads(c.read_text()).get('require', {})
        if any(k.startswith('drupal/core') for k in req):
            print(d); break
    d = d.parent
else:
    print('NOT_A_DRUPAL_SITE')
PY
```

On `NOT_A_DRUPAL_SITE`, **refuse and say why**: name the two things that were looked for and
where the walk started. This pipeline snapshots databases and commits to package checkouts;
pointing it at the wrong directory must fail at the first step, not the last. Do not offer to
scaffold anything — a missing `.ddev/` means this is not a site this pipeline can run against
yet, and DDEV setup is not this skill's job.

Everything below runs from the site root. `$SITE` refers to it.

## Step 1: Three states for an existing contract

Check `$SITE/.claude/drupal.md`. Handle three states distinctly — conflating them is the
mistake HCF's fingerprint table exists to warn against:

| State | Action |
|---|---|
| **Absent** | Fresh setup. Continue to Step 2, and write the contract at Step 4. |
| **Present, in contract format** (starts `# Site contract:` and carries the required headings) | **Drift mode.** Run the same detection, but *report differences* instead of writing — see Step 6. Never silently overwrite. |
| **Present, not in contract format** | **Halt.** Somebody put a different `drupal.md` there. Say what was found, and that setup will not overwrite a file it does not recognise. The user deletes or moves it; this skill never does. |

## Step 2: Detect — evidence, not intent

The rule that governs every row: **a config file is intent; a tool on disk is evidence; a gate
is `Available: yes` only when both exist.** The live counterexample is `jost`, which carries a
complete `grumphp.yml` naming a coding standard — and no `vendor/bin/grumphp`, and no such
standard on disk. Detection that reads the YAML and stops reports a gate that does not exist.

Collect everything before judging anything. Independent probes run in one Bash call.

### Site

| Field | Evidence |
|---|---|
| DDEV project, docroot | `name:` and `docroot:` in `.ddev/config.yaml` |
| Base URL | `https://{name}.ddev.site` |
| Drupal major | `grep -m1 "const VERSION" {docroot}/core/lib/Drupal.php` |
| Hosting | `pantheon.yml` or `pantheon.upstream.yml` present → Pantheon; else self-hosted. Note CI config (`.gitlab-ci.yml`, `DEPLOY.md`) if present. |

### Gates

| Gate | `yes` requires **all** of | Command to record |
|---|---|---|
| phpcs | `vendor/bin/phpcs` · a resolvable standard (see below) | grumphp-owned or bare, per below |
| phpstan | `vendor/bin/phpstan` · `phpstan.neon` at the root | `ddev exec vendor/bin/phpstan analyse --configuration=phpstan.neon {files}` |
| phpunit | `phpunit.xml` at the site root | `ddev phpunit {path}` |
| build | `package.json` whose `start` script runs `neo_build`'s CLI | `ddev npm run deploy` |
| browser | DDEV present (already true by Step 0) | Chrome DevTools against the base URL, `ddev drush uli` for auth |

**phpcs ownership.** If `vendor/bin/grumphp` exists *and* `grumphp.yml` exists *and* the
standard path its `phpcs.standard` names exists on disk, the gate is GrumPHP-owned:
`ddev exec vendor/bin/grumphp run --tasks=phpcs`, and record its `git_blacklist` and any
`stylelint` task as extra gate rows. If any of the three is missing, GrumPHP does not own the
gate no matter what YAML says — fall back to bare phpcs, which is `yes` only if
`vendor/drupal/coder` exists (it registers `Drupal`/`DrupalPractice`); record what the leftover
`grumphp.yml` is, in the contract's prose, so the next reader does not re-detect the mirage.

**phpstan coverage.** Read `phpstan.neon`'s `paths:` and compare against
`{docroot}/modules/custom/*`. Custom modules outside the list are analysed as nothing; name
them in the gate's prose, because a clean pass there is a pass over zero files.

**An absent gate is a complete answer.** Write `Available: no` with the evidence ("no
`phpunit.xml` at the site root") and what a ticket wanting it should do instead. Never scaffold
the missing tool — that is real work belonging to its own plan.

### Config

- Sync directory: `grep -rn "config_sync_directory" {docroot}/sites/default/settings*.php` —
  record the value *and which file derives it* (Pantheon sites derive it conditionally in
  `settings.pantheon.php`; self-hosted sites set it outright).
- Splits: for each `config/config_split.config_split.*.yml`, read `id`, `folder`, `status`,
  `module`. Check `settings.local.php` for a `config_split.…status` override — a split disabled
  in `config/` and forced on locally is the classic dev split.
- **Never write:** every split folder goes on the list, each with its reason drawn from the
  module list it carries. A run never writes any split folder; the contract says so per folder
  so no reader has to derive it.

### Repositories

For each `{docroot}/modules/contrib/*/` and `{docroot}/themes/contrib/*/` containing `.git`:

```bash
git -C "$dir" symbolic-ref -q --short HEAD || echo DETACHED
```

Cross-reference against the `jacerider/*` names in `composer.json`. Then:

- **`jacerider/*`, on a branch** → `May commit: yes`, with the branch.
- **`jacerider/*`, detached** → `May commit: no — detached HEAD; pkg work {name}`. Composer
  installs at the released tag; a commit there is stranded on no branch. Listed, not hidden —
  a hidden ineligible package looks like a package that does not exist.
- **A git checkout that is not `jacerider/*`** (a drupal.org `*-dev` pin) →
  `May commit: no — not a jacerider package`. A checkout is necessary for eligibility, never
  sufficient.
- **No `.git`** → not listed. A dist install is not a repository. A site where nothing survives
  this filter gets a one-row table — the site repo — and that is a valid contract (`rhls`).

The site repo itself is always row one, branch from `git branch --show-current`.

### Default tiers

Derived from the gates: `unit` appears in the table only if phpunit is `yes`; `visual` only if
build is `yes`; the row for work whose tier is unavailable routes to `lint` with the reason
inline (see the `rhls` example's first row). `config` and `lint` always exist.

### Safety

Snapshot/restore are always `ddev snapshot --name=…` / `ddev snapshot restore --name=…`. Dev
mode: check whether `_neo.lock` exists *right now* and say so; record the exit commands. Hooks:
`test -f .git/hooks/pre-commit` at the site root, and at one eligible package for the `pkg`
hook.

## Step 3: Confident vs. ambiguous

State what was found and move on — setup is not another interview. Ask **only** when the
evidence genuinely underdetermines the answer:

- A config file whose tool is missing (the `jost` case): the *availability* answer is clear
  (`no` / bare fallback), but ask whether the file is vestigial or aspirational before writing
  its story into the prose.
- Two candidate sync directories that both exist and are both referenced.
- A `jacerider/*` package on an unexpected branch (neither `develop` nor detached).
- A split whose `status` and local override disagree with the pattern above.

Ask ambiguities through the **AskUserQuestion tool**, one question per ambiguity, the
likelier reading first and labelled "(Recommended)" — not as prose the user must answer by
essay. Everything else: one summary block of what detection concluded, then proceed.
Findings the user did not confirm are still findings — they came from the site, not from a
guess.

## Step 4: Write the contract

Write `$SITE/.claude/drupal.md` following [SITE-CONTRACT.md](SITE-CONTRACT.md) exactly: every
heading, in order, `None.` for empty sections, prose lines under every gate row. Date it and
mark it written by `/drupal-setup`. The worked examples are the bar for specificity — a
contract whose prose could describe any site is a template, not a contract.

Put anything that surprised detection into **Notes**: the vestigial `grumphp.yml`, the custom
modules outside `phpstan.neon`, a split with an odd module list. Notes is the section drift
mode never machine-edits, so nuance recorded there survives every re-run.

## Step 5: Print the resolved pipeline

```bash
"{skill-base-dir}/../drupal-run/discover-phases.sh"
```

Run it with **no** `--phase` and print the output verbatim: all five phases, explicit
`(empty — …)` markers included. This is the one context where empty phases are *supposed* to be
visible — the first thing a user sees after setup is exactly what will fire during a run, and
an empty `verify` here means the pipeline install is broken and now is the moment to know.

On a non-zero exit, surface stderr verbatim and say plainly: the contract was written, the
pipeline did not resolve, and a run must not start until it does.

## Step 6: Drift mode (the re-run)

When Step 1 found a contract in format, do not write. Run Steps 2–3 fresh, then diff detection
against the recorded contract, section by section:

```
Gates
  ✓ phpcs        unchanged
  ≠ phpunit      contract: yes (ddev phpunit) · detected: no phpunit.xml on disk
Repositories
  ≠ neo_icon     contract: develop, may commit · detected: DETACHED
  + neo_swiper   detected checkout on develop, not in the contract
  − neo_animate  in the contract, no longer a checkout on disk
```

Then stop and ask, difference by difference — through the **AskUserQuestion tool**, one
question per difference, with "the site changed: update the contract" and "the contract is
deliberate: keep it" as the options and the likelier one recommended. **Detection is not
presumed right.** The contract
is hand-editable precisely because detection has known blind spots, so a contradiction has two
readings: the site changed (update the contract), or the contract already corrects naive
detection (keep it — the `jost` grumphp prose is exactly such a correction). Apply only the
confirmed updates, touch only the sections they live in, and never touch **Notes**.

**New and re-detached packages are the expected drift, not an anomaly.** A growing site adds
`jacerider/*` packages over time, and every `composer update` re-detaches the ones it
touched — so the common re-run is: `composer require`/`update`, `pkg setup --apply`, then
this skill, confirm the `+` and `≠` repository rows, done. Only the mechanical columns
update; a row's hand-written `May commit` policy and reason carry over unless the user says
otherwise.

If nothing differs, say so in one line and print the resolved pipeline (Step 5) anyway — that
is the cheap half of the re-run and the half most likely to have changed underneath.

## Done when

- `$SITE/.claude/drupal.md` exists, in format, matching the site as inspected — or, in drift
  mode, every difference has been shown and resolved the way the user chose.
- The resolved pipeline for all five phases has been printed.
- Every ambiguity was either confirmed by the user or recorded in Notes as an open question.
