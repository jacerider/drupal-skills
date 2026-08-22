#!/usr/bin/env bash
# Fingerprinting and drift detection.

TMP="$(new_tmpdir)"
PIPELINE="$(make_pipeline_root "$TMP/pipeline" alpha.md tiered.md)"
HOME_DIR="$(make_claude_dir "$TMP/home")"
SITE="$(make_claude_dir "$TMP/site")"

fp="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --fingerprint 2>/dev/null)"
assert_contains "it prints a versioned fingerprint line" "$fp" "drupal-phases-fingerprint-v1 "

hash="${fp##* }"
assert_eq "the digest is 64 hex characters" "64" "${#hash}"

again="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --fingerprint 2>/dev/null)"
assert_eq "the fingerprint is stable across invocations" "$fp" "$again"

run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$fp" >/dev/null 2>&1
assert_exit "it accepts the full versioned line" 0 $?

run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$hash" >/dev/null 2>&1
assert_exit "it accepts a bare 64-hex digest" 0 $?

# --- drift -------------------------------------------------------------------
put_skill "$SITE" "late-arrival" noname.md
err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$fp" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 4 when enrollment changed" 4 "$code"
assert_contains "it reports the expected fingerprint" "$err" "expected fingerprint: $hash"
assert_contains "it prints the current enrollment" "$err" "late-arrival"
assert_contains "it says how to re-baseline deliberately" "$err" ".phase-fingerprint"
rm -rf "$SITE/.claude/skills/late-arrival"

# Editing prose is not drift. The digest covers enrollment, not content —
# hashing bodies would fire on every typo fix and make the mechanism unusable.
printf '\nAn extra paragraph.\n' >> "$PIPELINE/gates/alpha.md"
run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$fp" >/dev/null 2>&1
assert_exit "editing a step's body is not drift" 0 $?

# Changing an enrollment key is drift.
sed 's/^order: 10$/order: 11/' "$PIPELINE/gates/alpha.md" > "$PIPELINE/gates/alpha.md.tmp" \
  && mv "$PIPELINE/gates/alpha.md.tmp" "$PIPELINE/gates/alpha.md"
run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$fp" >/dev/null 2>&1
assert_exit "changing an order is drift" 4 $?

# --- a botched write is not drift -------------------------------------------
# It must not masquerade as drift: that halts the run with a message pointing at
# entirely the wrong cause.
for bad in "" "not-a-hash" "abc123" "drupal-phases-fingerprint-v1 short"; do
  err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="$bad" 2>&1 >/dev/null)"; code=$?
  assert_exit "it exits 2 for a malformed --expect value [$bad]" 2 "$code"
  assert_contains "it says the value is malformed [$bad]" "$err" "malformed --expect value"
done

# --- a version bump is not drift either --------------------------------------
err="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --expect="drupal-phases-fingerprint-v0 $hash" 2>&1 >/dev/null)"; code=$?
assert_exit "an older fingerprint version skips the check rather than halting" 0 "$code"
assert_contains "it warns that it skipped the drift check" "$err" "skipping the drift check"

rm -rf "$TMP"
