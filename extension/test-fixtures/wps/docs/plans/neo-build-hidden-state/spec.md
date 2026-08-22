# Spec: Give `neo_build`'s render path an owner for scope, manifests and the dev server

**Plan:** `neo-build-hidden-state`
**Created:** 2026-08-22
**Status:** ready
**Source:** bare `/drupal-spec` — selected from `docs/improvements/neo_build.md`, candidate #6,
*`NeoExtensionList` / `NeoBuild`: hidden state and a confirmed TypeError*, minus the `all()`
return fix and its regression test, which the `neo-build-preparer` plan already shipped. Six
interview rounds, twenty decisions. Every fact below was re-verified against the module as it
stands today rather than as the 2026-08-21 scan found it; three of the scan's claims had already
been fixed and are recorded as such in Further Notes.

## Problem Statement

`NeoBuild` is the class that stands between a Neo library and the file a browser actually
downloads. It is also the class in the module that can least explain itself.

It reaches its own state four times through the static service locator, while the preparer
alongside it injects the same state properly and declares constants for the same two keys — so
`neo.build.dev` and `neo.build.scope` are each spelled two ways, in two styles, in one module.
A second static mutable flag, `preventAlter`, is toggled from the preparer by class name. None of
it can be exercised without a container, which is why nine classes carrying real behaviour had no
tests at all until this year.

It builds a `NeoManifest` on every call to `processLibraries()` — a `file_exists`, a read of a
21 KB JSON file and a `json_decode` — and does it *before* the guard that returns early, so
prepare pays the cost once per extension for a manifest it has explicitly forbidden itself to
use. On this site that is 257 modules and 11 themes of stat-and-decode for nothing.

It reads the *active theme's* manifest, whichever library it is resolving. A library compiled
into only one scope and rendered in the other misses the lookup, and the miss is silent: the
library keeps its declared source path and ships a `.ts` or unbuilt `.css` file to the browser.
Diffing this site's two manifests shows the exposure is currently latent — the 89 shared module
entrypoints are in both, and the only per-scope-unique entries are the themes' own CSS and JS,
which never render in the other scope — but nothing in the design keeps it that way, and nothing
would say a word if it stopped being true.

And "is the dev server up?" has three answers that disagree. Drush opens a raw TCP socket to the
configured port, so any process answering there counts. The build CLI issues an HTTP GET for
`/@vite/client`, so only a real Vite server counts. Meanwhile the URL the rewritten assets point
at has `:5173` hardcoded and ignores the configured port entirely — so on a site that moved the
port, both probes agree the server is up while every asset URL points somewhere else. The status
command that reports `DEV` / `STALE` / `ORPHANED` / `PROD` is built from two of these three.

`getLibrary()` rounds it off by promising a `NeoLibrary` and returning nothing on two of its
three paths.

## Solution

Give the render path an owner for each question it answers, and let `NeoBuild` keep only the one
job its name suggests: rewriting a library.

A **manifest resolver** answers "which compiled file serves this entrypoint, for this request".
It derives the **active scope** from `system.theme` — front for the default theme, back for the
admin theme, front for anything else — maps that scope to its **dist root**, and holds one
manifest per theme for the duration of the request. A library declared in both scopes resolves
against the active one; a library declared in one resolves against that one, which is the defect
this closes. When a scope has been built but does not contain the entrypoint, the resolver says
so in the log, because that means prepare has not run since the entrypoint was declared. When the
scope has no manifest at all it stays silent, because "not built yet" is the ordinary state of
every scope before its first build and of every site during install.

A **dev server** service owns the URL, the port and whether anything is answering, and both PHP
callers ask it instead of each other. The port comes from settings, which retires the hardcode.

State moves into `NeoBuild` by injection, with the three static helpers left behind as documented
wrappers so no unaudited site breaks, and the one caller in the Neo family — `neo_alchemist`'s
`BuildAdvisor` — moved onto the optional-service pattern `neo_alchemist` already uses elsewhere.
`preventAlter` stops being static outright, because both of its callers are in this module.

Two settings that never worked are deleted rather than repaired.

## User Stories

1. As a developer whose asset change is not showing up, I want the log to name the entrypoint the
   built scope could not resolve, so that I learn I have not re-prepared instead of bisecting my
   own CSS.
2. As a developer on a freshly cloned site with no `dist/` yet, I want that same log to stay
   quiet, so that the one real warning is not buried under eighty-four for a scope nobody has
   built.
3. As a site visitor, I want a library that exists in only one scope to resolve against that
   scope's build, so that I am never served an uncompiled source file because of which theme the
   page happened to render in.
4. As a developer who moved the Vite port off 5173, I want the asset URLs, the Drush probe and
   the build CLI to agree on which port that is, so that dev mode works rather than half-works.
