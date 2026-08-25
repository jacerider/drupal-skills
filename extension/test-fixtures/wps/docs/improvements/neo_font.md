# neo_font — improvement backlog

Maintained by `/drupal-improve`. Candidates are ordered by strength; statuses are kept forever
(`open`, `planned → docs/plans/{plan}/`, `rejected — {reason}`) so a later scan does not
re-argue a settled case. Lives in the site repo on purpose: writing into the package checkout
would dirty a repo that pre-flight requires clean. Another site scanning `neo_font` will not
see this file.

## Scan 2026-08-22

- **Target:** `web/modules/contrib/neo_font`, clean, v1.1.0 — but on
  **`feature/neo-build-tailwind-stylesheet`, not `develop`**, and one commit ahead of it
  (`f40a27a` vs develop's `e4e5a2f`). `.claude/drupal.md` lists the package as commit-eligible
  on `develop`; a plan against this module needs `pkg work neo_font` (or a deliberate decision
  to target the feature branch) before pre-flight will accept it. The version also moved from
  1.0.12 to 1.1.0 mid-scan, from outside this session.
- **Size:** 7 PHP classes = 711 lines, plus a 48-line `.module`; 117 lines of shipped font YAML,
  a 205-line example YAML, 14 Inter `.woff2` files. Small module.
- **Churn (18 months):** 15 of 19 commits — nearly the whole history, but only 15 commits in
  18 months. `src/EventSubscriber/NeoBuildEventSubscriber.php` 5, `src/FontDefault.php` 4,
  `src/EventSubscriber/NeoBuildInlineEventSubscriber.php` 3, `src/Settings/FontSettings.php` 2,
  `src/FontPluginManager.php` 2. **A quiet module** — improvement pays where change keeps
  happening, and it mostly does not here. What raises it above "not worth the evening" is that
  three of those fifteen commits are bug fixes to logic that has never had a test
  (`86e886d` plugin-id key, `1c01c2e` face `display` key, `663a1dd` settings schema).
- **phpcs (Drupal, DrupalPractice), whole module:** 1 warning, total —
  `FontPluginManager.php:199 Unused variable $delta`. The module is clean against the gate's
  standard; phpcs finds nothing worth a plan.
- **phpstan:** gate level (1) is clean. **Level 6: 29 findings** — 25 are `missingType.*`
  (14 `iterableValue`, 6 `return`, 5 `parameter`), i.e. type coverage, which is a lens on
  latent weakness and not a fault list. The 4 that are not type coverage are the interesting
  ones, and each is quoted under the candidate it belongs to:
  `FontPluginManager.php:110 isset.property`, `FontPluginManager.php:132
  varTag.differentVariable`, `FontSettings.php:31
  dependencySerializationTraitProperty.unsupportedPrivateProperty`,
  `FontSettings.php:36 parameter.notOptional`. Per file: `FontPluginManager` 13,
  `FontSettings` 6, `neo_font.module` 2, `FontDefault` 2, `FontInterface` 2,
  `FontPluginManagerInterface` 2, each subscriber 1.
- **drupal-check:** not installed (`vendor/bin/drupal-check` absent) — skipped, per the
  contract's optional-tool row.
- **Tests:** **0 PHPUnit tests, and none in the repo's history.** Nine units carry real
  behaviour — `FontPluginManager::processDefinition` (six throw paths + id/label/selector
  derivation), `::processDefinitionLocal` (provider resolution, three throws, `src` rewriting),
  `::findDefinitions` (generic resolution + natural-order sort), `::getGoogleUrl` (URL
  composition), `FontDefault::getPropertyValue`, `::getFontFaces` (face merging by composite
  key), `::preview`, both build subscribers, and `neo_font_page_attachments`. 0/9 covered.
  `phpunit.xml` has no `neo_font` suite (it declares `neo_alchemist`, `neo_site_settings`,
  `neo_settings`, `neo_modal`, `neo_build`); a `unit` ticket runs by path —
  `ddev phpunit web/modules/contrib/neo_font/tests/src`.
- **Blast radius baseline:** **no PHP consumer of `neo_font`'s API exists outside the module**
  — a grep across `web/modules/contrib`, `web/modules/custom` and `web/themes` for
  `plugin.manager.neo_font`, `FontPluginManager`, `getGoogleUrl`, `getSupportedTypes`,
  `getSettingTypes` and `Drupal\neo_font\` returns nothing but `search_api`'s own unrelated
  `getSupportedTypes()`. The public surface — `FontInterface`, `FontPluginManagerInterface`,
  their eight methods — is consumed only by neo_font's own two subscribers, its settings form
  and its `.module` hook. What *is* load-bearing is the CSS: **71 `font-{role}` class uses**
  across the front/back/contrib themes, and the `.font-{selector}` utilities beside them. Two
  extensions declare fonts on this site: `neo_font` itself (4 generics + local Inter) and
  `web/themes/front/front.neo.font.yml` (Google Roboto + Roboto Slab).
- **Vocabulary:** the site's `CONTEXT.md` covers `neo_build` but has no `neo_font` section, so
  the terms below come from the module's own README and `neo-font-dev` SKILL — *font
  definition*, *font role* (primary / secondary / accent / heading / ui), *selector* (the
  `.font-{selector}` class suffix), *face*, *generic*. Where a candidate reasons about refusal
  behaviour it borrows `CONTEXT.md`'s settled `neo_build` terms — *declaration refusal*,
  *entry refusal*, *retirement over refusal* — and says so.

---

### Role resolution is written twice, once per build subscriber

**Strength:** Strong
**Where:** `src/EventSubscriber/NeoBuildEventSubscriber.php` (42–58),
`src/EventSubscriber/NeoBuildInlineEventSubscriber.php` (45–62), `neo_font.services.yml`
**Friction:** The rule "which font plugin serves which role" is the module's whole reason to
exist, and it has no home. Both subscribers rebuild it inline from the same three parts —
`getSettingTypes()`, `getDefinitions()`, and `$definition['id'] === $this->settings->getValue($type)`
— inside the same nested loop, with the same `createInstance($plugin_id)`-but-compare-`$definition['id']`
split that `86e886d 🐛 fix(neo_font): use plugin id key when instantiating font plugins` already
had to correct once. The two files are the module's two hottest (5 and 3 of 15 commits), and
they are 69 and 73 lines of which the duplicated middle is the substance. Both also resolve
settings **eagerly in the constructor** (`$this->settings = $settings_repository->getActive()`
at line 33 of each) — the sibling with the identical subscriber pair,
`neo_color/src/EventSubscriber/NeoBuildInlineEventSubscriber.php`, loads its data inside the
handler instead, so this is not the house pattern, and it means constructing the service does
config I/O and snapshots settings before the event it will answer. Neither subscriber is
covered by a test.
**Change:** Give the pairing rule one owner — a `resolveRoles(): array` seam returning role →
`FontInterface` (on the plugin manager, or a small `FontRoleResolver` service the manager and
both subscribers share). Each subscriber becomes a consumer that iterates one map and emits
its own format: `addTailwindTheme` on one side, `addCssValue` on the other. Move the settings
read out of the constructors into the resolver, called at handle time.
**Deletion test:** concentrates. The id-vs-plugin_id split, the settings lookup and the role
loop stop being something two files each have to get right, and the module gains its first
unit that can be tested without a build.
**Blast radius:** internals only — no external caller of the manager exists on this site, and
a new method on the interface is additive. Sites see no behaviour change.
**Verified by:** unit (the first tests in the module; run by path, no `phpunit.xml` edit).
**Status:** planned → `docs/plans/neo-font-role-resolver/`

---

### A font `selector` may silently collide with a role name; only `id` is guarded

**Strength:** Strong
**Where:** `src/FontPluginManager.php` (`processDefinition` 147–180, esp. the guard at 166–168;
`findDefinitions` sort at 138–140), `src/EventSubscriber/NeoBuildEventSubscriber.php` (50–55),
`neo_font.neo.font.example.yml` (the `inter` Google entry)
**Friction:** `processDefinition` refuses a definition whose derived `id` collides with a role
name — `if (isset($this->getSettingTypes()[$definition['id']])) { throw ... "id" conflicts with a
setting type }` — but never checks `selector`, and `selector` is the half that actually reaches
CSS. The build subscriber writes both into the same array under the same keyspace:

```php
$theme['fontFamily'][$definition['selector']] = explode(', ', $instance->getPropertyValue());
// …then, for the font assigned to a role:
$theme['fontFamily'][$type] = 'var(--font-' . $type . '-family)';
```

A font declared `selector: ui` therefore writes `fontFamily['ui']`, and so does the `ui` role.
Which one survives depends on `findDefinitions`' `uasort` **by label** — a font sorting after
the role's font destroys the `var(--font-ui-family)` token, so every `font-ui` in the theme
resolves to that one font and the admin setting stops having any effect; a font sorting before
it silently has no `.font-ui` utility. Both outcomes are silent, and neither is what the author
wrote. This is not hypothetical shape-guessing: the module's own
`neo_font.neo.font.example.yml` ships `selector: ui` as an example. 71 `font-{role}` class uses
across the themes are what a live collision would land on.
**Change:** Extend the existing collision guard to cover the derived `selector` as well as the
derived `id`, naming the font, the selector and the role it collides with — a *refusal* in
`CONTEXT.md`'s settled sense (it would otherwise put something wrong into a stylesheet, so it
refuses rather than warns). Fix the example file, which currently documents the unsafe shape.
**Deletion test:** concentrates — one guard beside the guard it should always have sat next to.
**Blast radius:** **public API** — a site somewhere in the thirty may already declare a
colliding selector and would start failing discovery on the next `drush cr`. Expand–contract:
land the detection as a logged warning first, confirm no site trips it, then promote to a
refusal; `/drupal-tickets` will sequence it that way.
**Verified by:** unit (the guard). No visual ticket: the reporting half changes no emission at all,
so there is nothing in `tailwind.neo.css` or the inline CSS to look at.
**Status:** planned → `docs/plans/neo-font-selector-collision/` — **the reporting half only.** The
spec found that expand–contract here is a *release*-level sequence, not a ticket-level one: a run
produces one working tree, so a plan carrying both halves would never yield a released version that
only warned. Promoting the report to a refusal needs its own plan, opened once the reporting release
has shipped and the sites' declared selectors have been swept (a grep for `selector:` in
`*.neo.font.yml` — a selector left to default can never collide, because an id equal to a role name
is already refused). Recorded here so a later scan does not read this entry as fully closed.

---

### Nine behaviour-bearing units, zero tests, three past bug fixes in them

**Strength:** Strong
**Where:** the whole module; `phpunit.xml` (no `neo_font` suite)
**Friction:** There is no `tests/` directory and never has been, in a module whose logic is
almost entirely string derivation and validation — the two things a unit test is cheapest at
and a human reviewer is worst at. `FontPluginManager::processDefinition` and
`::processDefinitionLocal` carry six `PluginException` paths between them;
`FontDefault::getFontFaces` merges faces on a five-part composite key
(`family-weight-style-display-range`), concatenates `src` lists and `array_filter`s the result;
`::getPropertyValue` splits `family` on `:` and appends the generic; `::getGoogleUrl` composes
a `css2` URL from `family` + `spec`; `findDefinitions` resolves each font's `generic` through
another definition and natural-sorts by label. Three of the last fifteen commits are fixes to
exactly this code — `86e886d` (wrong key used to instantiate), `1c01c2e` (the face `display`
key ignored), `663a1dd` (settings schema missing) — each of which a test would have caught
before a site did.
**Change:** A unit suite over the pure derivations (`FontDefault`, `getGoogleUrl`, the
definition processing) plus a kernel test for discovery over a fixture module, run by path.
Best landed on top of the role-resolution seam, which gives the subscribers something testable
too.
**Deletion test:** n/a — this adds rather than removes; it is the safety net the other
candidates change under.
**Blast radius:** internals only.
**Verified by:** unit.
**Status:** planned → `docs/plans/neo-font-test-suite/` — **eight of the nine units.** The spec found
that the two plans already written cover the ninth (both build subscribers, by candidate 1) and two
behaviours inside `processDefinition` (the new selector report and the existing id refusal, by
candidate 2), so this plan scopes to the remainder plus the harness: a **font fixture module** and
test theme, a kernel test over discovery, local-font processing, and unit coverage of the
derivations, the Google URL and `neo_font_page_attachments`. It changes **no production code** — a
behaviour a test finds wrong is characterised and recorded here rather than repaired. Two such
findings are already recorded: `neo_font.info.yml` declares no dependency on `neo_build` even though
both subscribers name `neo_build` classes from a static method the container calls at compile time,
and the font-face merge key excludes the three override properties, so two faces differing only in
an override silently merge. Run order: candidate 1, then candidate 2, then this — candidate 2 adds a
seventh constructor argument to the plugin manager that every manager test here constructs.

---

### A bad font declaration is a WSOD on every page, not a build-time refusal

**Strength:** Worth exploring
**Where:** `src/FontPluginManager.php` (`processDefinition` 150–168, `processDefinitionLocal`
185–209), `neo_font.module` (`neo_font_page_attachments` 11–14)
**Friction:** Every failure mode of a font declaration is a `PluginException` thrown from
discovery: missing `family`, missing/unsupported `type`, unresolvable provider, missing
`faces`, missing `faces.*.src`, and a `src` that does not exist on disk. Discovery runs on any
request that asks for definitions — and `neo_font_page_attachments` asks on **every page
render**, via `getGoogleUrl()`. So a theme shipping one wrong path takes the whole site down on
the first cache-cold request, anonymous pages included, with a plugin exception rather than
anything about fonts. `CONTEXT.md` records the policy the sibling module settled for exactly
this question — *declaration refusal* and *entry refusal* fail **prepare**, where the author is
looking, and *retirement over refusal* warns only for the reaches-nothing case. neo_font
refuses at the latest possible moment instead of the earliest.
**Change:** Move the file-existence and shape checks to where the author will see them — a
prepare-time refusal through the build event, or a Drush/status check — and at discovery time
log and drop the offending definition rather than throwing. Decide deliberately which of the
six checks are refusals and which are drops; that split is the spec's main question.
**Deletion test:** relocates the checks, but toward the step that can act on them — the point
of the `neo_build` precedent.
**Blast radius:** **public API** — it changes what every site does with a broken declaration.
Sites currently getting a loud WSOD would get a logged warning and a missing font, which is
better but different; worth an explicit note in the release.
**Verified by:** unit (the refusal paths), lint.
**Status:** planned → `docs/plans/neo-font-declaration-refusal/` — **the declaration half only.** The
spec answered the split: all eight discovery throws (the backlog's six, reconciled — "missing/unsupported
type" is two throws, and the id guard candidate 2 handed over is an eighth) become **font declaration
refusals**, dropped and logged at discovery and fatal at prepare; the **selector–role collision** stays
the only **font declaration report**. The split is by severity, not by stage: both severities behave the
same way at both stages, which is what ADR 0004 records. Two things stayed open. **Reporting a role
whose configured font no longer exists** — deferred here by both sibling specs — was declined and needs
its own candidate: it is a *settings* fault, not a declaration fault, nothing is wrong with any file,
the fix is an admin edit, and a declaration mechanism has no settings in it. Its cost is real and worth
recording for that candidate: an unresolved role emits no `font-{role}` Tailwind entry at all, so the
utility silently stops existing across the ~71 uses in the themes. And **promoting the collision report
to a refusal** remains candidate 2's second plan, now reduced to a severity change.

---

### `FontSettings` injects into a private property `DependencySerializationTrait` cannot restore

**Strength:** Worth exploring
**Where:** `src/Settings/FontSettings.php` (31, 36–46, 51–60)
**Friction:** Two of the four non-type phpstan-6 findings are here, and they are about the same
constructor:

```
FontSettings.php:31  Drupal\Core\DependencyInjection\DependencySerializationTrait
                     does not support private properties.        (see drupal.org/node/3110266)
FontSettings.php:36  Parameter #6 $font_plugin_manager of method
                     FontSettings::__construct() is not optional.
```

`private FontPluginManagerInterface $fontManager` on a plugin that builds a form is the exact
shape core documents as unsupported: if the settings plugin is ever serialised into form state,
the trait cannot restore a private property and the manager comes back missing. The
non-optional sixth argument is the companion problem — any caller constructing `FontSettings`
with `SettingsBase`'s five-argument signature fatals. Both are latent today because the only
construction path is `create()`, which is also the reason nothing has caught them.
**Change:** `protected` for the injected property (or the modern `setFontManager()`-style
assignment core uses), and make the added constructor argument optional with a container
fallback — the standard remedy for both findings.
**Deletion test:** neither — a correctness repair, not a structural one.
**Blast radius:** internals only.
**Verified by:** unit; lint confirms the phpstan findings clear.
**Status:** planned → `docs/plans/neo-font-settings-injection/` — **both findings, one ticket.** The
spec checked the obvious dissolution first and rejected it: the settings plugin cannot take candidate
1's role resolver instead of the plugin manager, because the settings repository builds this plugin in
its own constructor and the resolver injects that repository — the same container cycle, arriving
through the settings plugin — and because the form needs every declared font, which is not what a role
map answers. The remedy taken is the backlog's own alternative rather than its first suggestion:
delete the constructor override entirely and assign the manager onto a protected property in
`create()`, which removes both findings by construction. The optional-argument-plus-`\Drupal::`-fallback
form was declined (a nullable that lies about what the class needs, plus a service locator), and a
PHPStan ignore is not available at all — `phpstan.neon` is Neo-generated, committed, and never
hand-edited. **No `neo_settings` change:** `SettingsBase`'s `@phpstan-consistent-constructor`
annotation documents a real constraint and its `create()` already supports the fix. Recorded for other
scans: `neo_image`, `neo_loader` and `neo_search` each override the same base constructor with extra
required arguments and so carry the same `parameter.notOptional` finding at level 6 — each is its own
module's candidate. `neo_font` is the only one of the four that also uses `private`.

---

### Two injected services and a directory property that nothing reads

**Strength:** Worth exploring
**Where:** `src/FontPluginManager.php` (56, 63, 65–70, 94–95, 100–101, 128–132, 199),
`neo_font.services.yml` (`plugin.manager.neo_font` arguments)
**Friction:** `$fileSystem` and `$fileUrlGenerator` are declared, injected and assigned — and
never read anywhere in the module; a grep for both finds only the property declarations and the
two constructor assignments. `$directory = 'public://neo-fonts'` is referenced from exactly one
place, a commented-out line. All three are survivors of a removed local-font-copying step whose
only remaining trace is:

```php
/** @var \Drupal\Core\File\FileSystemInterface $file_system */
// $file_system = \Drupal::service('file_system');
// $file_system->deleteRecursive($this->directory);
```

That orphaned docblock is what produces `FontPluginManager.php:132 varTag.differentVariable`
("Variable `$file_system` in PHPDoc tag `@var` does not match assigned variable
`$definitions`"), and the module's single phpcs warning (`199 Unused variable $delta`) and its
`isset.property` finding at 110 sit in the same class. `public://neo-fonts` is a directory the
module claims and never creates.
**Change:** Delete the two constructor arguments and their service-definition entries, the
three dead properties, and the commented block; fix the `foreach` at 199 to drop `$delta`, and
make `$discovery` nullable so `isset()` at 110 is meaningful.
**Deletion test:** concentrates — the service definition loses two arguments, and the class
stops advertising a filesystem role it does not have.
**Blast radius:** internals only in practice — the constructor signature changes, but the
container is the only caller.
**Verified by:** lint.
**Status:** planned → `docs/plans/neo-font-dead-injections/` — **the deletions and the three findings
in the lines they open.** The spec re-verified the never-read claim on 2026-08-23 (four plans had been
written against the module since the scan): both services appear only at their declarations,
parameters and assignments, `$directory` only in the commented-out block, and nothing outside the
module names the class or its service id. Tier moved from the entry's `lint` to **unit** — the one
thing this change can get wrong is the constructor and the service definition drifting apart, which
is invisible to both lint gates, so the plan's test asserts that they agree. **Run this plan first of
the five** `neo_font` plans: the module has no tests today, so the deletion landing first is a
deletion no test has to be rewritten around, where landing it after `neo-font-selector-collision`
edits every manager-constructing test in three sibling plans. The manager's agreed final constructor
is app root, module handler, theme handler, cache backend — plus candidate 2's logger channel
appended fifth. Two things stayed out: `findDefinitions()`'s dangling loop reference (it iterates by
reference, never unsets, then sorts the same array) is recorded for the next scan rather than fixed
under a plan claiming nothing observable changes; and the type-coverage fold is at **member**
granularity, not the whole class, because three sibling plans open the same file after this one.

