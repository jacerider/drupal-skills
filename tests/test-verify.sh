#!/usr/bin/env bash
# verify.sh — the mechanical half of the verify phase: arguments, the lint gate,
# and the unit gate's stash → red → restore → green → suite sequence.

TMP="$(new_tmpdir)"
export FAKE_LOG="$TMP/fake.log"
PKG="web/modules/contrib/pkg"

# --- arguments and resolution -------------------------------------------------
S0="$(make_site "$TMP/s0")"

run_verify "$S0" --help >/dev/null 2>&1
assert_exit "it exits 0 for --help" 0 $?

err="$(run_verify "$S0" --tier=lint --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 without --repo" 2 "$code"
assert_contains "it names the missing --repo" "$err" "--repo"

err="$(run_verify "$S0" --repo=. --tier=nope --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an unknown tier" 2 "$code"
assert_contains "it lists the valid tiers" "$err" "valid tiers:"

err="$(run_verify "$S0" --repo=. --tier=lint 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 without --log" 2 "$code"

err="$(run_verify "$S0" --repo . --tier=lint --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 when --repo is given as two arguments" 2 "$code"

err="$(run_verify "$S0" --repo=web/nope --tier=lint --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 for a repository that does not exist" 1 "$code"

mkdir -p "$S0/web/sub"
err="$(run_verify "$S0" --repo=web/sub --tier=lint --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 for a directory that is not a repository root" 1 "$code"
assert_contains "it says the path is not a repository root" "$err" "not the root"

NOC="$(make_git_repo "$TMP/noc")"; mkdir -p "$NOC/.claude"
err="$(run_verify "$NOC" --repo=. --tier=lint --log="$TMP/l" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 without a site contract" 1 "$code"
assert_contains "it points at /drupal-setup" "$err" "/drupal-setup"

# --- GATE lint ------------------------------------------------------------------
S1="$(make_site "$TMP/s1")"
P1="$(make_git_repo "$S1/$PKG")"
printf '<?php\n' > "$P1/pkg.module"
mkdir -p "$P1/templates"; printf 'x' > "$P1/templates/a.html.twig"
printf 'ctx' > "$P1/CONTEXT.md"

: > "$FAKE_LOG"
out="$(run_verify "$S1" --repo="$PKG" --tier=lint --log="$TMP/s1.log" --ticket=01 --attempt=1 2>&1)"; code=$?
assert_exit "clean PHP passes with exit 0" 0 "$code"
assert_contains "it prints GATE lint: PASS" "$out" "GATE lint: PASS"
assert_contains "it counts changed paths without the workspace file" "$out" "REPO $PKG: 2 changed paths"
assert_contains "phpcs gets --extensions and the site-relative .module path" "$(cat "$FAKE_LOG")" \
  "phpcs --extensions=php,module/php,inc/php,install/php,theme/php,profile/php,engine/php $PKG/pkg.module"
assert_not_contains "the Twig file is not linted" "$(cat "$FAKE_LOG")" "a.html.twig"
assert_contains "phpstan gets --no-progress and the same file" "$(cat "$FAKE_LOG")" \
  "phpstan --configuration=phpstan.neon --no-progress $PKG/pkg.module"
assert_contains "the log carries the header" "$(cat "$TMP/s1.log")" "=== VERIFY 01 — attempt 1"
assert_contains "the log carries the GATE line" "$(cat "$TMP/s1.log")" "GATE lint: PASS"
assert_contains "the summary ends with the log path" "$out" "LOG: $TMP/s1.log"

out="$(cd "$P1" && env -u CLAUDE_PROJECT_DIR "$VERIFY_SRC" --repo="$PKG" --tier=lint --log="$TMP/s1b.log" 2>&1)"; code=$?
assert_exit "it resolves the site from the working directory without --site" 0 "$code"

