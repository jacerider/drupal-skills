# Plan: neo-build-flat-declarations

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-22
**Source:** `docs/improvements/neo_build.md` candidate #9, "camelCase and nested selectors survived on
evidence, with nothing recording why" — the interview reversed the candidate: it proposed pinning
the machinery with tests, and the decision taken is to migrate its one consumer and delete it

## Objective

One way to write Tailwind data in an info file: flat declarations with kebab-case property names,
plus the `apply:` key. `neo_theme` — the only consumer of the camelCase converter and the nested-rule
recursion on any site — moves every info.yml `utilities:` block into an import entrypoint, so none of
its three themes declares Tailwind data any more. `neo_build` then refuses the removed forms at
`TailwindStylesheet::addRule()`, the one gate every rule passes through, and prepare rethrows the
refusal with the extension named, the selector, the key and the remedy. Once nothing can reach them,
`convertPropertyName()`, `processNestedProperties()`, `normalizeNestedSelector()` and the recursion in
`formatRule()` are deleted outright. A Composer conflict against `jacerider/neo_theme` below 1.1 stops
the incompatible pairing one step earlier still, and the rule's durable record goes where it travels:
the package README, the `neo-build` skill and the class docblock, rather than a `docs/` directory this
site gitignores.

## Run record

- **Snapshot:** neo-build-flat-declarations-20260822-2020
- **Branches:** feature/neo-build-flat-declarations in: wps (site) `.` (was master@ce64660f), neo_build
  `web/modules/contrib/neo_build` (was develop@7cbd40f), neo_theme `web/themes/contrib/neo_theme`
  (was develop@0df6b10)
- **Pre-existing site dirt (untouched by this run):** None.
- **Rollback:**
  ```bash
  ddev snapshot restore --name=neo-build-flat-declarations-20260822-2020
  git -C . checkout master && git -C . branch -D feature/neo-build-flat-declarations
  git -C web/modules/contrib/neo_build checkout develop && \
    git -C web/modules/contrib/neo_build branch -D feature/neo-build-flat-declarations
  git -C web/themes/contrib/neo_theme checkout develop && \
    git -C web/themes/contrib/neo_theme branch -D feature/neo-build-flat-declarations
  ddev drush cim -y          # config leg
  ddev npm run deploy        # assets leg
  ```
- **Commits:** (appended as the run makes them)
  - neo_theme `36563ea` ♻️ refactor(utilities): declare every Tailwind utility in CSS import
    entrypoints — ticket 01
  - wps (site) `e6a45914` 🔧 chore(build): rebuild theme assets after the neo_theme utility move —
    ticket 01
  - neo_build `9eb9218` ✨ feat(tailwind): refuse camelCase property names and array values in
    Tailwind data — ticket 02
  - neo_build `d178eb9` ✨ feat(prepare): name the extension whose Tailwind data is not flat —
    ticket 03
  - neo_build `31b492b` ♻️ refactor(tailwind): delete the camelCase and nested-rule machinery —
    ticket 04 (no site commit: the deploy changed nothing there)
  - neo_build `4c55f33` 📝 docs(tailwind): state the flat declaration rule and conflict with
    neo_theme below 1.1 — ticket 05
  - wps (site) `86fd7f9f` 📝 docs(skills): regenerate the neo-build skill copy from the module
    source — ticket 05

## Tickets

| # | Ticket | Blocked by | Target | Tier | Status |
|---|---|---|---|---|---|
| 01 | `neo_theme` declares every utility in CSS | — | neo_theme, wps (site) | visual | complete |
| 02 | The stylesheet refuses camelCase names and array values | 01 | neo_build | unit | complete |
| 03 | Prepare names the extension at fault | 02 | neo_build | unit | complete |
| 04 | Delete the conversion machinery | 02 | neo_build, wps (site) | unit | complete |
| 05 | The Composer conflict and the record that travels | 03, 04 | neo_build, wps (site) | lint | complete |

No ticket is isolated; everything runs serially. 03 and 04 are siblings on the graph and were
considered as a 2-wide frontier, then declined: both edit one shared checkout, 03 adds a fixture
module that a prepare run in 04 would discover, and 04 runs a full `ddev npm run deploy` — a
site-wide, database-touching operation that no other ticket may run beside.

## Dependency graph

```
01 ─► 02 ─┬─► 03 ─┐
          │       ├─► 05
          └─► 04 ─┘

Frontier at start: 01
```

Validated 2026-08-22, mechanically: acyclic, every blocker exists, frontier non-empty. 05's edges are
declared to 03 and 04 rather than to 02, which they cover transitively.

## Assumed decisions

`--auto` was passed, so every question this breakdown raised was taken at its recommendation rather
than asked. Each one, with the reason:

- **Where the preparer's check actually lives.** The spec says prepare "catches and rethrows with the
  extension named", but `addRule()` is called from `TailwindCssGenerator::generate()`, long after
  `Preparer::addExtension()` has returned and the extension went out of scope — a catch around the
  generator loop could name nothing. Taken: the rule becomes an assertion the stylesheet owns and
  `addRule()` calls; the preparer calls the same assertion per extension where it reads
  `getTailwindInfo()`, and catches and rethrows there. Two call sites, one rule.
- **The class docblock lands with the refusal (02), not with the documentation (05).** The docblock's
  "Basic usage" example teaches exactly the two forms 02 refuses. Updating it in the ticket that
  changes the behaviour costs nothing; leaving it for 05 leaves the class lying about itself for two
  tickets.
