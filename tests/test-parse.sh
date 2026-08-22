#!/usr/bin/env bash
# Frontmatter parsing and enrollment.

TMP="$(new_tmpdir)"
PIPELINE="$(make_pipeline_root "$TMP/pipeline" \
  alpha.md documented-example.md quoted.md defaults.md crlf.md \
  dormant.md no-phase.md body-phase.md no-frontmatter.md unterminated.md \
  empty.md noname.md tiered.md)"
HOME_DIR="$(make_claude_dir "$TMP/home")"
SITE="$(make_claude_dir "$TMP/site")"

all="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)"
json="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --json 2>/dev/null)"

assert_contains "it extracts name phase and order from the first frontmatter block" \
  "$(normalize_ws "$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=pre-ticket 2>/dev/null)")" \
  "order=10 name=alpha tier=always kind=gate origin=pipeline"

# The single most important assertion in the suite: a gate ships dormant with
# its phase commented out. An unanchored match would enable it everywhere.
assert_not_contains "it does not enroll a step whose phase key is commented out" "$all" "dormant"
assert_not_contains "it does not match a phase key appearing after the frontmatter block" "$all" "body-phase"
assert_not_contains "it skips a step that declares no phase key" "$all" "no-phase"
assert_not_contains "it skips a file with no frontmatter block" "$all" "no-frontmatter"
assert_not_contains "it skips a file with an unterminated frontmatter block" "$all" "unterminated"

# A user copy-pasting the documented example must get a working step.
assert_contains "it parses the frontmatter example documented in PHASES.md" \
  "$(normalize_ws "$all")" "order=100 name=documented-example tier=always"

assert_contains "it strips surrounding quotes from frontmatter values" "$all" "quoted"
assert_contains "it preserves a hash character inside a quoted value" "$all" "quoted # not-a-comment"
assert_contains "it parses a step file written with CRLF line endings" \
  "$(normalize_ws "$all")" "order=40 name=crlf tier=always"
assert_contains "it defaults a missing order to 100 and a missing tier to always" \
  "$(normalize_ws "$all")" "order=100 name=defaults tier=always"
assert_contains "it falls back to the filename when no name key is declared" "$all" "noname"
assert_contains "it reads a declared tier" \
  "$(normalize_ws "$all")" "order=30 name=tiered tier=config"

# Only top-level *.md in gates/ participates.
mkdir -p "$PIPELINE/gates/nested"
cp "$FIXTURES/alpha.md" "$PIPELINE/gates/nested/nested-step.md"
cp "$FIXTURES/alpha.md" "$PIPELINE/gates/not-markdown.txt"
after="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)"
assert_not_contains "it ignores markdown files in gates subdirectories" "$after" "nested"
assert_eq "it ignores files that are not markdown" "$all" "$after"

# JSON is a separate rendering path; the dormant case must hold there too.
assert_not_contains "it keeps a commented-out phase unenrolled in json output too" "$json" "dormant"
assert_contains "it emits tier kind and origin in json" "$json" '"tier":"config"'

rm -rf "$TMP"