printf '<?php\n// BAD\n' > "$P1/pkg.module"
out="$(run_verify "$S1" --repo="$PKG" --tier=lint --log="$TMP/s1c.log" 2>&1)"; code=$?
assert_exit "a phpcs finding exits 3" 3 "$code"
assert_contains "it reports the phpcs counts" "$out" "GATE lint: FAIL — phpcs: 2 errors, 1 warnings in 1 files"
assert_contains "the excerpt names the sniff" "$out" "Drupal.Fake.Sniff"

printf '<?php\n// STAN\n' > "$P1/pkg.module"
out="$(run_verify "$S1" --repo="$PKG" --tier=lint --log="$TMP/s1d.log" 2>&1)"; code=$?
assert_exit "a phpstan error exits 3" 3 "$code"
assert_contains "it reports the phpstan count" "$out" "GATE lint: FAIL — phpstan: 1 errors"

printf '<?php\n' > "$P1/pkg.module"
printf '<?php\n' > "$P1/old.php"
git -C "$P1" add pkg.module old.php; git -C "$P1" commit -q -m php
rm "$P1/old.php"
: > "$FAKE_LOG"
out="$(run_verify "$S1" --repo="$PKG" --tier=lint --log="$TMP/s1e.log" 2>&1)"; code=$?
assert_exit "no PHP changed exits 0" 0 "$code"
assert_contains "it says no PHP files changed" "$out" "GATE lint: PASS — no PHP files changed"
assert_empty "no tool runs when nothing is lintable" "$(cat "$FAKE_LOG")"
assert_not_contains "a deleted file is never linted" "$(cat "$FAKE_LOG")" "old.php"

# phpstan absent per the contract → pass with the stated exclusion
S2="$(make_site "$TMP/s2" no)"
P2="$(make_git_repo "$S2/$PKG")"
printf '<?php\n' > "$P2/pkg.module"
: > "$FAKE_LOG"
out="$(run_verify "$S2" --repo="$PKG" --tier=lint --log="$TMP/s2.log" 2>&1)"; code=$?
assert_exit "phpstan absent still passes" 0 "$code"
assert_contains "it quotes the contract's reason" "$out" "GATE lint: PASS — phpstan skipped: not installed on this fixture site"
assert_not_contains "phpstan is not invoked" "$(cat "$FAKE_LOG")" "phpstan"

# phpstan excludePaths → dropped from the call, stated as an exclusion
S3="$(make_site "$TMP/s3")"
P3="$(make_git_repo "$S3/$PKG")"
cat > "$S3/phpstan.neon" <<'EOF'
parameters:
  level: 1
  paths:
    - ./web/modules/contrib/pkg
  excludePaths:
    - ./web/modules/contrib/pkg/modules/sub
  fileExtensions:
    - php
    - module
EOF
mkdir -p "$P3/modules/sub/src" "$P3/src"
printf '<?php\n' > "$P3/modules/sub/src/A.php"
printf '<?php\n' > "$P3/src/B.php"
: > "$FAKE_LOG"
out="$(run_verify "$S3" --repo="$PKG" --tier=lint --log="$TMP/s3.log" 2>&1)"; code=$?
assert_exit "an excluded file does not fail the gate" 0 "$code"
assert_contains "it states the exclusion" "$out" "GATE lint: PASS — phpstan skipped by phpstan.neon excludePaths: $PKG/modules/sub/src/A.php"
assert_not_contains "the excluded file is not passed to phpstan" "$(grep phpstan "$FAKE_LOG")" "A.php"
assert_contains "the included file is passed to phpstan" "$(grep phpstan "$FAKE_LOG")" "B.php"
assert_contains "fileExtensions is not mistaken for excludePaths" "$(grep phpcs "$FAKE_LOG")" "B.php"

rm "$P3/src/B.php"
: > "$FAKE_LOG"
out="$(run_verify "$S3" --repo="$PKG" --tier=lint --log="$TMP/s3b.log" 2>&1)"; code=$?
assert_exit "everything excluded still passes" 0 "$code"
assert_contains "it says there was nothing to analyse" "$out" "nothing to analyse"
assert_not_contains "phpstan is not invoked with an empty list" "$(cat "$FAKE_LOG")" "phpstan"

