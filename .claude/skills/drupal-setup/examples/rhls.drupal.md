# Site contract: rhls

Red Hawk Land Services. Drupal 11 with Commerce, on the Neo stack, deployed to Pantheon.
Read this one first when the question is **"what does an absent gate look like?"** — `rhls`
has no PHPUnit configuration at all, so the `unit` tier is simply unavailable here, and that
is a fact about the site rather than a problem to fix mid-run.

**Contract written:** 2026-08-21 by `/drupal-setup`
**Site root:** `/Users/jacerider/Sites/augustAsh/rhls`

## Site

- **DDEV project:** `rhls`
- **Base URL:** https://rhls.ddev.site
- **Docroot:** `web`
- **Drupal:** 11
- **Hosting:** Pantheon (`pantheon.yml`, `upstream-configuration/`)

## Gates

| Gate | Available | Command |
|---|---|---|
| phpcs | yes | `ddev exec vendor/bin/grumphp run --tasks=phpcs` |
| phpstan | yes | `ddev exec vendor/bin/grumphp run --tasks=phpstan` |
| phpunit | **no** | — |
| build | yes | `ddev npm run deploy` |
| browser | yes | Chrome DevTools against https://rhls.ddev.site, logged in via `ddev drush uli` |
| stylelint | yes | `ddev exec vendor/bin/grumphp run --tasks=stylelint` |

**phpcs:** **GrumPHP owns this gate**, and here it genuinely runs — `vendor/bin/grumphp` and
`jacerider/grumphp-drupal` are both installed. The standard is
`vendor/jacerider/grumphp-drupal/src/CodingStandards/Drupal`, **not** bare
`Drupal,DrupalPractice`, so a finding here will not always match what a hand-run `phpcs`
reports on another site. Going through GrumPHP rather than around it also picks up its
`git_blacklist` task, which rejects `die(`, `exit(`, `ksm(`, `kint(`, `phpinfo(`, `print_r(`
and `var_dump(` in `web/modules/**` and `web/themes/**`, excluding `contrib`.

GrumPHP scopes itself to staged files. The `lint` tier wants changed files, so stage the
ticket's changes before running it — which is where they are headed anyway.

**phpstan:** through GrumPHP as well, level 1. `phpstan.neon` at the root is Neo-generated and
lists the Neo packages plus `web/themes/back`; the custom modules (`rhls`, `rhls_commerce`,
`rhls_project`, `rhls_sync`, `commerce_ajax`, `search_api_block`) are **not** in its `paths:`,
so PHP work there is covered by phpcs only.

**phpunit: absent.** There is no `phpunit.xml` at the site root and no test suite. This is not
a gap to close mid-run:

- A ticket must not be assigned the `unit` tier on this site. `/drupal-tickets` reads this
  row and routes PHP work to `lint` instead — see Default tiers below.
- If a ticket arrives already carrying `tier: unit`, pre-flight **fails it before the run
  starts**, naming this row. It does not silently downgrade the ticket: the tier was somebody's
  judgement that this work needs a test, and quietly dropping to `lint` would land untested
  code under a passing report.
- Making `unit` available is real work — a root `phpunit.xml`, a `SIMPLETEST_DB`, a `tests/`
  tree — and it is a plan of its own, not a step inside somebody else's.

**build:** `ddev npm run deploy` → `npm start -all`. Note this site's `package.json` has no
`build:front` / `build:back` scripts, so there is no per-theme build to fall back on.

**stylelint:** a fifth gate, outside the four tiers. It is not part of the ladder and no tier
implies it; it runs because a file declares `phase: verify`. Recorded here so a reader knows
it is part of this site's definition of done.

## Config

- **Sync directory:** `config/` at the site root. Derived in `settings.pantheon.php`, which
  sets `../config` when `DOCROOT` is set — the DDEV case.
- **Export command:** `ddev drush cex -y`
- **Import command:** `ddev drush cim -y`

| Split | Folder | Status | A run may write it |
|---|---|---|---|
| `dev` | `config-dev/` | disabled in `config/`, enabled locally | **no** — local-only modules |

**Never write:** `config-dev/`. The `dev` split carries `config_inspector`, `devel`,
`stage_file_proxy` and `views_ui`.

Commerce config is the live hazard on this site. Payment gateways, stores, order types and
tax rates all live in `config/` and several of them hold environment-specific values. A
`config` ticket touching Commerce must enumerate its objects narrowly and expect the scope
check to catch anything else that moved.

## Repositories

**The rule:** the site repo, plus any `web/modules/contrib/*` or `web/themes/contrib/*` git
checkout whose remote is `github.com/jacerider/*`, may take commits. Nothing else.

On this site the rule resolves to **one repository — the site itself**. Every `jacerider/*`
package is installed from `dist`, so none is a git checkout and none can receive a commit.
The commit fan-out still runs; it just fans out to one repository.

Three contrib modules **are** git checkouts — `office_hours`, `views_bulk_operations` and
`webform` — because they are pinned to dev constraints. None has a `jacerider/*` remote, so
none passes the rule: a git checkout is necessary for eligibility, not sufficient. Changes
to them belong upstream, as drupal.org patches.

A ticket on this site that declares a package repository as its target is wrong and pre-flight
rejects it. If work genuinely needs to change a Neo package, do it in a site that has that
package checked out from source (`wps`, `jost`), release it, then `pkg update` here.

## Default tiers

| Kind of work | Tier |
|---|---|
| PHP with a real seam — services, plugins, event subscribers | **lint** (no `unit` on this site) |
| Site-building — views, field and form displays, blocks, menus, Commerce config | config |
| Theme, Twig, Neo components, SCSS | visual |
| Everything else | lint |

The first row is where an absent gate becomes visible in day-to-day use. On `wps` that row
reads `unit`; here the tier does not exist, so the default is the floor. A ticket author who
believes a particular piece of PHP genuinely needs a test should say so and stop — the answer
is to give this site a test suite, not to raise one ticket's tier past what the site can run.

## Safety

- **Snapshot:** `ddev snapshot --name={plan}-{timestamp}` — **database only**. On a Commerce
  site this leg matters more than usual: orders, carts and payment records live in the
  database and in nothing else a run touches.
- **Restore:** `ddev snapshot restore --name={name}`
- **Dev mode:** `_neo.lock` at the site root. Exit with `ddev npm run deploy` or
  `ddev drush neo-dev-disable`.
- **Pre-commit hooks:** the site repo has none of its own, and there are no package repos, so
  **nothing intercepts a commit on this site**. GrumPHP's `git_blacklist` runs only because
  the `lint` gate invokes it explicitly. On `wps` and `jost` the package hook is a backstop;
  here the gates are the only line.

## Notes

Absent gates are not a lesser configuration. `rhls` runs a stricter phpcs than `wps` does, and
adds stylelint, which `wps` has no equivalent of. The tiers a site can run and the standard it
holds code to are independent.
