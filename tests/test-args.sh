#!/usr/bin/env bash
# Argument handling and the empty-phase contract.

TMP="$(new_tmpdir)"
PIPELINE="$(make_pipeline_root "$TMP/pipeline" alpha.md)"
HOME_DIR="$(make_claude_dir "$TMP/home")"
SITE="$(make_claude_dir "$TMP/site")"

run_script "$PIPELINE" "$HOME_DIR" "$SITE" --help >/dev/null 2>&1
assert_exit "it exits 0 for --help" 0 $?

err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --nope 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an unknown argument" 2 "$code"
assert_contains "it names the unknown argument" "$err" "unknown argument '--nope'"

err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=post-batch 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an unknown --phase value" 2 "$code"
assert_contains "it lists the valid phases for a bad --phase" "$err" "valid phases:"

err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase= 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an empty --phase value" 2 "$code"

err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase verify 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 when --phase is given as two arguments" 2 "$code"
assert_contains "it explains the --phase=<name> form" "$err" "must be given as --phase=<name>"

err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --fingerprint --expect=x 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 when --fingerprint and --expect are combined" 2 "$code"

# --- the empty-phase contract ------------------------------------------------
# Exit 0 with ABSOLUTELY NOTHING on stdout. A Bash call's stdout is visible in
# the transcript, so any marker here would make an empty phase visible to the
# user, which PHASES.md forbids.
out="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=post-run 2>/dev/null)"; code=$?
assert_exit "it exits 0 for a phase with nothing enrolled" 0 "$code"
assert_empty "it prints nothing at all for an empty phase" "$out"

errout="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=post-run 2>&1)"
assert_empty "an empty phase is silent on stderr too" "$errout"

# The unfiltered view is the by-hand debugging one, where markers ARE wanted.
all="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)"
assert_contains "the unfiltered view marks an empty phase explicitly" "$all" "(empty"
assert_contains "the unfiltered view lists every phase" "$all" "# phase: pre-commit"

# --- an empty gates dir is a warning, not a failure --------------------------
BARE="$(make_pipeline_root "$TMP/bare")"
out="$(run_script "$BARE" "$HOME_DIR" "$SITE" --phase=verify 2>/dev/null)"; code=$?
assert_exit "it exits 0 when no gates are bundled at all" 0 "$code"
assert_empty "it prints nothing when no gates are bundled at all" "$out"

# --- a missing gates dir is a hard failure -----------------------------------
rm -rf "$BARE/gates"
err="$(run_script "$BARE" "$HOME_DIR" "$SITE" --phase=verify 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 when the gates directory is missing" 1 "$code"
assert_contains "it explains where the gates directory must live" "$err" "alongside gates/"

rm -rf "$TMP"
