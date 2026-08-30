#!/usr/bin/env bash
# site-refs.sh — no site-specific reference lands in a shared package: staged-lines mode,
# tree mode, the token set, and the soft "this site" report.

TMP="$(new_tmpdir)"
PKG="web/modules/contrib/pkg"

# --- arguments ------------------------------------------------------------------
S0="$(make_site "$TMP/client/mysite")"
P0="$(make_git_repo "$S0/$PKG")"
mkdir -p "$P0/src"

run_site_refs "$S0" --help >/dev/null 2>&1
assert_exit "it exits 0 for --help" 0 $?
err="$(run_site_refs "$S0" 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 without --repo" 2 "$code"
err="$(run_site_refs "$S0" --repo="$PKG" --bogus 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an unknown argument" 2 "$code"
err="$(run_site_refs "$S0" --repo=web/nope 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 for a repository that does not exist" 1 "$code"

# --- staged mode: only the lines this commit adds ---------------------------------
printf '<?php\n// generic comment\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "clean staged changes exit 0" 0 "$code"
assert_contains "it reports the repository clean" "$out" "SITE-REFS $PKG: clean"

printf '<?php\n// generic comment\n// tuned for the fixture site\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "the DDEV project name in an added line exits 3" 3 "$code"
assert_contains "it names the file and line" "$out" "SITE-REF src/A.php:3: // tuned for the fixture site"
assert_contains "the summary counts the hit" "$out" "SITE-REFS $PKG: 1 hard hit(s)"

printf '<?php\n// generic comment\n// the fixtures directory\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "a longer word containing the token is not a hit" 0 "$code"

printf '<?php\n// MySite is the site dir\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "the site directory basename is a token, case-insensitively" 3 "$code"

printf '<?php\n// see the Client setup\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "the parent directory basename is a token" 3 "$code"

printf '<?php\n// lives at %s/web\n' "$S0" > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "the site's absolute path is a hit" 3 "$code"

printf '<?php\n// /Users/someone/thing\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "a /Users/ path is a hit" 3 "$code"

# a count of sites is a guess dressed as a fact; "call sites" is code
for text in 'shared by roughly thirty sites' 'runs on ~30 sites' 'two of nine sites set it' 'across 12 sites today'; do
  printf '<?php\n// %s\n' "$text" > "$P0/src/A.php"
  git -C "$P0" add src/A.php
  out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
  assert_exit "a site count is a hit: '$text'" 3 "$code"
done
for text in '41 Twig call sites' 'the site'"'"'s admin theme' 'on one site only' 'every installing site'; do
  printf '<?php\n// %s\n' "$text" > "$P0/src/A.php"
  git -C "$P0" add src/A.php
  out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
  assert_exit "not a site count: '$text'" 0 "$code"
done

# a pre-existing reference on an untouched line is not this commit's
printf '<?php\n// tuned for the fixture site\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php && git -C "$P0" commit -q -m old
printf '<?php\n// tuned for the fixture site\n// new generic line\n' > "$P0/src/A.php"
git -C "$P0" add src/A.php
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_exit "an untouched pre-existing reference does not fail the staged check" 0 "$code"

# --- tree mode: the audit sees everything, tracked or not ---------------------------
out="$(run_site_refs "$S0" --repo="$PKG" --tree 2>&1)"; code=$?
assert_exit "tree mode finds the committed reference" 3 "$code"
assert_contains "tree mode names it" "$out" "SITE-REF src/A.php:2: // tuned for the fixture site"
mkdir -p "$P0/docs/adr" "$P0/node_modules/x"
printf '# 0001 — a decision\n\nPlan on mysite.\n' > "$P0/docs/adr/0001-a.md"
printf 'the fixture\n' > "$P0/node_modules/x/index.js"
out="$(run_site_refs "$S0" --repo="$PKG" --tree 2>&1)"; code=$?
assert_contains "tree mode scans untracked docs" "$out" "SITE-REF docs/adr/0001-a.md:3: Plan on mysite."
assert_not_contains "tree mode skips node_modules" "$out" "node_modules"

# --- soft: "this site" is reported, never failed ---------------------------------
printf '# 0002 — another\n\nThe only caller on this site is X.\n' > "$P0/docs/adr/0002-b.md"
git -C "$P0" add docs/adr/0002-b.md
out="$(run_site_refs "$S0" --repo="$PKG" --soft 2>&1)"; code=$?
assert_exit "this-site phrasing alone exits 0" 0 "$code"
assert_contains "it is reported as a soft hit" "$out" "SITE-REF? docs/adr/0002-b.md:3: The only caller on this site is X."
assert_contains "the summary says clean with phrasings to consider" "$out" 'clean — 1 "this site" phrasing(s)'
out="$(run_site_refs "$S0" --repo="$PKG" 2>&1)"; code=$?
assert_not_contains "without --soft the phrasing is not listed" "$out" "SITE-REF?"

# --- a generic parent directory is not a token ------------------------------------
S1="$(make_site "$TMP/Sites/s1")"
P1="$(make_git_repo "$S1/$PKG")"
mkdir -p "$P1/src"; printf '<?php\n// the Sites directory\n' > "$P1/src/A.php"
git -C "$P1" add src/A.php
out="$(run_site_refs "$S1" --repo="$PKG" 2>&1)"; code=$?
assert_exit "a generic parent name like Sites is not a token" 0 "$code"

rm -rf "$TMP"
