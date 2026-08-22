# Run report: neo-build-preparer — COMPLETE

8/8 tickets complete. Run of 2026-08-22 (~01:52–03:00). Both target repositories are on
`feature/neo-build-preparer`, clean, **nothing pushed**.

## Commits — nothing was pushed

| Repository | Commit | Subject | Ticket |
|---|---|---|---|
| neo_build (`web/modules/contrib/neo_build`) | `8a0d132` | ✨ feat(phpstan): generate phpstan.neon through a resolver and a generator | 01 |
| wps (site) | `6d80c158` | 🔧 chore: regenerate phpstan.neon with the corrected rules; add the neo_build phpunit suite | 01 |
| neo_build | `55be14c` | ✨ feat(phpstan): add the exclusion rule and the neo_build_entity_print submodule | 02 |
| wps | `c2267b25` | 🔧 chore: regenerate phpstan.neon with the exclusion rule | 02 |
| neo_build | `6654dc4` | 🐛 fix(extension-list): return the built list on every un-scoped all() call | 03 |
| neo_build | `65722c7` | ♻️ refactor(build): render neo.json, neo.tsconfig.json and tailwind.neo.css through generators | 04 |
| neo_build | `5f2787b` | ✅ test(fixture): make neo_build_test a kernel fixture | 05 |
| neo_build | `20d2659` | ✨ feat(build): make prepare a service with a testable result; neo:build becomes a shell | 06 |
| neo_build | `26a3361` | ♻️ refactor(commands): inject the services the remaining Drush commands reached for statically | 07 |
| neo_build | `77065bd` | 📝 docs(build): document the generated PHPStan configuration and what prepare writes | 08 |
| wps | `c90acaad` | 📝 docs(skills): regenerate the neo-build skill copy from the module source | 08 |

The eight `neo_build` commits change a package shared by ~30 sites. Review with
`git -C web/modules/contrib/neo_build log develop..HEAD` / `pkg tower neo_build`.

## What landed

- `neo_build.preparer` (`Preparer::prepare($scope): PrepareResult`) owns prepare; `neo:build` is a
  shell that prints the result's notices and the same lines as before. `neo_build.project_root`
  (`ProjectRootInterface`) resolves root/docroot and is replaceable in tests.
- Four read-only generators (`Generator/{NeoJson,TsConfig,Phpstan,TailwindCss}Generator`) behind
  `ArtifactGeneratorInterface`; the partition rule replaces the old drain. No primary file → no CSS
  artifact, a ⚠ notice, nothing at the docroot root.
- `AnalysedExtensionResolver`: analysed extensions = Neo extensions ∪ enabled `package: Neo` ∪
  `modules/custom`; exclusion rule for nested extensions with unresolvable dependencies;
  `extension.neon` only without `phpstan/extension-installer`. **The site's phpstan gate runs now**
  (it aborted before on the double include); `neo_build` + 13 more packages are analysed here.
- `neo_build_entity_print` submodule (shim moved out of `neo_build`); `neo_build_update_11001()`
  enables it where `entity_print` is enabled (release note: sites with entity_print get it via
  `drush updatedb`; sites without are untouched).
- `NeoExtensionList::all()` second-call TypeError fixed; `NeoCss::convertProperties()` removed.
- `neo_build_test` is a kernel fixture (front/back/missing libraries, `neo_build_test_theme` with
  the primary file, a build-event subscriber, a back-only `neo_build_test_back` module).
- 28 PHPUnit tests (169 assertions) under `web/modules/contrib/neo_build/tests/src`, wired as the
  `neo_build` suite in the site's `phpunit.xml`.
- Byte-identity held on every ticket: `neo.json`, `neo.tsconfig.json` and both `tailwind.neo.css`
  files are byte-for-byte the pre-run baseline; only `phpstan.neon` changed, as intended.

## Verification notes