# --extensions already in the contract is not duplicated; no placeholder runs as given
S4="$(make_site "$TMP/s4" yes yes "$FAKE_TOOLS/phpcs --extensions=php,module/php {files}")"
P4="$(make_git_repo "$S4/$PKG")"
printf '<?php\n' > "$P4/pkg.module"
: > "$FAKE_LOG"
run_verify "$S4" --repo="$PKG" --tier=lint --log="$TMP/s4.log" >/dev/null 2>&1
assert_eq "--extensions appears once when the contract already has it" "1" "$(grep -c -- '--extensions' "$FAKE_LOG")"

S5="$(make_site "$TMP/s5" yes yes "$FAKE_TOOLS/phpcs")"
P5="$(make_git_repo "$S5/$PKG")"
printf '<?php\n' > "$P5/pkg.module"
: > "$FAKE_LOG"
out="$(run_verify "$S5" --repo="$PKG" --tier=lint --log="$TMP/s5.log" 2>&1)"; code=$?
assert_exit "a GrumPHP-style command runs as given" 0 "$code"
assert_contains "it says the command takes no file list" "$out" "phpcs: the contract's command takes no file list; ran as given"
assert_not_contains "no file is appended to a placeholder-less command" "$(grep phpcs "$FAKE_LOG")" "pkg.module"

# --- unit: stash → red → restore → green → suite --------------------------------
S6="$(make_site "$TMP/s6")"
P6="$(make_git_repo "$S6/$PKG")"
printf '<?php\n// v1\n' > "$P6/pkg.module"
git -C "$P6" add pkg.module; git -C "$P6" commit -q -m v1
printf '<?php\n// v2\n' > "$P6/pkg.module"
mkdir -p "$P6/src" "$P6/tests/src/Kernel"
printf '<?php\n' > "$P6/src/Impl.php"
git -C "$P6" add src/Impl.php
printf 'ctx' > "$P6/CONTEXT.md"
printf '<?php\n// needs: %s/src/Impl.php\n' "$PKG" > "$P6/tests/src/Kernel/ImplTest.php"
before="$(git -C "$P6" status --porcelain --untracked-files=all)"

: > "$FAKE_LOG"
out="$(run_verify "$S6" --repo="$PKG" --tier=unit --log="$TMP/s6.log" --ticket=02 --attempt=1 2>&1)"; code=$?
assert_exit "red then green passes with exit 0" 0 "$code"
assert_contains "lint runs first" "$out" "GATE lint: PASS"
assert_contains "it reports the red run" "$out" "UNIT red: OK — $PKG/tests/src/Kernel/ImplTest.php fails without the implementation (Tests: 1, Assertions: 1, Failures: 1.)"
assert_contains "it reports the green run" "$out" "UNIT green: OK — $PKG/tests/src/Kernel/ImplTest.php (OK (1 tests, 1 assertions))"
assert_contains "it runs the target suite" "$out" "UNIT suite: OK — $PKG/tests/src (OK (1 tests, 1 assertions))"
assert_contains "it reports the mechanical result" "$out" "UNIT mechanical: PASS — 1 test file(s) red without the implementation, green with it; 1 suite(s) green"
assert_contains "it hands the judgement to the verifier" "$out" "JUDGE:"
assert_not_contains "it never emits the GATE unit line itself" "$out" "GATE unit:"
after="$(git -C "$P6" status --porcelain --untracked-files=all)"
assert_eq "the tree is identical after the run, index included" "$before" "$after"
assert_empty "no stash is left behind" "$(git -C "$P6" stash list)"
assert_eq "a modified tracked file comes back with its new content" "$(printf '<?php\n// v2')" "$(cat "$P6/pkg.module")"
assert_eq "the workspace file is untouched" "ctx" "$(cat "$P6/CONTEXT.md")"
assert_eq "phpunit ran exactly red, green and suite" "3" "$(grep -c '^phpunit' "$FAKE_LOG")"
assert_contains "the log records the stash" "$(cat "$TMP/s6.log")" "stash push --include-untracked"

