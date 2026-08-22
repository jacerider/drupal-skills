#!/usr/bin/env bash
# Enrollment validation: what is fatal, what is not, and what the message says.

TMP="$(new_tmpdir)"
HOME_DIR="$(make_claude_dir "$TMP/home")"
SITE="$(make_claude_dir "$TMP/site")"

# --- unknown phase ----------------------------------------------------------
P1="$(make_pipeline_root "$TMP/p1" alpha.md bad-phase.md)"
out="$(run_script "$P1" "$HOME_DIR" "$SITE" --phase=pre-ticket 2>/dev/null)"; code=$?
err="$(run_script "$P1" "$HOME_DIR" "$SITE" --phase=pre-ticket 2>&1 >/dev/null)"
assert_exit "it exits 3 on an unknown phase value" 3 "$code"
assert_contains "it names the offending file for an unknown phase" "$err" "bad-phase.md"
assert_contains "it names the offending step for an unknown phase" "$err" "declares unknown phase 'post-batch'"
assert_contains "it lists the five valid phases" "$err" "pre-run pre-ticket verify pre-commit post-run"
assert_contains "it says how to unenroll instead" "$err" "remove its 'phase' key entirely"
assert_empty "it prints no resolved rows when validation failed" "$out"

# Validation is global: a bad value anywhere aborts a query about any phase, so
# the problem surfaces at the earliest moment rather than hours into a run.
err2="$(run_script "$P1" "$HOME_DIR" "$SITE" --phase=post-run 2>&1 >/dev/null)"; code2=$?
assert_exit "it validates globally, not only within the queried phase" 3 "$code2"
assert_contains "it still names the offending file when querying an unrelated phase" "$err2" "bad-phase.md"

# --- unknown tier -----------------------------------------------------------
P2="$(make_pipeline_root "$TMP/p2" alpha.md bad-tier.md)"
run_script "$P2" "$HOME_DIR" "$SITE" >/dev/null 2>&1; code=$?
err="$(run_script "$P2" "$HOME_DIR" "$SITE" 2>&1 >/dev/null)"
assert_exit "it exits 3 on an unknown tier value" 3 "$code"
assert_contains "it names the offending file for an unknown tier" "$err" "bad-tier.md"
assert_contains "it lists the five valid tiers" "$err" "lint unit config visual always"

# --- non-numeric order ------------------------------------------------------
# HCF warns and falls back to 100 here. This pipeline fails: it runs unattended,
# and a step silently moving to the end of its phase is a different pipeline
# than the one the plan was reviewed against.
P3="$(make_pipeline_root "$TMP/p3" alpha.md nonnumeric-order.md)"
run_script "$P3" "$HOME_DIR" "$SITE" >/dev/null 2>&1; code=$?
err="$(run_script "$P3" "$HOME_DIR" "$SITE" 2>&1 >/dev/null)"
assert_exit "it exits 3 on a non-numeric order" 3 "$code"
assert_contains "it names the offending file for a non-numeric order" "$err" "nonnumeric-order.md"
assert_contains "it quotes the bad order value" "$err" "declares non-numeric order 'high'"
assert_contains "it says how to get the default instead" "$err" "omit the key to use 100"

# --- duplicate names within one source --------------------------------------
P4="$(make_pipeline_root "$TMP/p4" dup-a.md dup-b.md)"
out="$(run_script "$P4" "$HOME_DIR" "$SITE" 2>/dev/null)"; code=$?
err="$(run_script "$P4" "$HOME_DIR" "$SITE" 2>&1 >/dev/null)"
assert_exit "it does not fail on a duplicate name" 0 "$code"
assert_contains "it warns about a duplicate name" "$err" "duplicate name 'dup'"
assert_contains "it resolves a duplicate name last-wins" \
  "$(normalize_ws "$out")" "order=90 name=dup"

# --- a clean tree is clean --------------------------------------------------
P5="$(make_pipeline_root "$TMP/p5" alpha.md defaults.md)"
run_script "$P5" "$HOME_DIR" "$SITE" >/dev/null 2>&1
assert_exit "it exits 0 when every declaration is valid" 0 $?

rm -rf "$TMP"
