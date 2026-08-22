# 04 — The compiled-versions stamp only on success; the unlock always

**Blocked by:** 02 (Fatal steps end the prod build non-zero, with a failure report)
**Target:** neo_build, wps (site)
**Tier:** lint
**Status:** pending

## What to build

**Context.** Build cleanup does two unrelated things in one call. It **unlocks** — deleting
`_neo.lock` and the generated pre-commit hook — and it performs the **compiled-versions stamp**,
writing `versions.*` into a record that is committed and shared with the team. Today a broken
build does both: it records "these versions are what `dist/` was built from" when they are not,
and the next developer inherits that claim through git.

The two halves want opposite treatment on failure. The unlock must always happen, or a failed
build also leaves the checkout unable to commit. The stamp must not, or the record stops being
evidence.

**What ships.**

- Build cleanup gains an **option that suppresses the compiled-versions stamp**. Its default
  behaviour is unchanged, so someone typing the cleanup command by hand gets exactly what they
  get today.
- The build CLI runs cleanup on **every** path — success or failure — and passes the suppressing
  option when any scope failed.
- The unlock therefore happens either way.

The option lands on the command shape ticket 06 of the `neo-build-preparer` plan produced, where
the cleanup command takes its config factory and project root by injection.

**Verifying this.** Capture the compiled-versions record's contents **immediately before** the
provoked failing build and compare immediately after — do not compare against the committed
state. Earlier tickets in this run legitimately move that file, and ticket 01 deliberately did.

Provoke a compile failure the same way ticket 02 did, restore it, and confirm the successful
build stamps the record as it does today. Also run the cleanup command by hand with no option and
confirm it stamps.

Finish with a full prod build before committing, so the tracked build outputs carry both scopes.

## Expected config objects

- `neo_build.info` (`config/neo_build.info.yml`)

This ticket is `lint` tier and no config scope gate runs, per the spec's Testing Decisions — the
behaviour under test is that this object does **not** change on a failed build. The list is here
because the site's config export sees the object either way, and the run should know which one is
in play.

## Acceptance criteria

- [ ] after a provoked build failure the compiled-versions record is byte-identical to its state immediately before that build
- [ ] after that same failure `_neo.lock` and the generated pre-commit hook are gone
- [ ] a successful build stamps the compiled-versions record exactly as it does today
- [ ] the cleanup command typed by hand with no option stamps as it does today