# the test passes without the implementation → red FAIL
printf '<?php\n// always-pass\n' > "$P6/tests/src/Kernel/ImplTest.php"
before="$(git -C "$P6" status --porcelain --untracked-files=all)"
out="$(run_verify "$S6" --repo="$PKG" --tier=unit --log="$TMP/s6b.log" 2>&1)"; code=$?
assert_exit "a test that passes when reverted exits 3" 3 "$code"
assert_contains "it names the red failure" "$out" "UNIT red: FAIL — $PKG/tests/src/Kernel/ImplTest.php passes with the implementation reverted"
assert_contains "the mechanical line carries the reason" "$out" "UNIT mechanical: FAIL — $PKG/tests/src/Kernel/ImplTest.php passes with the implementation reverted"
after="$(git -C "$P6" status --porcelain --untracked-files=all)"
assert_eq "the tree is restored after a red failure" "$before" "$after"
assert_empty "no stash is left after a red failure" "$(git -C "$P6" stash list)"

# the test fails even with the implementation → green FAIL
printf '<?php\n// needs: %s/src/Impl.php\n// always-fail\n' "$PKG" > "$P6/tests/src/Kernel/ImplTest.php"
out="$(run_verify "$S6" --repo="$PKG" --tier=unit --log="$TMP/s6c.log" 2>&1)"; code=$?
assert_exit "a test that fails with the implementation exits 3" 3 "$code"
assert_contains "red still reads as OK" "$out" "UNIT red: OK"
assert_contains "it names the green failure" "$out" "UNIT green: FAIL — $PKG/tests/src/Kernel/ImplTest.php fails with the implementation in place"
after="$(git -C "$P6" status --porcelain --untracked-files=all)"
assert_eq "the tree is restored after a green failure" "$before" "$after"

# no test changed at all
rm -rf "$P6/tests"
: > "$FAKE_LOG"
out="$(run_verify "$S6" --repo="$PKG" --tier=unit --log="$TMP/s6d.log" 2>&1)"; code=$?
assert_exit "no test file exits 3" 3 "$code"
assert_contains "it says no test changed" "$out" "UNIT mechanical: FAIL — no *Test.php changed under tests/"
assert_not_contains "phpunit does not run without a test" "$(cat "$FAKE_LOG")" "phpunit"
assert_empty "nothing was stashed without a test" "$(git -C "$P6" stash list)"

# a test-only change: red is not applicable
S7="$(make_site "$TMP/s7")"
P7="$(make_git_repo "$S7/$PKG")"
mkdir -p "$P7/tests/src/Unit"
printf '<?php\n' > "$P7/tests/src/Unit/PinTest.php"
out="$(run_verify "$S7" --repo="$PKG" --tier=unit --log="$TMP/s7.log" 2>&1)"; code=$?
assert_exit "a test-only change passes mechanically" 0 "$code"
assert_contains "it says red is not applicable" "$out" "UNIT red: NOT APPLICABLE"
assert_contains "it names the change test-only" "$out" "UNIT mechanical: PASS — test-only change"

# phpunit absent per the contract → fail, never skip
S8="$(make_site "$TMP/s8" yes no)"
P8="$(make_git_repo "$S8/$PKG")"
mkdir -p "$P8/src" "$P8/tests/src/Unit"
printf '<?php\n' > "$P8/src/Impl.php"
printf '<?php\n' > "$P8/tests/src/Unit/ImplTest.php"
out="$(run_verify "$S8" --repo="$PKG" --tier=unit --log="$TMP/s8.log" 2>&1)"; code=$?
assert_exit "a unit ticket on a site without phpunit exits 3" 3 "$code"
assert_contains "it quotes the contract's phpunit reason" "$out" "UNIT mechanical: FAIL — this site has no phpunit configuration (no phpunit.xml on this fixture site)"

