#!/usr/bin/env bash
# site-refs.sh — refuse site-specific references in a shared package.
#
# A jacerider/* package runs on many sites. Nothing committed to one — code, comments,
# tests, docs, ADRs, the glossary — may name the site the work happened on: not its DDEV
# project, not its directory, not a host path. The reader is on another site. This script
# is the mechanical half of that rule: /drupal-run runs it on every package's staged
# changes before the commit, and it doubles as an audit of a whole tree.
#
# Usage:
#   site-refs.sh --site=<root> --repo=<path> [--staged | --tree] [--soft]
#
#   --repo     the package repository, site-relative or absolute.
#   --staged   (default) scan only the lines the staged diff ADDS — a pre-existing
#              reference on an untouched line is not this commit's to answer for.
#   --tree     scan every tracked and untracked file (vendor/, node_modules/, dist/ and
#              minified files excluded) — the audit form.
#   --soft     also list "this site" phrasing: a package document that says "this site"
#              is written from one site's point of view. Reported, never a failure.
#
# Tokens, all matched as whole words, case-insensitive: the contract's DDEV project name,
# the site directory's basename, and its parent directory's basename unless that is a
# generic container (Sites, www, htdocs, …). Matched anywhere: the site root's absolute
# path, any /Users/ or /home/ path, and a count of sites ("roughly thirty sites", "~30
# sites", "two of nine sites") — a package has no idea how many sites install it.
#
# Exit: 0 clean · 1 runtime error · 2 bad arguments · 3 one or more hard hits.
# Output: one `SITE-REF <path>:<line>: <text>` per hit, `SITE-REF? …` per soft hit, then
# one `SITE-REFS <repo>: …` summary line.

set -o pipefail
export LC_ALL=C

PROG="site-refs"
SITE_OPT=""; REPO=""; MODE="staged"; SOFT=""

err() { printf '%s: error: %s\n' "$PROG" "$1" >&2; }
usage() {
  sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --site=*) SITE_OPT="${1#*=}" ;;
    --repo=*) REPO="${1#*=}" ;;
    --staged) MODE="staged" ;;
    --tree)   MODE="tree" ;;
    --soft)   SOFT=1 ;;
    --site|--repo) err "$1 must be given as $1=<value>"; exit 2 ;;
    -h|--help) usage; exit 0 ;;
    *) err "unknown argument '$1'"; exit 2 ;;
  esac
  shift
done
[ -n "$REPO" ] || { err "--repo=<path> is required"; exit 2; }

phys() { ( cd "$1" 2>/dev/null && pwd -P ) || printf '%s' "$1"; }

if [ -n "$SITE_OPT" ]; then
  [ -d "$SITE_OPT" ] || { err "site root '$SITE_OPT' is not a directory"; exit 1; }
  SITE="$(phys "$SITE_OPT")"
elif [ -n "${CLAUDE_PROJECT_DIR:-}" ] && [ -d "$CLAUDE_PROJECT_DIR" ]; then
  SITE="$(phys "$CLAUDE_PROJECT_DIR")"
else
  SITE="$(phys "$PWD")"
fi
CONTRACT="$SITE/.claude/drupal.md"
[ -f "$CONTRACT" ] || { err "no site contract at '$CONTRACT' — run /drupal-setup first"; exit 1; }

case "$REPO" in
  /*) ABS="$(phys "$REPO")" ;;
  .)  ABS="$SITE" ;;
  *)  ABS="$(phys "$SITE/${REPO#./}")" ;;
esac
[ -d "$ABS" ] || { err "repository '$REPO' is not a directory"; exit 1; }
git -C "$ABS" rev-parse --show-toplevel >/dev/null 2>&1 || { err "'$REPO' is not a git repository"; exit 1; }
case "$ABS" in "$SITE"/*) REL="${ABS#"$SITE"/}" ;; *) REL="$ABS" ;; esac

# --- tokens ------------------------------------------------------------------------
DDEV="$(sed -n 's/^.*\*\*DDEV project:\*\*[[:space:]]*`\{0,1\}\([A-Za-z0-9_.-]*\).*/\1/p' "$CONTRACT" | head -n 1)"
BASE="$(basename "$SITE")"
PARENT="$(basename "$(dirname "$SITE")")"
case "$(printf '%s' "$PARENT" | tr 'A-Z' 'a-z')" in
  sites|site|www|htdocs|projects|src|home|users|var|opt|srv|tmp|repos|code|work|dev) PARENT="" ;;
esac

WORDS=""
add_word() { # skip empties, short tokens and duplicates
  local w="$1"
  [ "${#w}" -ge 3 ] || return 0
  case "|$WORDS|" in *"|$w|"*) return 0 ;; esac
  WORDS="${WORDS:+$WORDS|}$w"
}
add_word "$DDEV"; add_word "$BASE"; add_word "$PARENT"