---

### `neo_font_page_attachments` builds three head links by hand

**Strength:** Speculative
**Where:** `neo_font.module` (11–46)
**Friction:** 36 of the module's 48 procedural lines are a render array typed out three times —
the Google stylesheet link and two `preconnect` hints — behind one `\Drupal::service()` call
and no cache metadata. The two preconnects are constants that never vary. It is the module's
only `\Drupal::` call, which by this skill's own rule makes it a lint fix rather than an
architecture candidate.
**Change:** Move the attachment array behind a method on the manager (or the resolver from the
first candidate), leaving the hook a two-line delegation.
**Deletion test:** **relocates rather than concentrates** — a `hook_page_attachments`
implementation has to exist either way, so this moves 36 lines from one file to another and
buys testability but no simplification. Graded Speculative for that reason, and recorded so a
later scan does not mistake it for a find.
**Blast radius:** internals only.
**Verified by:** lint; visual (the `<head>` on an anonymous page).
**Status:** rejected — it relocates 36 lines and buys a gain another plan already delivers, and both
things it asked a spec to weigh turned out to be correct as written.

The interview (2026-08-23, `--auto`, in a `/drupal-backlog` batch, no user present) ran the frontier and
killed it on five findings, in order of weight:

1. **The deletion test holds, and the hosts refuse the role.** A `hook_page_attachments` implementation
   has to exist either way, so the array moves rather than goes — and the receiving class gains a
   render-layer role it does not have. Both candidate hosts now actively disclaim that role in the
   vocabulary the sibling specs settled: `CONTEXT.md` says the **font plugin manager** "knows nothing
   about settings … and has no filesystem role", and the **role resolver** "is named for the role map".
   Handing either an `html_head` render array re-adds exactly the kind of role-creep the
   `neo-font-dead-injections` spec has just finished stripping out of the manager.