# two repositories: site and package, each stashed and restored, each suite run
S9="$(make_site "$TMP/s9")"
P9="$(make_git_repo "$S9/$PKG")"
mkdir -p "$S9/web/modules/custom/mine/src" "$S9/web/modules/custom/mine/tests/src/Unit" "$S9/docs/plans/p"
printf '<?php\n' > "$S9/web/modules/custom/mine/src/X.php"
printf '<?php\n// needs: web/modules/custom/mine/src/X.php\n' > "$S9/web/modules/custom/mine/tests/src/Unit/XTest.php"
printf 'plan' > "$S9/docs/plans/p/plan.md"
mkdir -p "$P9/src" "$P9/tests/src/Kernel"
printf '<?php\n' > "$P9/src/Impl.php"
printf '<?php\n// needs: %s/src/Impl.php\n' "$PKG" > "$P9/tests/src/Kernel/ImplTest.php"
before_site="$(git -C "$S9" status --porcelain --untracked-files=all)"
before_pkg="$(git -C "$P9" status --porcelain --untracked-files=all)"
: > "$FAKE_LOG"
out="$(run_verify "$S9" --repo=. --repo="$PKG" --tier=unit --log="$TMP/s9.log" 2>&1)"; code=$?
assert_exit "two repositories pass together" 0 "$code"
assert_contains "the site repo ignores its workspace paths" "$out" "REPO .: 2 changed paths"
assert_eq "both tests are observed red" "2" "$(printf '%s\n' "$out" | grep -c '^UNIT red: OK')"
assert_contains "the site module's suite runs" "$out" "UNIT suite: OK — web/modules/custom/mine/tests/src"
assert_contains "the package's suite runs" "$out" "UNIT suite: OK — $PKG/tests/src"
assert_eq "the site tree is identical afterwards" "$before_site" "$(git -C "$S9" status --porcelain --untracked-files=all)"
assert_eq "the package tree is identical afterwards" "$before_pkg" "$(git -C "$P9" status --porcelain --untracked-files=all)"
assert_empty "no stash left in the site" "$(git -C "$S9" stash list)"
assert_empty "no stash left in the package" "$(git -C "$P9" stash list)"

# --- Mutagen: the container's tree lags the host; sync at every tree change --------
S10="$(make_site "$TMP/s10")"
P10="$(make_git_repo "$S10/$PKG")"
mkdir -p "$P10/src" "$P10/tests/src/Kernel"
printf '<?php\n' > "$P10/src/Impl.php"
printf '<?php\n// needs: %s/src/Impl.php\n' "$PKG" > "$P10/tests/src/Kernel/ImplTest.php"
: > "$FAKE_LOG"
out="$(run_verify "$S10" --repo="$PKG" --tier=unit --log="$TMP/s10a.log" 2>&1)"; code=$?
assert_exit "without a DDEV config the unit sequence passes" 0 "$code"
assert_not_contains "no ddev call without a DDEV config" "$(cat "$FAKE_LOG")" "ddev"
assert_not_contains "the summary says nothing about Mutagen without it" "$out" "MUTAGEN"

mkdir -p "$S10/.ddev"
printf 'name: s10\nmutagen_enabled: false\n# mutagen_enabled: true\n' > "$S10/.ddev/config.yaml"
: > "$FAKE_LOG"
out="$(run_verify "$S10" --repo="$PKG" --tier=unit --log="$TMP/s10b.log" 2>&1)"; code=$?
assert_exit "mutagen_enabled: false passes without syncing" 0 "$code"
assert_not_contains "false (and a commented-out true) means no sync" "$(cat "$FAKE_LOG")" "ddev mutagen"

