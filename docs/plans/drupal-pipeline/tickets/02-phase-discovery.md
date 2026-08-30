# 02 — Phase discovery script

**Blocked by:** None — can start immediately.
**Target:** aro (this repo)
**Verification:** A fixture suite of frontmatter files covering valid, invalid, and malformed cases, run as a shell test.
**Prior art:** `reference/hcf/hooks/discover-hooks.sh` plus `reference/hcf/HOOKS.md`, and the 22-fixture suite in `reference/hcf/tests/`. **This is close to a direct port** — start by reading the script and its tests rather than writing anything. The changes are the phase names (five, not eight) and the search paths. Do not reinvent the fingerprint or the exit-code discipline; both are already correct.

## What to build

The script that resolves which site-specific steps fire at a given phase, by scanning
frontmatter rather than reading a registry. This is HCF's best idea and the mechanism that
lets many heterogeneous sites share one pipeline.

Given a phase name, it finds every agent or skill file declaring that `phase:`, orders them
by `order:`, and prints the resolved list. Deterministic and scriptable — no model judgement
in the resolution path, because a pipeline that resolves differently on different runs cannot
be reasoned about.

Follow HCF's exit-code discipline: distinct codes for "empty phase" (exit 0, no output),
"invalid declaration", and "enrollment drifted mid-run", so a caller can tell a clean empty
phase from a broken one.

## Acceptance criteria

- [x] `--phase=<name>` prints the resolved, ordered list of enrolled steps.
- [x] An empty phase exits 0 with no output, and callers are told to print nothing at all.
- [x] An invalid `phase:` or `order:` value exits non-zero and names the offending file.
- [x] `--fingerprint` emits a digest of current enrollment, for drift detection.
- [x] `--expect=<fingerprint>` exits with a distinct code when enrollment has changed.
- [x] Site-local files override global ones of the same name.
- [x] Fixture tests cover: no frontmatter, unterminated frontmatter, CRLF, quoted values,
      duplicate names, non-numeric order, and an unknown phase.