2. **The only gain is already booked, and arrives without touching production code.**
   `docs/plans/neo-font-test-suite/tickets/05-google-font-link.md` already covers the hook end to end as
   a kernel test — the stylesheet link and both preconnects when a Google font is discovered, nothing at
   all when none is — and says in as many words that a later plan moving this array "inherits these
   tests". Testability therefore lands with or without this candidate; this candidate adds none of it.
3. **No cache metadata is right, not missing.** The attachment's only input is the discovered definition
   set. The manager registers its definition cache with **no cache tags**
   (`setCacheBackend($cache_backend, 'neo_font_plugins')`), nothing in the module calls
   `clearCachedDefinitions()`, no extension on this site implements the `neo_font_info` alter, and the
   set can only change when a `*.neo.font.yml` file does — a cache rebuild or an extension install, both
   of which flush render caches wholesale. A render array carrying no `#cache` is permanently cacheable
   with no tags and no contexts, which is precisely the truth about this one. Adding metadata would mean
   inventing a cache tag nothing would ever invalidate.
4. **The two preconnects being constants is the reason they are fine.** They never vary, so there is
   nothing to derive, nothing to test and nothing to get wrong. Collapsing them into a loop over a
   two-element constant trades ten lines for a level of indirection in a function nobody has edited.
