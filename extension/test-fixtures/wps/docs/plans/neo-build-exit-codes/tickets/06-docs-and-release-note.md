# 06 — Docs: README, both skill copies, release note

**Blocked by:** 03 (The dev path: a signal exit is not a failure, a failed dev server is), 04 (The compiled-versions stamp only on success; the unlock always), 05 (The browser-test guard refuses an unreadable status)
**Target:** neo_build, wps (site)
**Tier:** lint
**Status:** pending

## What to build

**Context.** This plan changes what a build *does* on failure in a package shared by roughly
thirty sites. On those sites a build that used to "pass" may now fail, and that is the fix, not a
regression — but only if it is written down. No opt-out flag ships, so documentation is the whole
rollout.

**The README's build sections.** State that a prod build exits non-zero when a fatal step fails,
name the fatal steps (the dev-mode toggle, prepare, the compile, the type check), and describe
what the failure report says: the scope, the step, and whether `dist/` was written. Say that the
type check is the only type gate the stack has, because esbuild strips types without checking
them, and that a type check failing after a successful compile means the assets are good. Say
that build cleanup always unlocks but stamps the compiled-versions record only on success, and
name the option that suppresses the stamp. Say that a signal exit — quitting the dev server — is
not a failure.

**The module's skill doc** (the source copy under the module's install skills). The same
behaviour, in the operational register that doc is written in, and remove anything that implies
the build always exits 0 or that a green run means the build worked. Note that the browser-test
run is refused when the Drupal-side status cannot be read. Keep the existing operational guidance
intact.

**The site's skill copy.** Regenerate the site's copy of the neo-build skill so it is
byte-identical to the module source — copying is acceptable. The site copy is never edited
directly. If the install command is used instead of copying, confirm nothing but the skill copy
changed, because that command also rewrites the root scaffolding files.

**The release note.** `neo_build` has no changelog today; `neo_alchemist` does, and that is the
convention to follow — a `CHANGELOG.md` headed by the behaviour change, in prose. It must say
plainly that a build which used to pass may now fail, why that is the point, which steps are
fatal, that there is deliberately no escape hatch, and that the compiled-versions record now only
records successful builds. Cutting the release itself is not part of this plan.

Use the glossary's vocabulary throughout: *build CLI*, *build step*, *compile*, *type check*,
*fatal step*, *signal exit*, *failure report*, *build cleanup*, *compiled-versions stamp*.

## Acceptance criteria

- [ ] the README states that a prod build exits non-zero on a fatal step, names the fatal steps, and describes what the failure report names
- [ ] the module's skill doc says the same and no longer implies the build always exits 0
- [ ] the module carries a release note stating plainly that a build which used to pass may now fail, and why that is the fix
- [ ] the site's skill copy is byte-identical to the module source, and no other scaffolded root file changed