- **The Composer conflict lands with the documentation (05), not with the refusal (02).** The
  contract's Default tiers table puts composer metadata in `lint`, and the conflict's claim — that
  `neo_build` needs `neo_theme` 1.1 — is only true once the removal has landed.
- **The whole `neo_theme` migration is one ticket, not one per theme.** Twenty-two utilities across
  three info files is mechanically large but repetitive, and it has a single proof: both scopes'
  compiled `dist/` compared before and after, with one visual pass. Splitting it would rebuild and
  re-compare the back scope twice for nothing, because `neo_base` is in both scopes.
- **04 declares `wps (site)` as a target although it expects to change nothing there.** Its
  verification deploy could stamp `config/neo_build.info.yml` or rewrite a tracked build output. A
  target is permission, not obligation; a run that finds an unexpected rewrite it may not commit
  would stall.
- **No ticket takes the `config` tier.** The spec states the migration has no config object to
  enumerate, and a build's version stamp is not site-building.

## Notes for the run

- **Order is load-bearing at exactly one place: 01 before 02.** `neo_base` declares thirteen
  camelCase properties and five nested selectors today. The moment the refusal in 02 lands, every
  prepare on this site throws until 01 has moved them. Nothing else in the sequence is reversible
  either, but this is the one that takes the site's build down.
- **Nothing else on this site declares the removed forms — verified.** Across every `*.info.yml` in
  `web/`, the only `neo:` blocks carrying `utilities:` are the three in `neo_theme`. The two build
  event subscribers that add rules — `neo_icon` (`addTailwindUtility`) and `neo_color`
  (`addTailwindComponents`) — pass kebab-case, `--`-prefixed and `-webkit-`-prefixed names only, and
  no array values. Both survive the refusal untouched.
- **The back scope's `.card` is the one place the move changes semantics.** `neo_base` and `neo_back`
  both declare `.card`. Today the collection's `NestedArray::mergeDeep` collapses them into a single
  `@utility card` carrying `neo_back`'s `apply` in the back scope. After the move there are two
  `@utility card` blocks in two imported files, and the generated stylesheet imports
  `neo_base/src/css/_utilities.css` before `neo_back/src/css/_utilities.css`, so `neo_back`'s
  definition is inlined second. That is the intended outcome, and the back scope's `dist/`
  comparison in 01 is what proves it: a card that lost its border, background or shadow on an admin
  page is what a wrong answer looks like.
- **No utility name collides.** None of the eighteen `neo_base` names or the two `neo_back` names is
  already declared as an `@utility` in the file it moves into. `form-item-border-radius` sits beside
  the existing functional `@utility form-item-border-*`, which is not new — the generated stylesheet
  already puts both in one file today, so the move introduces no ambiguity that was not there.
- **The generated stylesheet is expected to change in 01; `dist/` is not.** `tailwind.neo.css` lives
  at `web/themes/{front,back}/src/css/` in the **site** repository and is rewritten by every prepare.
  The moved text arrives through the trailing `@import` block instead of the top-level rules section,
  so that artifact necessarily differs. The gate moves down a level: byte-identical `dist/` passes; a
  `dist/` diff that is only rule position passes on a rule-by-rule review, with the visual pass
  deciding; anything else fails.
- **`neo_build` is on `develop` with 40 unpushed commits.** Its `develop` carries the merged
  tailwind-stylesheet, exit-codes, scope-constant, preparer and hidden-state work. `neo_theme` is on
  `develop`, clean, and level with `origin`. Both are where the run picks them up; neither needs
  moving.
- **The Composer conflict cannot bite this site before release.** Composer resolves a VCS package's
  metadata from its tag, not from the working checkout, so editing `neo_build/composer.json` here
  does not make `composer install` or `composer update` refuse the installed `neo_theme` 1.0.170. The
  conflict starts protecting sites at `neo_build`'s next release, which is why the release order
  matters: `neo_theme` 1.1.0 first, `neo_build` after.
- **Releases are not this plan's work.** The spec states the order the tickets assume; cutting either
  release is the user's call and happens after this plan ends at committed, unpushed changes.
- **Two documents this plan owns are already written.** `/drupal-spec` wrote
  `docs/adr/0003-info-yml-tailwind-data-is-flat.md` and set candidate #9 in
  `docs/improvements/neo_build.md` to `planned`. Neither has a ticket. Do not re-do them.
- **`TailwindStylesheetCharacterisationTest` is not to be edited, in any ticket.** It was written to
  exclude camelCase and nesting by construction, precisely so that an unedited green run after the
  deletion is proof the deletion changed nothing for flat data. An edit to that file is a behaviour
  change wearing a green tick.
- **Candidates #10 and #11 stay open.** The `base` key `getTailwindInfo()` still advertises and
  silently drops, and the `--` key in component data that throws a `TypeError` out of the CSS
  generator, are both in this file family and both out of scope. #11 in particular is tempting while
  02 is open — do not absorb it, or the `dist` byte-comparison stops testing one thing.
- **`neo_front.libraries.yml`'s malformed scope key is left alone.** Its `global` library declares
  `neo: { scope: { scope: front } }` where its siblings declare `neo: { scope: back }`. Ticket 01
  adds a library to that file and must not "fix" the neighbour while it is there.
- **The package's `version:` field is never touched**; release tooling owns it. A `version:` reaching
  `config/neo_build.info.yml` as `0.0.0` gives every other developer a false rebuild error.