- **Lint gate, tickets 01–06 — pass with a stated exclusion.** `src/Commands/DrushCommands.php`
  carried 4 pre-existing phpcs warnings (`\Drupal calls should be avoided`, the ones ticket 07 was
  scoped to remove), so phpcs exited non-zero on every ticket that touched the file. Each time the
  findings were compared against the pre-ticket baseline: no new finding → judged PASS ("did this
  ticket lower the standard?"). Ticket 07 removed them; phpcs is clean from 07 on. If you read the
  gate more strictly, tickets 01/02/03/04/06 are the ones to re-judge.
- **Lint gate, ticket 02 — phpstan exclusion by design.** The moved shim
  `modules/neo_build_entity_print/src/Asset/EntityPrintAssetRenderer.php` is under `excludePaths`
  on this site (entity_print absent), so phpstan skipped it; phpcs on it is clean.
- **Unit gate — honest non-TDD tests.** Two tests passed on their first run and are recorded as
  regression guards, not red evidence: `NeoExtensionListTest::testFiltersByScopeAfterAnUnscopedCallHasBuiltTheList`
  (03) and `NeoBuildCollectionContractTest` (06, the spec's reflection guard). Every other test
  was observed red first; every ticket's mechanical stash check (implementation out, tests in →
  fail; restored → pass) was run.
- **Whole-tree phpstan over neo_build:** red after 01 as predicted (shim + NeoExtensionList),
  only the two NeoExtensionList findings after 02, no findings from 03 on. A subset run still
  exits 1 solely on "Ignored error pattern … was not matched" notices (`reportUnmatchedIgnoredErrors`).
- **Interpretation worth a look:** prepare filters **extensions** by scope, not libraries
  (neo_alchemist's back-only `field-browser` is in the front `neo.json` today). Filtering per
  library would change `neo.json` and break the byte-identity guarantee, so the 06 criterion
  "excludes the other scope's libraries" is proven with a back-only fixture module. Per-library
  filtering is a possible follow-up, not a change this run made.
- **Release-note line (02):** the package has no changelog file; the line lives in
  `neo_build_update_11001()`'s description (what `updatedb` prints) and in the README/skill docs.
- **Operational:** `ddev drush` writes are invisible on the host until `ddev mutagen sync`; the
  first baseline capture caught stale copies and was redone. `phpstan-deprecation-rules` is
  auto-registered on this site, so deprecated-symbol use is a gate failure here.

## Uncommitted, by design

The ledger under `docs/plans/neo-build-preparer/` (plan.md Run record and statuses, the eight
ticket files with red evidence and run notes, `.phase-fingerprint`, this report) is gitignored
workspace and left for your review. No pre-existing site dirt existed at pre-flight; none was
touched. One judgement call: `.claude/skills/neo-build/SKILL.md` (tracked in the site repo, the
explicit deliverable of ticket 08) **was** committed (`c90acaad`) even though `.claude/` is
otherwise pipeline workspace — the trial-copied `drupal-*` skills under `.claude/skills` were not.

## Recovery

Snapshot: `neo-build-preparer-20260822-0152` · Branches: `feature/neo-build-preparer` in
`web/modules/contrib/neo_build` (was `develop@d4513cf`) and `.` (was `master@7b8c6020`)

```bash
ddev snapshot restore --name=neo-build-preparer-20260822-0152
git -C web/modules/contrib/neo_build checkout develop && git -C web/modules/contrib/neo_build branch -D feature/neo-build-preparer
git -C . checkout master && git -C . branch -D feature/neo-build-preparer
ddev drush cim -y          # config leg
ddev npm run deploy        # assets leg
```

## Next steps (yours)

- Review: `pkg tower neo_build`, `git log master..HEAD` in the site.
- Merge `feature/neo-build-preparer` into `develop` (package) / `master` (site) when satisfied; `pkg push` is your call.
- Re-run `/drupal-setup` in drift mode so the contract's phpstan row reflects a working gate.
- Consider the per-library scope filtering follow-up (above) as its own spec.