5. As a developer reading `drush neo:build:status`, I want `STALE` and `ORPHANED` to mean what
   they say, so that the two probes behind them cannot disagree about what a dev server is.
6. As a Neo maintainer opening `NeoBuild`, I want one spelling of each state key and no static
   mutable flags, so that I can tell what the class depends on from its constructor.
7. As a Neo maintainer, I want the render path testable without a browser, so that the behaviour
   thirty sites depend on has a regression test rather than a reputation.
8. As a maintainer of a site with custom code, I want the static state helpers to keep working
   and to say in their docblock what replaced them, so that an upgrade does not break something
   nobody audited.
9. As a `neo_alchemist` maintainer, I want `BuildAdvisor` to reach `neo_build` the same optional
   way `SdcThumbnailWriter` and `ComponentSlotTemplateLocator` already do, so that one module has
   one pattern for one optional dependency.
10. As a developer setting `$settings['neo']['host']`, I want it either to work or not to exist,
    so that I do not spend an afternoon on a key that is overwritten one line after it is read.
11. As a maintainer, I want `getLibrary()` to return what it says it returns, so that static
    analysis and the reader agree with the code.
12. As a Neo maintainer adding a third scope one day, I want exactly one place that decides which
    theme a scope maps to, so that the decision is a rule rather than a search.

## Implementation Decisions

**Manifest resolution moves to its own service.** `neo_build.manifest_resolver` owns the whole
chain: derive the active scope, map scope to dist root, hold one manifest per theme for the
request, resolve an entrypoint to a dist path, and report unresolved entrypoints. `NeoBuild`
injects it and keeps only library rewriting. Putting the chain inside `NeoBuild` was considered
and declined: this plan exists because `NeoBuild` hides too much, and taking it from two injected
services to six would have treated the symptom while worsening the diagnosis.

**The active scope is derived, never persisted.** `front` when the active theme is the site's
default theme, `back` when it is the admin theme, `front` for any other active theme — a
negotiated theme, an install profile's, a test stub. Recorded as **ADR 0002**, because prepare
computes the equivalent value and deliberately does not write it down, and a future reader will
otherwise read that as an oversight. Persisting a scope → dist-root map in state, and persisting
it in the compiled-versions record, were both considered and rejected there.

**A library in both scopes prefers the active scope.** Modules default to `['front', 'back']`, so
this is the majority case, and preferring the active scope keeps today's behaviour for every
entrypoint present in both manifests. Only single-scope libraries change behaviour — which is
exactly the defect. A both-scopes library absent from the active scope's manifest is a genuine
anomaly and warns.

**Active scope and dev scope are different concepts with different names.** `NeoBuild::getScope()`
keeps its meaning, its name and its behaviour: the scope the last prepare ran for, from state, and
in dev mode the scope the dev server is serving. It continues to decide only whether a library
gets dev-server URLs. Renaming it to mean the render-time scope was declined — it feeds the
dev-mode branch, which is the module's hardest behaviour to test and least forgiving to get wrong.

**An unresolved entrypoint warns; an unbuilt scope does not.** The resolver logs a warning naming
the scope and the entrypoint only when the scope's manifest exists and does not contain it. When
the manifest is absent the library passes through as declared, silently, as it does today. A new
`neo_build` logger channel carries it; the module has none today.

**The manifest is loaded lazily, once per theme per request, and only when needed.** Construction
moves after the `preventAlter` guard, so prepare stops building manifests it has forbidden itself
to read, and happens only when a prod rewrite actually needs one.

**`NeoManifest` keeps its exceptions, but stops being the control flow.** The resolver tests
existence and readability before constructing, so "this scope is not built" becomes an ordinary
answer rather than a thrown-and-swallowed exception once per extension.
`ManifestNotFoundException` and `ManifestCouldNotBeLoadedException` remain for a genuinely corrupt
file, and the catch in `hook_library_info_alter` remains as a backstop. Making `NeoManifest` total
and deleting both exception classes was considered and declined: they are public classes in a
package installed by roughly thirty sites, and the cleanup buys nothing once the normal path no
longer throws.

**The dev server becomes a service.** `neo_build.dev_server` owns the URL, the port and
`isAnswering()`. `NeoBuild` and the Drush commands inject it. The port is read from settings,
which retires the `:5173` hardcode in the URL. The PHP probe changes from a raw TCP connect to an
HTTP GET for `/@vite/client`, matching what the build CLI already does, so the two agree on what
counts as a dev server. The build CLI keeps its own probe unchanged — Node cannot call into PHP —
and no file under `tools/` is touched by this plan. A plain value object was the initial decision
and was reversed in favour of a service, because a value doing a real socket connect leaves the
status branches untestable.