5. **Churn says the file has no friction at all.** `neo_font.module` carries exactly **one** commit — the
   initial one. All 18 subsequent commits in the module changed something else. Improvement pays where
   change keeps happening, and here it has never once happened.

**The `\Drupal::` framing does not survive either.** The site's `phpstan.neon` explicitly ignores
"Drupal calls should be avoided", so no gate flags it, and in a procedural hook `\Drupal::service()` is
the correct idiom. The version that would genuinely remove it — a `#[Hook('page_attachments')]` attribute
class with the manager injected — is a **stack-wide convention decision, not a `neo_font` one**: exactly
one file across every installed Neo package uses `#[Hook]` today (`neo/src/Hook/FormAlterHook.php`).
Converting this hook would make `neo_font` the second exception rather than the second adopter, and that
call belongs to whoever adopts the pattern across Neo.

**Not folded into another plan.** There is no plan that would want it: `neo-font-test-suite` deliberately
changes no production code, and the two hosts candidate 1 could have offered both refuse the role (1).

**No ADR offered**, and the failing criterion is the first: nothing is built and nothing is changed, so
there is nothing hard to reverse. This entry is the durable record by design — statuses here are kept
forever so a later scan does not re-argue a settled case.

**Recorded for the next scan, and it is a different candidate:** `getGoogleUrl()` composes the **Google
font link** from *every* declared Google font, with no reference to the **role map** — so a site
declaring five Google families and pointing roles at two still ships all five to every visitor. That is a
payload question about what the link should contain, not a question about where the hook's array lives,
and it wants its own entry rather than being smuggled into this one.