printf 'name: s10\nmutagen_enabled: true\n' > "$S10/.ddev/config.yaml"
: > "$FAKE_LOG"
out="$(run_verify "$S10" --repo="$PKG" --tier=lint --log="$TMP/s10c.log" 2>&1)"; code=$?
assert_exit "a lint ticket on a Mutagen site passes" 0 "$code"
assert_eq "a lint ticket syncs once" "1" "$(grep -c '^ddev mutagen sync' "$FAKE_LOG")"
assert_eq "the sync comes before any tool runs" "ddev mutagen sync" "$(head -n 1 "$FAKE_LOG")"
assert_contains "the log records the sync" "$(cat "$TMP/s10c.log")" "mutagen: synced"
assert_contains "the summary says Mutagen is handled" "$out" \
  "MUTAGEN: enabled — synced before lint, after the stash push and after the stash pop"

: > "$FAKE_LOG"
before="$(git -C "$P10" status --porcelain --untracked-files=all)"
out="$(run_verify "$S10" --repo="$PKG" --tier=unit --log="$TMP/s10d.log" 2>&1)"; code=$?
assert_exit "a unit ticket on a Mutagen site passes" 0 "$code"
assert_eq "a unit ticket syncs before lint, after the stash and after the restore" "3" \
  "$(grep -c '^ddev mutagen sync' "$FAKE_LOG")"
assert_eq "each sync precedes the run that must see the change" \
  "ddev phpcs phpstan ddev phpunit ddev phpunit phpunit" \
  "$(awk '{print $1}' "$FAKE_LOG" | tr '\n' ' ' | sed 's/ $//')"
seq="$(awk '/^--- / { t = $0; sub(/^--- /, "", t)
  if (t ~ /^ddev mutagen sync/) print "sync"; else if (t ~ /stash push/) print "push"
  else if (t ~ /stash pop/) print "pop"; else if (t ~ /^phpcs/) print "phpcs"
  else if (t ~ /^red:/) print "red"; else if (t ~ /^green:/) print "green"
  else if (t ~ /^suite:/) print "suite" }' "$TMP/s10d.log" | tr '\n' ' ' | sed 's/ $//')"
assert_eq "the log places the syncs after the push and after the pop" \
  "sync phpcs push sync red pop sync green suite" "$seq"
assert_eq "the tree is identical afterwards" "$before" "$(git -C "$P10" status --porcelain --untracked-files=all)"

mkdir -p "$S9/.ddev"; printf 'mutagen_enabled: true\n' > "$S9/.ddev/config.yaml"
: > "$FAKE_LOG"
out="$(run_verify "$S9" --repo=. --repo="$PKG" --tier=unit --log="$TMP/s9m.log" 2>&1)"; code=$?
assert_exit "two repositories on a Mutagen site pass" 0 "$code"
assert_eq "two repositories sync once after all the pushes and once after all the pops" "3" \
  "$(grep -c '^ddev mutagen sync' "$FAKE_LOG")"

# the sync after the stash fails → restore, then exit 1; nothing runs on a stale tree
export FAKE_DDEV_SYNC_FAIL=2
: > "$FAKE_LOG"
before="$(git -C "$P10" status --porcelain --untracked-files=all)"
out="$(run_verify "$S10" --repo="$PKG" --tier=unit --log="$TMP/s10e.log" 2>&1)"; code=$?
unset FAKE_DDEV_SYNC_FAIL
assert_exit "a sync that fails after the stash exits 1" 1 "$code"
assert_contains "it says which sync failed" "$out" "SYNC FAILED — ddev mutagen sync (after stash push) failed"
assert_not_contains "no red run happens against a stale tree" "$(cat "$FAKE_LOG")" "phpunit"
assert_eq "the tree is restored after a failed sync" "$before" "$(git -C "$P10" status --porcelain --untracked-files=all)"
assert_empty "no stash is left after a failed sync" "$(git -C "$P10" stash list)"

# --- config and visual: lint only, then hand back ------------------------------
out="$(run_verify "$S1" --repo="$PKG" --tier=config --log="$TMP/s1f.log" 2>&1)"; code=$?
assert_exit "a config ticket runs lint and exits 0" 0 "$code"
assert_contains "it hands the config gate back" "$out" "NEXT: GATE config is not mechanical — follow gates/config.md by hand"

rm -rf "$TMP"