**The DDEV environment variable is not touched.** `getViteDevServerUrl()` continues to read
`$_ENV['DDEV_PRIMARY_URL_WITHOUT_PORT']` unguarded. Guarding it is candidate #8's decision, and
choosing a fallback here would settle that candidate by accident.

**State is injected, with wrappers left behind.** `NeoBuild` takes `StateInterface` and gains
instance accessors; `getNeoState()`, `setNeoState()` and `unsetNeoState()` stay as thin static
wrappers marked `@deprecated` in the docblock only, naming the replacement. No runtime
`E_USER_DEPRECATED`: this package family has never used a deprecation marker of any kind, the
notice would fill logs across roughly thirty sites for a call those sites cannot fix themselves,
and `phpstan-deprecation-rules` is auto-registered on this site, so a runtime notice turns every
remaining internal call into a gate finding. The deprecation names no removal release — a major
nobody has scheduled would be a date this plan cannot keep — so removal is a later plan's
decision.

**The state keys keep their strings.** `neo.build.dev` and `neo.build.scope` are not renamed. The
`neo-build-dead-weight` plan deferred this decision here; the keys are already `neo.build.*`
rather than the predecessor's `exo_*`, so aligning them with that plan's cache-tag rename would be
cosmetics costing an update hook and a sibling change. `NeoBuild` and `Preparer` share one set of
key constants instead, so each key is spelled once.

**`preventAlter` becomes an instance flag.** Both call sites are in `Preparer`, which already
could inject the `neo_build` service and now does. No static wrapper is kept, because there is no
caller outside this module to protect. After this plan `NeoBuild` holds no static mutable state.

**`BuildAdvisor` moves to the optional-service pattern.** `neo_alchemist_library`'s advisor
currently calls the static behind a `moduleExists()` plus `method_exists()` guard — a deliberate
optional-dependency seam, not legacy. It moves to an `@?neo_build` optional service reference and
`isDevMode()`, which is what `SdcThumbnailWriter` and `ComponentSlotTemplateLocator` in the same
package already do. This lands in the `neo_alchemist` repository as its own commit.

**`host` and `https` are deleted end to end.** `getNeoSetting()` overwrites both immediately after
reading them — `host` from `$_SERVER['SERVER_NAME']`, `https` to a hardcoded `TRUE` — so
`$settings['neo']['host']` and `['https']` can never take effect. They flow into the collection
and out into `neo.json`, and the Node toolchain reads neither: `neo-vite.cjs` builds its origin
from `DDEV_PRIMARY_URL`, and only `port` is ever read from `neo.json`. The two settings, the
collection's four accessors, the two constructor arguments and the two `neo.json` keys all go.
`getNeoSetting()` keeps `port`.

**`getLibrary()` gains `?NeoLibrary` and an explicit null return.** It has no callers outside
`neo_build`, so this is an internal correction with nothing to migrate.

**Repositories.** Everything above lands in `neo_build` except the `BuildAdvisor` change, which
lands in `neo_alchemist`. Both are `develop`-branch checkouts the contract lists as
commit-eligible. No release, tag or push — those are the user's call.

## Testing Decisions

Tier is **unit** throughout, per the site contract's default for PHP with a real seam, run by path
against `web/modules/contrib/neo_build/tests/src` or through the `neo_build` suite that
`phpunit.xml` now declares. The module already carries five unit and five kernel tests, so this
adds to an established shape rather than founding one.

**The manifest resolver — unit, for every branch.** Against a temporary dist root the test writes
itself, with the theme manager and config factory stubbed: manifest absent (resolves nothing,
logs nothing), manifest present but entrypoint absent (resolves nothing, logs one warning naming
scope and entrypoint), a both-scopes library preferring the active scope, a single-scope library
resolving against its own scope rather than the active theme's, and an active theme that is
neither default nor admin falling back to front. This is the plan's centre of gravity — the
behaviour change that reaches every Neo site — and it is fully reachable without a container.

**The wiring — one kernel test, end to end.** Through `hook_library_info_alter`, proving a
front-only library rendered under the admin theme resolves against the front scope's manifest
rather than missing. The `neo_build_test` fixture already carries exactly the libraries this
needs — a front-scoped one, a back-scoped one, and one in both — so the fixture grows a committed
`dist/manifest.json` for the scopes the test asserts against and nothing else. This exists because
the unit tests can prove the resolver correct while `NeoBuild` calls it wrongly.

**The dev server — unit.** URL and port composition from settings, including the configured port
that the hardcode ignored, and `isAnswering()` faked through the service seam so the status
command's `DEV` / `STALE` / `ORPHANED` / `PROD` branches are covered for the first time. Making
this testable is the whole reason the dev server became a service rather than a value object.