---

### Type coverage sits well below level 6

**Strength:** Speculative
**Where:** whole module — `FontPluginManager` 13, `FontSettings` 6, `neo_font.module` 2,
`FontDefault` 2, `FontInterface` 2, `FontPluginManagerInterface` 2, each subscriber 1
**Friction:** 25 of the 29 level-6 findings are `missingType.*`: array shapes undeclared on
`getSupportedTypes()`, `getSettingTypes()`, `getFontFaces()`, `preview()`, `buildForm()`, the
`$definition` parameters, and the `$configuration` arrays. The module's currency **is** array
shapes — a definition, a face, a theme fragment — so the types that are missing are precisely
the ones that would document it. The gate is level 1 and this is a lens, not a fault list.
**Change:** none on its own. Fold the annotations into whichever candidate touches each file,
so type coverage arrives with a reason and a test rather than as a mechanical sweep.
**Deletion test:** n/a.
**Blast radius:** internals only.
**Verified by:** lint.
**Status:** rejected — folded; not to be planned standalone. The annotations arrive with
whichever candidate touches each file, per the Change above.

---

## Batches

### Batch — neo_font, 2026-08-23

Seven candidates chosen from the 2026-08-22 scan; candidate 8 was never offered (its own status
folds it into whichever plan touches each file). One subagent per candidate, serially, each
following `/drupal-spec` in candidate mode with `--auto` then `/drupal-tickets --auto`.