# --- the lines to scan: "<path>:<line>:<text>" -------------------------------------
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/siterefs.XXXXXX")" || { err "mktemp failed"; exit 1; }
trap 'rm -rf "$TMPD"' EXIT

if [ "$MODE" = "staged" ]; then
  # Added lines only, with their new line numbers, from the unified diff.
  git -C "$ABS" diff --cached -U0 --no-color --no-ext-diff 2>>"$TMPD/err" | awk '
    /^\+\+\+ / { f = substr($0, 5); sub(/^b\//, "", f); next }
    /^--- /    { next }
    /^@@ /     { split($0, a, " "); s = a[3]; sub(/^\+/, "", s); split(s, b, ","); n = b[1] + 0; next }
    /^\+/      { print f ":" n ":" substr($0, 2); n++; next }
    /^-/       { next }
    /^ /       { n++ }
  ' > "$TMPD/lines"
else
  git -C "$ABS" ls-files -co --exclude-standard -z 2>>"$TMPD/err" \
    | tr '\0' '\n' \
    | grep -v -E '(^|/)(vendor|node_modules|dist)/|\.min\.[a-z]+$|\.lock$|\.(png|jpe?g|gif|webp|svg|ico|woff2?|ttf|eot|pdf|zip|gz)$' \
    > "$TMPD/files"
  : > "$TMPD/lines"
  while IFS= read -r f; do
    [ -f "$ABS/$f" ] || continue
    grep -I -n '' "$ABS/$f" 2>/dev/null | sed "s|^|$f:|" >> "$TMPD/lines"
  done < "$TMPD/files"
fi
if [ -s "$TMPD/err" ]; then err "git failed in '$REL': $(head -n 1 "$TMPD/err")"; exit 1; fi

# --- match ---------------------------------------------------------------------------
# Only the text after "<path>:<line>:" is matched, so a path never triggers on itself.
: > "$TMPD/hard"
if [ -n "$WORDS" ]; then
  awk -F: -v pat="$WORDS" 'BEGIN { IGNORECASE = 1 }
    { t = $0; sub(/^[^:]*:[^:]*:/, "", t); if (match_word(t, pat)) print }
    function match_word(text, p,    n, parts, i, low, re) {
      low = tolower(text); n = split(tolower(p), parts, "|")
      for (i = 1; i <= n; i++) {
        re = "(^|[^A-Za-z0-9_])" parts[i] "($|[^A-Za-z0-9_])"
        if (low ~ re) return 1
      }
      return 0
    }' "$TMPD/lines" >> "$TMPD/hard"
fi
grep -E '^[^:]*:[^:]*:.*(/Users/|/home/)' "$TMPD/lines" >> "$TMPD/hard" || true
# A count of sites — "roughly thirty sites", "~30 sites", "two of nine sites" — is a guess
# dressed as a fact: a package has no idea how many sites install it, and the number is
# wrong the day after it is written. "call sites" is code, not a count.
awk -F: '{ t = tolower($0); sub(/^[^:]*:[^:]*:/, "", t)
  if (match(t, /(^|[^a-z0-9])(~ ?[0-9]+|[0-9]+|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|sixty|hundred|dozens?)( [a-z0-9-]+){0,3} sites([^a-z]|$)/)) {
    m = substr(t, RSTART, RLENGTH); if (m !~ /call sites/) print } }' "$TMPD/lines" >> "$TMPD/hard"
if [ -n "$SITE" ]; then grep -F -- "$SITE" "$TMPD/lines" | grep -E '^[^:]*:[^:]*:' >> "$TMPD/hard" || true; fi
sort -u -t: -k1,1 -k2,2n "$TMPD/hard" > "$TMPD/hard.u"

: > "$TMPD/soft"
if [ -n "$SOFT" ]; then
  grep -i -E '^[^:]*:[^:]*:.*(this site|on the site|the site.s )' "$TMPD/lines" | sort -u -t: -k1,1 -k2,2n > "$TMPD/soft"
fi

trim() { sed -E 's/^([^:]*:[^:]*:)[[:space:]]*/\1 /' | cut -c1-160; }
NH=$(grep -c . "$TMPD/hard.u")
NS=$(grep -c . "$TMPD/soft")
trim < "$TMPD/hard.u" | sed 's/^/SITE-REF /'
trim < "$TMPD/soft"   | sed 's/^/SITE-REF? /'

if [ "$NH" -gt 0 ]; then
  printf 'SITE-REFS %s: %s hard hit(s) — a package runs on many sites; remove the reference (tokens: %s, host paths, site counts)\n' "$REL" "$NH" "${WORDS:-none}"
  exit 3
fi
if [ "$NS" -gt 0 ]; then
  printf 'SITE-REFS %s: clean — %s "this site" phrasing(s) to consider rewording\n' "$REL" "$NS"
else
  printf 'SITE-REFS %s: clean\n' "$REL"
fi
exit 0