**State injection and `preventAlter` — kernel.** That the injected accessors and the deprecated
static wrappers read and write the same keys, and that `Preparer` toggling `preventAlter` through
the injected service still suppresses the rewrite across the prepare it wraps. The existing
`PreparerTest` covers the prepare path this changes and must stay green.

**`host` / `https` deletion — lint plus the existing suites.** `NeoBuildCollectionContractTest`
pins the eight `addTailwind*` methods the sibling subscribers call; `getHost`, `setHost`,
`getHttps` and `setHttps` are **not** among them, so the deletion needs no test change and the
contract test is the evidence that nothing in the family called them. `NeoJsonGeneratorTest`
covers the artifact and asserts the resulting shape.

**`getLibrary()`'s return type — lint.** phpstan level 1 over the module. It currently reports
zero errors on `NeoBuild`, `NeoExtensionList` and `NeoManifest` — verified 2026-08-22 through the
contract's gate command, which now runs on this site since the preparer plan repaired the
generated `phpstan.neon` — so the bar is that this plan introduces none.

**`BuildAdvisor` — lint.** The change is an optional service reference and a method swap in a
module with no test suite of its own; standing up one for it is out of proportion. phpstan and
phpcs over the changed file, plus the `neo_alchemist` suite staying green.

## Out of Scope

- **The DDEV assumptions** — candidate #8. `getViteDevServerUrl()` keeps reading
  `DDEV_PRIMARY_URL_WITHOUT_PORT` unguarded, `neo-vite.cjs` keeps its `.ddev.site` CORS regex, and
  `neoBuildInstall()` keeps editing `.ddev/config.yaml`. Fixing the port hardcode is this plan's
  business; deciding what a non-DDEV site should see is not.
- **The scope plugin type** — candidate #7. The hardcoded `['front', 'back']` pairs stay, including
  the new one this plan adds in the scope → theme derivation. If that candidate is ever taken, the
  derivation is one of the call sites that would read from the manager.
- **Anything under `tools/`.** The build CLI's probe is already the one the PHP side is moving to;
  no Node file changes.
- **Renaming the `neo.build.*` state keys**, deferred here by `neo-build-dead-weight` and declined
  above on its merits.
- **Removing the deprecated static state helpers.** Deprecated here, removed by a later plan.
- **Deleting `ManifestNotFoundException` and `ManifestCouldNotBeLoadedException`**, and making
  `NeoManifest` total. Considered; declined once the normal path stops throwing.
- **A persisted scope → dist-root map**, in state or in the compiled-versions record — rejected in
  ADR 0002, which records what re-deciding it would cost.
- **Reporting unresolved entrypoints on `drush neo:build:status`.** Offered as an alternative to
  the log warning and not taken; the status command would have to load every scope's manifest to
  answer.
- **The `NeoCss` rewrite (#3), the build CLI's exit codes (#4) and the remainder of #5** — planned
  or shipped as `neo-build-tailwind-stylesheet`, `neo-build-exit-codes` and `neo-build-dead-weight`.
- **The 13 JS phpcs findings** in the Nightwatch commands and `ajax-neo.js` — live code, unrelated,
  and a separate mechanical pass.
- **Cutting a release.** Version bump, tag, Packagist publication and any push are the user's call.

## Further Notes

**Three of the scan's claims were already fixed and are not in this plan.** `NeoExtensionList::all()`
returns the built cache on every un-scoped call, with a kernel regression test — the
`neo-build-preparer` plan shipped it as commit `6654dc4`. The `neo_build` PHPUnit suite exists.
`neo_build_test` is a kernel fixture. The candidate's remaining items were each re-confirmed in
today's source before being specced.

**The plan reverses two of its own early recommendations, deliberately.** `preventAlter` was
proposed as out of scope and brought in, and the dev server was proposed as a plain value object
and made a service. Both reversals buy test coverage: after them, `NeoBuild` holds no static
mutable state at all, and every branch of the status command is reachable.

**The `host` / `https` deletion is treated differently from the state helpers, and that asymmetry
is intentional.** The state helpers are deprecated rather than removed because an unaudited site
could plausibly call them and get a working answer. `getHost()` and `getHttps()` return values
derived from `$_SERVER` that nothing on either side of the PHP/Node boundary reads, so a caller
would already be getting a meaningless answer; there is nothing to preserve.

**`neo.json` needs no migration.** It is gitignored per site and rewritten by every prepare, so
the two dropped keys disappear on the next build with nothing to clean up.

**Pre-flight note for `/drupal-run`.** At the time of writing `neo_build` is on
`feature/neo-build-dead-weight`, not `develop`, and carries one uncommitted modified test file
(`tests/src/Kernel/NeoInlineCssGeneratorTest.php`). The contract lists the package's branch as
`develop`. Whichever branch this plan runs on is the user's call, but it is not the state the
contract describes and a run should not silently assume otherwise.