| Plan | Tickets | Tiers | Targets | Assumed | From candidate |
|---|---|---|---|---|---|
| `neo-font-dead-injections` | 2 | unit, lint | neo_font, wps | 10 | 6 — Two injected services and a directory property that nothing reads |
| `neo-font-role-resolver` | 2 | unit | neo_font | 10 | 1 — Role resolution is written twice, once per build subscriber |
| `neo-font-selector-collision` | 2 | unit, lint | neo_font, wps | 10 | 2 — A font `selector` may silently collide with a role name |
| `neo-font-test-suite` | 5 | unit | neo_font | 12 | 3 — Nine behaviour-bearing units, zero tests |
| `neo-font-declaration-refusal` | 4 | unit, lint | neo_font, wps | 16 | 4 — A bad font declaration is a WSOD on every page |
| `neo-font-settings-injection` | 1 | unit | neo_font | 9 | 5 — `FontSettings` injects into a private property |

**Totals:** 6 plans, 16 tickets, 67 assumed decisions, 1 ADR (0004).

**Overlaps** (from the ticket files, not from the specs' prose):

- **`FontPluginManager`'s constructor and `neo_font.services.yml`** — four plans edit both.
  `neo-font-dead-injections` 01 removes two arguments; `neo-font-selector-collision` 01 adds a
  logger channel; `neo-font-role-resolver` 01 adds a new service to the same file;
  `neo-font-settings-injection` 01 changes how the manager is injected elsewhere. Arguments are
  positional, so a half-applied edit is a container TypeError on every request. The agreed final
  shape, named in both specs that touch it: **app root, module handler, theme handler, cache
  backend, logger channel fifth.** Sibling tickets describing a "seventh argument" are stale
  prose — no criterion counts arguments, so they were deliberately left unedited.
- **The `neo_font` logger channel** — created by `neo-font-selector-collision` 01, reused by
  `neo-font-declaration-refusal` 01–02, and guarded by `neo-font-dead-injections` 01's test once
  it arrives. Only one channel is ever injected.
- **Definition processing** (`processDefinition` / `processDefinitionLocal`) — `neo-font-test-suite`
  (3 tickets), `neo-font-declaration-refusal` (2), `neo-font-selector-collision` (1).
  `neo-font-declaration-refusal` **invalidates 7 acceptance criteria** it does not own:
  `neo-font-test-suite` 02 (4 of 6) and 03 (3 of 7), plus one criterion in
  `neo-font-selector-collision` 01. Paid deliberately, to land the behaviour change on top of the
  safety net rather than under it.
- **The tracked skill copy** `.claude/skills/neo-font-dev/SKILL.md` — three `lint` tickets targeting
  `neo_font, wps` regenerate it: `neo-font-selector-collision` 02, `neo-font-declaration-refusal`
  04, `neo-font-dead-injections` 02. Each also edits the module's `install/skills` source; the two
  must stay identical, so these three must not be interleaved with each other.
- **`tests/src/Unit/` and the run-by-path convention** — every `unit` ticket in the batch. Whichever
  plan lands first creates the directory; the rest adopt it. No plan edits `phpunit.xml`.
- **The role resolver** — created by `neo-font-role-resolver`, referenced by
  `neo-font-declaration-refusal`, and explicitly **declined** by `neo-font-settings-injection`
  (injecting it into `FontSettings` reopens the container cycle).

**Suggested run order:**

1. **`neo-font-dead-injections`** — first because the module has zero tests today, so the deletion
   is one no test has to be rewritten around. Landing it later would edit every manager-constructing
   test in three sibling plans.
2. **`neo-font-role-resolver`** — the seam the rest read; decides collision outcome before the docs
   describe it.
3. **`neo-font-selector-collision`** — introduces the logger channel the next plan reuses.
4. **`neo-font-test-suite`** — the net, landed before the behaviour change that will edit it.
5. **`neo-font-declaration-refusal`** — last, paying the 7+1 invalidated criteria on purpose.

`neo-font-settings-injection` is **independent** — one ticket, `FontSettings` only, no shared file
with any of the five. Run it whenever; it is the cheapest review in the batch.

**Assumed decisions, aggregated** — the ones most likely to want a human, load-bearing first:

- **`neo-font-declaration-refusal` (16)** — the heaviest, and the only one that changes what every
  site does. All eight checks become refusals; **discovery never throws again**; a new build-event
  subscriber re-reads declaration files and fails prepare. ADR 0004 records it. Read this one first.
- **`neo-font-selector-collision` (10)** — lands the **reporting half only**. Promotion to a refusal
  is deferred to a future plan, because expand–contract here is **release-level, not ticket-level**:
  one working tree cannot ship a released version that only warned.
- **`neo-font-role-resolver` (10)** — a separate service was **forced**, not preferred (container
  cycle via `neo_font.settings` → `FontSettings::create()` → `plugin.manager.neo_font`). Adds
  `FontInterface::getSelector()` and changes emission order to roles-last.
- **`neo-font-test-suite` (12)** — changes no production code; characterises today's behaviour,
  including behaviour plan 5 will then change.
- **`neo-font-dead-injections` (10)** — two deviations from this backlog: tier moved `lint` → `unit`
  (lint gates are blind to a positional-argument mismatch), and the `isset.property` fix is a
  nullable `@var` rather than a native type (`PluginManagerBase::$discovery` is untyped and PHP
  fatals on a subclass that types it).
- **`neo-font-settings-injection` (9)** — took this backlog's *alternative* fix, not its first
  suggestion: delete the constructor override and assign in `create()`, removing both findings by
  construction rather than patching them.

**Skipped:** candidate 7 (`neo_font_page_attachments` builds three head links by hand) — **rejected**,
see its entry. Candidate 8 (type coverage) — not offered; folded by its own status.

**Pre-flight, before any run:** the `neo_font` checkout sits on
**`feature/neo-build-tailwind-stylesheet`, not `develop`**, one commit ahead. `/drupal-run`
pre-flight will refuse it. Resolve with `pkg work neo_font`, or decide deliberately to target the
feature branch, before starting plan 1.

**New findings recorded during the batch, not planned** (material for the next scan):

- `neo_font.info.yml` declares **no dependency on `neo_build`**, though both subscribers name
  `neo_build` classes from a static method the container calls at compile time.
- The **font-face merge key excludes the three override properties**, so two faces differing only in
  an override silently merge.
- `getGoogleUrl()` composes the link from **every** declared Google font with no reference to the
  role map — a site declaring five families and using two still ships all five to every visitor.
  A payload question, not a code-location one.
- `findDefinitions()` iterates **by reference, never unsets**, then sorts the same array.
- **`neo_image`, `neo_loader` and `neo_search`** carry the same `parameter.notOptional` constructor
  shape; `neo_font` was the only one of the four using `private`. Each is its own module's candidate.
- A **section-placement call is pending** on `CONTEXT.md`: the `## Fonts (neo_font)` section (and the
  eight `neo_build` ones) live in the site `CONTEXT.md`. Deliberately not moved mid-batch — it would
  strand the six sibling specs that reference it. Worth deciding before the next `neo_font` plan.
