#!/usr/bin/env bash
# Drupal pipeline mechanical verification — the deterministic half of a ticket's verify.
#
# Why this exists: measured on wps (2026-08-28), a verifier subagent spent 44–69 model
# turns and 3.4–5 minutes per ticket, of which about one minute was shell — the lint gate
# plus the unit gate's stash → red → restore → green → suite sequence, the same six
# commands every ticket, improvised slightly differently each time. This script is that
# sequence written once. The verifier subagent runs it, reads the summary it prints, and
# spends its turns on what needs judgement: Red evidence, over-implementation, the
# acceptance criteria, the config and visual gates, the pre-commit phase.
#
# What it decides on its own:
#   GATE lint  — entirely, per gates/lint.md: the changed PHP files of every target
#                repository through phpcs and phpstan, site-relative, from the site root.
#   unit       — the mechanical half of gates/unit.md §2: with the implementation stashed
#                the new tests must fail; restored, they must pass; the target suite must
#                pass. It never prints "GATE unit:" — that line is the verifier's, after
#                §1 (Red evidence) and §3 (over-implementation).
# What it never touches: the ticket file, a commit, the config export, a browser, a build.
#
# Mutagen: a DDEV site with `mutagen_enabled: true` in .ddev/config.yaml copies the host
# tree into the container asynchronously, so a container command issued straight after
# the tree changed can run the previous file state. Seen on wps (2026-08-28): a red run
# reported green, a green run reported red, and the suite — run last, after the copy had
# caught up — passed. On such a site the script runs `ddev mutagen sync` before the lint
# tools, after the stash and after the restore; a sync that fails ends the run with exit 1,
# because nothing run against a stale tree can be trusted.
#
# Usage:
#   verify.sh --repo=<path> [--repo=<path> ...] --tier=<lint|unit|config|visual> \
#             --log=<file> [--ticket=<NN>] [--attempt=<n>] [--site=<root>]
#
#   --repo     a target repository, relative to the site root or absolute; repeatable.
#              Changed files are read from `git status` inside each one, never from a
#              claim. Pipeline workspace paths (CONTEXT.md, docs/adr/, and in the site
#              repo docs/plans/, docs/improvements/, .claude/) are ignored.
#   --tier     the ticket's tier. lint runs for every tier; unit adds the red/green/suite
#              mechanics; config and visual run lint only and say what is left to do.
#   --log      the verify log: created or appended to, every tool's full output. Stdout is
#              the summary — a verifier reads that, and opens the log only for a FAIL.
#   --site     the site root. Default: $CLAUDE_PROJECT_DIR, else the nearest ancestor of
#              the working directory holding .claude/ — the same rule as discover-phases.sh.
#
# Exit codes:
#   0  everything the script ran passed — the verifier still judges the rest
#   1  runtime error: site, contract or repository unresolvable, a contract command that
#      cannot run — or the working tree could not be restored after the stash, which is
#      printed loudly with the stash to recover from and must be fixed by hand — or a
#      Mutagen sync failed (the tree is restored first)
#   2  bad arguments
#   3  a mechanical check failed: GATE lint FAIL, or a unit red/green/suite step
#
# Conventions: bash 3.2, LC_ALL=C, BSD tools, every path quoted. Gate commands come from
# the site contract's Gates table and run from the site root with site-relative paths —
# `ddev exec` runs inside the container at the site root, where host-absolute paths do
# not exist.

set -o pipefail
export LC_ALL=C

PROG="verify"
VALID_TIERS="lint unit config visual"
PHP_EXTS="php module inc install theme profile engine"
PHPCS_EXTENSIONS="php,module/php,inc/php,install/php,theme/php,profile/php,engine/php"

REPOS=()
TIER=""
LOG=""
TICKET="?"
ATTEMPT="?"
SITE_OPT=""

warn() { printf '%s: warning: %s\n' "$PROG" "$1" >&2; }
err()  { printf '%s: error: %s\n'   "$PROG" "$1" >&2; }

usage() {
  cat <<'EOF'
verify.sh — run a ticket's mechanical verification and print a summary.

  --repo=<path>     A target repository (site-relative or absolute). Repeatable.
  --tier=<tier>     lint | unit | config | visual. lint always runs; unit adds the
                    stash → red → restore → green → suite sequence.
  --log=<file>      The verify log. Full tool output goes here; stdout is a summary.
  --ticket=<NN>     Ticket number, for the log header and stash message.
  --attempt=<n>     Attempt number, likewise.
  --site=<root>     Site root; default $CLAUDE_PROJECT_DIR, else resolved from the cwd.
  -h, --help        Show this help.

Exit codes: 0 all mechanical checks passed, 1 runtime error, 2 bad arguments,
            3 a mechanical check failed.
EOF
}

is_valid_tier() {
  case " $VALID_TIERS " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

while [ $# -gt 0 ]; do
  case "$1" in
    --repo=*)
      [ -n "${1#*=}" ] || { err "--repo requires a value"; exit 2; }
      REPOS[${#REPOS[@]}]="${1#*=}"
      ;;
    --tier=*)
      TIER="${1#*=}"
      if ! is_valid_tier "$TIER"; then
        err "unknown tier '$TIER'"
        err "  valid tiers: $VALID_TIERS"
        exit 2
      fi
      ;;
    --log=*)     LOG="${1#*=}" ;;
    --ticket=*)  TICKET="${1#*=}" ;;
    --attempt=*) ATTEMPT="${1#*=}" ;;
    --site=*)    SITE_OPT="${1#*=}" ;;
    --repo|--tier|--log|--ticket|--attempt|--site)
      err "$1 must be given as $1=<value>, not as two arguments"
      exit 2
      ;;
    -h|--help) usage; exit 0 ;;
    *)
      err "unknown argument '$1'"
      exit 2
      ;;
  esac
  shift
done

[ "${#REPOS[@]}" -gt 0 ] || { err "at least one --repo=<path> is required"; exit 2; }
[ -n "$TIER" ] || { err "--tier=<tier> is required"; exit 2; }
[ -n "$LOG" ]  || { err "--log=<file> is required"; exit 2; }

# ---------------------------------------------------------------------------
# Site root, contract, repositories
# ---------------------------------------------------------------------------

phys() { ( cd "$1" 2>/dev/null && pwd -P ) || printf '%s' "$1"; }

resolve_site_dir() {
  if [ -n "$SITE_OPT" ]; then
    [ -d "$SITE_OPT" ] || return 2
    phys "$SITE_OPT"; printf '\n'
    return 0
  fi
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
    [ -d "$CLAUDE_PROJECT_DIR" ] || return 2
    phys "$CLAUDE_PROJECT_DIR"; printf '\n'
    return 0
  fi
  local start home_boundary dir
  start="$(cd "$PWD" 2>/dev/null && pwd -P)" || start="$PWD"
  home_boundary=""
  if [ -n "${HOME:-}" ]; then
    home_boundary="$(cd "$HOME" 2>/dev/null && pwd -P)" || home_boundary="$HOME"
  fi
  dir="$start"
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    if [ -n "$home_boundary" ] && [ "$dir" = "$home_boundary" ]; then
      break
    fi
    if [ -d "$dir/.claude" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done
  return 1
}

SITE="$(resolve_site_dir)"
RESOLVE_STATUS=$?
if [ "$RESOLVE_STATUS" -eq 2 ]; then
  err "the site root given is not a directory: '${SITE_OPT:-$CLAUDE_PROJECT_DIR}'"
  exit 1
elif [ "$RESOLVE_STATUS" -ne 0 ]; then
  err "cannot determine the site root from '$PWD'"
  err "  no ancestor holds a .claude/ directory; pass --site=<root> or set CLAUDE_PROJECT_DIR"
  exit 1
fi

CONTRACT="$SITE/.claude/drupal.md"
if [ ! -f "$CONTRACT" ]; then
  err "no site contract at '$CONTRACT' — run /drupal-setup first"
  exit 1
fi

# Every repository: absolute physical path, its site-relative form, and proof that the
# path IS a repository root rather than a directory inside one — a stash issued from a
# subdirectory would still stash the whole repository, which is not what was asked.
REPO_ABS=()
REPO_REL=()
i=0
while [ "$i" -lt "${#REPOS[@]}" ]; do
  r="${REPOS[$i]}"
  case "$r" in
    /*) abs="$(phys "$r")" ;;
    .)  abs="$SITE" ;;
    *)  abs="$(phys "$SITE/${r#./}")" ;;
  esac
  if [ ! -d "$abs" ]; then
    err "repository '$r' is not a directory"
    exit 1
  fi
  top="$(git -C "$abs" rev-parse --show-toplevel 2>/dev/null)" || top=""
  if [ -z "$top" ] || [ "$(phys "$top")" != "$abs" ]; then
    err "repository '$r' is not the root of a git repository (top: '${top:-none}')"
    exit 1
  fi
  if [ "$abs" = "$SITE" ]; then
    rel="."
  else
    case "$abs" in
      "$SITE"/*) rel="${abs#"$SITE"/}" ;;
      *)
        err "repository '$r' lies outside the site root '$SITE'"
        exit 1
        ;;
    esac
  fi
  REPO_ABS[$i]="$abs"
  REPO_REL[$i]="$rel"
  i=$((i + 1))
done

# ---------------------------------------------------------------------------
# Log and command helpers
# ---------------------------------------------------------------------------

mkdir -p "$(dirname "$LOG")" || { err "cannot create the log directory for '$LOG'"; exit 1; }
: >> "$LOG" || { err "cannot write the log '$LOG'"; exit 1; }

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/verify.XXXXXX")" || { err "mktemp failed"; exit 1; }

log()     { printf '%s\n' "$*" >> "$LOG"; }
section() { printf '\n--- %s ---\n' "$1" >> "$LOG"; }

SUMMARY="$TMPD/summary"
: > "$SUMMARY"
say() { printf '%s\n' "$*"; printf '%s\n' "$*" >> "$SUMMARY"; }

ESC="$(printf '\033')"
strip_ansi() { sed "s/$ESC\[[0-9;]*[A-Za-z]//g"; }

# run_cmd <outfile> <command string> — runs in the site root through bash so the
# contract's command is honoured verbatim; output to <outfile> and the log; returns the
# command's status.
run_cmd() {
  local out="$1" cmd="$2" status
  log "\$ $cmd"
  ( cd "$SITE" && bash -c "$cmd" ) > "$out" 2>&1
  status=$?
  strip_ansi < "$out" >> "$LOG"
  log "exit=$status"
  return $status
}

# Mutagen (see the header): when the site's DDEV config enables it, the container's copy
# of the tree is forced level with the host before anything that must see a change runs.
MUTAGEN=""
if [ -f "$SITE/.ddev/config.yaml" ] \
  && grep -Eq '^[[:space:]]*mutagen_enabled:[[:space:]]*true[[:space:]]*$' "$SITE/.ddev/config.yaml"; then
  MUTAGEN=1
fi

sync_tree() { # <when> — returns 1 when the sync failed; the caller restores and exits 1
  [ -n "$MUTAGEN" ] || return 0
  section "ddev mutagen sync ($1)"
  if ( cd "$SITE" && ddev mutagen sync ) >> "$LOG" 2>&1; then
    log "mutagen: synced"
    return 0
  fi
  err "ddev mutagen sync failed ($1) — the container may be running a stale tree; see the log"
  say "SYNC FAILED — ddev mutagen sync ($1) failed; nothing run against a stale tree can be trusted"
  return 1
}

excerpt() { # <file> [lines] — first N lines of a tool's output, ANSI stripped, indented
  local n="${2:-30}"
  strip_ansi < "$1" | sed '/^[[:space:]]*$/d' | head -n "$n" | sed 's/^/    /'
}

quote_all() { # words -> one shell-quoted string
  local q="" w
  for w in "$@"; do
    q="$q $(printf '%q' "$w")"
  done
  printf '%s' "${q# }"
}

# with_files <command> <quoted files> — substitute {files} or {path} into FULL; if the
# command has neither, it takes no file list (GrumPHP style), runs as given, and NOFILES
# is set. Results travel through globals, not a subshell, so NOFILES survives.
NOFILES=""
FULL=""
with_files() {
  local cmd="$1" files="$2"
  NOFILES=""
  case "$cmd" in
    *"{files}"*) FULL="${cmd//"{files}"/$files}" ;;
    *"{path}"*)  FULL="${cmd//"{path}"/$files}" ;;
    *) NOFILES=1; FULL="$cmd" ;;
  esac
}

# gate_row <name> -> "<available>\t<command>" from the contract's Gates table
gate_row() {
  awk -v name="$1" '
    BEGIN { FS = "|" }
    /^[[:space:]]*\|/ {
      n = $2; gsub(/^[ \t]+|[ \t]+$/, "", n)
      if (tolower(n) == name) {
        a = $3; gsub(/[ \t*_]/, "", a); a = tolower(a)
        c = $4; gsub(/^[ \t]+|[ \t]+$/, "", c); gsub(/`/, "", c)
        print a "\t" c
        exit
      }
    }' "$CONTRACT"
}

# gate_reason <name> -> the contract's prose line for that gate, "**name:** ..."
gate_reason() {
  sed -n "s/^\*\*$1:\*\*[[:space:]]*//p" "$CONTRACT" | head -n 1 | sed 's/[[:space:]]*\.$//'
}

# neon_list <file> <key> -> the items of "key:" as a list, one per line, ./ stripped.
# Indentation-aware so a following key at the same depth ends the block, and nested keys
# (excludePaths: analyseAndScan:) are walked into.
neon_list() {
  awk -v key="$2" '
    function indent(s) { match(s, /^[ \t]*/); return RLENGTH }
    $0 ~ "^[ \t]*" key ":[ \t]*$" { inblk = 1; base = indent($0); next }
    inblk {
      if ($0 ~ /^[ \t]*$/) next
      if ($0 ~ /^[ \t]*-[ \t]/) {
        if (indent($0) >= base) {
          s = $0; sub(/^[ \t]*-[ \t]*/, "", s)
          gsub(/^[ \t]+|[ \t]+$/, "", s); gsub(/^["\047]|["\047]$/, "", s)
          sub(/^%currentWorkingDirectory%\//, "", s); sub(/^\.\//, "", s)
          print s
        }
        next
      }
      if (indent($0) > base) next
      inblk = 0
    }' "$1"
}

# ---------------------------------------------------------------------------
# Changed files per repository
# ---------------------------------------------------------------------------

is_workspace() { # <repo-rel> <path-in-repo>
  case "$2" in
    CONTEXT.md|docs/adr|docs/adr/*) return 0 ;;
  esac
  if [ "$1" = "." ]; then
    case "$2" in
      docs/plans|docs/plans/*|docs/improvements|docs/improvements/*|.claude|.claude/*) return 0 ;;
    esac
  fi
  return 1
}

has_php_ext() {
  local ext
  case "$1" in *.*) ext="${1##*.}" ;; *) return 1 ;; esac
  case " $PHP_EXTS " in *" $ext "*) return 0 ;; *) return 1 ;; esac
}

is_test_path() {
  case "$1" in tests/*|*/tests/*) return 0 ;; *) return 1 ;; esac
}

# Per repository: CHANGED_<i> (repo-relative, one per line), plus site-relative lists.
LINT_FILES=()      # site-relative PHP files
TEST_FILES=()      # site-relative *Test.php files
TEST_REPOS=()      # repo index of each TEST_FILES entry
IMPL_COUNT=()      # per repo: number of implementation paths
i=0
while [ "$i" -lt "${#REPO_ABS[@]}" ]; do
  abs="${REPO_ABS[$i]}"; rel="${REPO_REL[$i]}"
  section "git -C $rel status --porcelain --untracked-files=all"
  git -C "$abs" status --porcelain --untracked-files=all > "$TMPD/status.$i" 2>>"$LOG" \
    || { err "git status failed in '$rel'"; exit 1; }
  cat "$TMPD/status.$i" >> "$LOG"
  : > "$TMPD/impl.$i"
  : > "$TMPD/tests.$i"
  n_changed=0; n_tests=0; n_impl=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    xy="${line:0:2}"
    path="${line:3}"
    case "$path" in *" -> "*) path="${path##* -> }" ;; esac
    path="${path#\"}"; path="${path%\"}"
    case "$xy" in
      *D*) continue ;;   # a deletion has nothing to lint or test
    esac
    is_workspace "$rel" "$path" && continue
    n_changed=$((n_changed + 1))
    if [ "$rel" = "." ]; then site_path="$path"; else site_path="$rel/$path"; fi
    if has_php_ext "$path"; then
      LINT_FILES[${#LINT_FILES[@]}]="$site_path"
    fi
    if is_test_path "$path"; then
      n_tests=$((n_tests + 1))
      printf '%s\n' "$path" >> "$TMPD/tests.$i"
      case "$path" in
        *Test.php)
          TEST_FILES[${#TEST_FILES[@]}]="$site_path"
          TEST_REPOS[${#TEST_REPOS[@]}]="$i"
          ;;
      esac
    else
      n_impl=$((n_impl + 1))
      printf '%s\n' "$path" >> "$TMPD/impl.$i"
    fi
  done < "$TMPD/status.$i"
  IMPL_COUNT[$i]="$n_impl"
  say "REPO $rel: $n_changed changed paths ($n_tests under tests/, $n_impl implementation)"
  i=$((i + 1))
done

# ---------------------------------------------------------------------------
# Header
# ---------------------------------------------------------------------------

STAMP="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
log ""
log "=== VERIFY $TICKET — attempt $ATTEMPT — $STAMP — verify.sh ==="
log "site: $SITE"
log "tier: $TIER"
say "VERIFY $TICKET attempt $ATTEMPT — tier $TIER — site $SITE"

# The tree as the implementer left it, seen by the container before any tool runs. The
# summary says so once, so a verifier reading it knows the stale-read hazard is handled.
[ -z "$MUTAGEN" ] || say "MUTAGEN: enabled — synced before lint, after the stash push and after the stash pop"
sync_tree "before lint" || exit 1

# ---------------------------------------------------------------------------
# GATE lint
# ---------------------------------------------------------------------------

LINT_RESULT=""
LINT_NOTES=""
LINT_FAIL=""
add_note() { if [ -n "$LINT_NOTES" ]; then LINT_NOTES="$LINT_NOTES; $1"; else LINT_NOTES="$1"; fi; }
add_fail() { if [ -n "$LINT_FAIL" ]; then LINT_FAIL="$LINT_FAIL; $1"; else LINT_FAIL="$1"; fi; }

section "GATE lint"
if [ "${#LINT_FILES[@]}" -eq 0 ]; then
  say "LINT files: none — no PHP changed"
  LINT_RESULT="GATE lint: PASS — no PHP files changed"
else
  shown=""
  n=0
  for f in "${LINT_FILES[@]}"; do
    n=$((n + 1))
    if [ "$n" -le 8 ]; then shown="$shown $f"; fi
  done
  if [ "$n" -gt 8 ]; then shown="$shown +$((n - 8)) more"; fi
  say "LINT files: $n —${shown}"
  FILES_Q="$(quote_all "${LINT_FILES[@]}")"

  # --- phpcs -----------------------------------------------------------------
  row="$(gate_row phpcs)"
  avail="${row%%	*}"; cmd="${row#*	}"
  if [ -z "$row" ] || [ "$avail" != "yes" ]; then
    reason="$(gate_reason phpcs)"
    LINT_RESULT="GATE lint: SKIP — phpcs is not available on this site: ${reason:-no phpcs row in the contract}"
  else
    # phpcs checks only files whose extension it recognises, even when the file is named
    # on the command line: a bare run on a .module file processes nothing and exits 0.
    case "$cmd" in
      *phpcs*)
        case "$cmd" in
          *--extensions*) ;;
          *) rep="--extensions=$PHPCS_EXTENSIONS {files}"; cmd="${cmd//"{files}"/$rep}" ;;
        esac
        ;;
    esac
    with_files "$cmd" "$FILES_Q"; full="$FULL"
    [ -n "$NOFILES" ] && add_note "phpcs: the contract's command takes no file list; ran as given"
    section "phpcs"
    if run_cmd "$TMPD/phpcs.out" "$full"; then
      say "phpcs: OK"
    else
      st=$?
      errors="$(sed -n 's/.*FOUND \([0-9][0-9]*\) ERROR.*/\1/p' "$TMPD/phpcs.out" | awk '{ s += $1 } END { print s + 0 }')"
      warnings="$(sed -n 's/.*AND \([0-9][0-9]*\) WARNING.*/\1/p' "$TMPD/phpcs.out" | awk '{ s += $1 } END { print s + 0 }')"
      files="$(grep -c '^FILE: ' "$TMPD/phpcs.out" 2>/dev/null || true)"
      if [ "$files" -gt 0 ] 2>/dev/null; then
        add_fail "phpcs: $errors errors, $warnings warnings in $files files"
      else
        add_fail "phpcs: exit $st"
      fi
      say "phpcs: FAIL (exit $st)"
      excerpt "$TMPD/phpcs.out" 30
    fi
  fi

  # --- phpstan ---------------------------------------------------------------
  if [ -z "$LINT_RESULT" ]; then
    row="$(gate_row phpstan)"
    avail="${row%%	*}"; cmd="${row#*	}"
    if [ -z "$row" ] || [ "$avail" != "yes" ]; then
      reason="$(gate_reason phpstan)"
      add_note "phpstan skipped: ${reason:-not available per the contract}"
      say "phpstan: skipped per the contract"
    else
      # A file under phpstan's excludePaths is not analysed even when named: phpstan
      # refuses the whole call when every named file is excluded and silently drops the
      # excluded ones otherwise. Drop them here and say so.
      cfg=""
      case "$cmd" in
        *--configuration=*) cfg="${cmd#*--configuration=}"; cfg="${cfg%% *}" ;;
        *--configuration\ *) cfg="${cmd#*--configuration }"; cfg="${cfg%% *}" ;;
        *" -c "*) cfg="${cmd#* -c }"; cfg="${cfg%% *}" ;;
      esac
      if [ -z "$cfg" ]; then
        for c in phpstan.neon phpstan.neon.dist phpstan.dist.neon; do
          [ -f "$SITE/$c" ] && { cfg="$c"; break; }
        done
      fi
      STAN_FILES=()
      excluded=""
      if [ -n "$cfg" ] && [ -f "$SITE/$cfg" ]; then
        neon_list "$SITE/$cfg" excludePaths > "$TMPD/exclude"
        for f in "${LINT_FILES[@]}"; do
          hit=""
          while IFS= read -r ex; do
            [ -n "$ex" ] || continue
            case "$f" in "$ex"|"$ex"/*) hit=1; break ;; esac
          done < "$TMPD/exclude"
          if [ -n "$hit" ]; then excluded="$excluded $f"; else STAN_FILES[${#STAN_FILES[@]}]="$f"; fi
        done
      else
        STAN_FILES=("${LINT_FILES[@]}")
      fi
      if [ -n "$excluded" ]; then
        add_note "phpstan skipped by ${cfg:-phpstan.neon} excludePaths:${excluded}"
      fi
      if [ "${#STAN_FILES[@]}" -eq 0 ]; then
        say "phpstan: nothing to analyse — every changed PHP file is under excludePaths"
      else
        case "$cmd" in
          *phpstan*)
            case "$cmd" in
              *--no-progress*) ;;
              *) rep="--no-progress {files}"; cmd="${cmd//"{files}"/$rep}" ;;
            esac
            ;;
        esac
        with_files "$cmd" "$(quote_all "${STAN_FILES[@]}")"; full="$FULL"
        [ -n "$NOFILES" ] && add_note "phpstan: the contract's command takes no file list; ran as given"
        section "phpstan"
        if run_cmd "$TMPD/phpstan.out" "$full"; then
          say "phpstan: OK"
        else
          st=$?
          if grep -q 'No files found to analyse' "$TMPD/phpstan.out"; then
            add_note "phpstan found no analysable file among the changed ones (excluded by its configuration)"
            say "phpstan: no files found to analyse — treated as an exclusion, not a failure"
          else
            count="$(strip_ansi < "$TMPD/phpstan.out" | sed -n 's/.*Found \([0-9][0-9]*\) error.*/\1/p' | head -n 1)"
            add_fail "phpstan: ${count:-?} errors"
            say "phpstan: FAIL (exit $st)"
            excerpt "$TMPD/phpstan.out" 40
          fi
        fi
      fi
    fi
  fi

  if [ -z "$LINT_RESULT" ]; then
    if [ -n "$LINT_FAIL" ]; then
      LINT_RESULT="GATE lint: FAIL — $LINT_FAIL"
    elif [ -n "$LINT_NOTES" ]; then
      LINT_RESULT="GATE lint: PASS — $LINT_NOTES"
    else
      LINT_RESULT="GATE lint: PASS"
    fi
  fi
fi
log "$LINT_RESULT"
say "$LINT_RESULT"

MECH_STATUS=0
case "$LINT_RESULT" in "GATE lint: FAIL"*) MECH_STATUS=3 ;; esac

# ---------------------------------------------------------------------------
# unit — the mechanical half of gates/unit.md §2
# ---------------------------------------------------------------------------

STASHED=()   # repo indexes currently holding a verify.sh stash, in stash order
restore_all() {
  # Pop in reverse order; any failure is loud and leaves the stash for a human.
  local k idx abs rel
  k="${#STASHED[@]}"
  while [ "$k" -gt 0 ]; do
    k=$((k - 1))
    idx="${STASHED[$k]}"; abs="${REPO_ABS[$idx]}"; rel="${REPO_REL[$idx]}"
    section "git -C $rel stash pop"
    if git -C "$abs" stash pop --index >> "$LOG" 2>&1; then
      git -C "$abs" status --porcelain --untracked-files=all > "$TMPD/after.$idx" 2>>"$LOG"
      if cmp -s "$TMPD/status.$idx" "$TMPD/after.$idx"; then
        log "restored: tree identical to before the stash"
      else
        err "TREE NOT RESTORED in '$rel': git status differs from before the stash"
        err "  before/after are in the log; check 'git -C $rel status' and 'git -C $rel stash list'"
        say "RESTORE FAILED in $rel — see stderr; do not continue this ticket until the tree is right"
        RESTORE_FAILED=1
      fi
    else
      err "STASH POP FAILED in '$rel' — the implementation is still in 'git -C $rel stash list'"
      err "  resolve by hand: git -C $rel stash pop"
      say "RESTORE FAILED in $rel — the implementation sits in stash@{0}; fix by hand before anything else"
      RESTORE_FAILED=1
    fi
    unset "STASHED[$k]"
  done
  STASHED=()
}
RESTORE_FAILED=""
on_exit() {
  if [ "${#STASHED[@]}" -gt 0 ]; then
    err "interrupted with the implementation stashed — restoring"
    restore_all
  fi
  rm -rf "$TMPD"
}
trap on_exit EXIT

phpunit_summary() { # <outfile> -> the last summary line phpunit printed
  strip_ansi < "$1" | grep -E '^(OK \(|OK, but|Tests: |ERRORS!|FAILURES!|WARNINGS!|No tests executed)' | tail -n 1
}

UNIT_FAIL=""
unit_fail() { [ -n "$UNIT_FAIL" ] || UNIT_FAIL="$1"; MECH_STATUS=3; }

if [ "$TIER" = "unit" ]; then
  section "unit (mechanical)"
  row="$(gate_row phpunit)"
  avail="${row%%	*}"; pcmd="${row#*	}"
  if [ -z "$row" ] || [ "$avail" != "yes" ]; then
    reason="$(gate_reason phpunit)"
    line="UNIT mechanical: FAIL — this site has no phpunit configuration (${reason:-no phpunit row}); the ticket should not carry tier: unit"
    log "$line"; say "$line"
    MECH_STATUS=3
  elif [ "${#TEST_FILES[@]}" -eq 0 ]; then
    line="UNIT mechanical: FAIL — no *Test.php changed under tests/ in any target repository"
    log "$line"; say "$line"
    MECH_STATUS=3
  else
    # Which repositories hold implementation to stash
    total_impl=0
    i=0
    while [ "$i" -lt "${#REPO_ABS[@]}" ]; do
      total_impl=$((total_impl + ${IMPL_COUNT[$i]}))
      i=$((i + 1))
    done

    run_phpunit() { # <outfile> <site-relative path>
      local full
      with_files "$pcmd" "$(quote_all "$2")"; full="$FULL"
      if [ -n "$NOFILES" ]; then full="$pcmd $(quote_all "$2")"; fi
      run_cmd "$1" "$full"
    }

    # --- red -----------------------------------------------------------------
    if [ "$total_impl" -eq 0 ]; then
      line="UNIT red: NOT APPLICABLE — no implementation path changed; a test-only change cannot be observed red (judge from the Red evidence)"
      log "$line"; say "$line"
    else
      i=0
      while [ "$i" -lt "${#REPO_ABS[@]}" ]; do
        if [ "${IMPL_COUNT[$i]}" -gt 0 ]; then
          abs="${REPO_ABS[$i]}"; rel="${REPO_REL[$i]}"
          IMPL=()
          while IFS= read -r p; do [ -n "$p" ] && IMPL[${#IMPL[@]}]="$p"; done < "$TMPD/impl.$i"
          section "git -C $rel stash push --include-untracked -- (implementation only)"
          log "paths: ${IMPL[*]}"
          if ! git -C "$abs" stash push --include-untracked -m "verify.sh ticket $TICKET attempt $ATTEMPT" -- "${IMPL[@]}" >> "$LOG" 2>&1; then
            err "git stash failed in '$rel' — see the log"
            say "UNIT red: could not stash the implementation in $rel"
            exit 1
          fi
          STASHED[${#STASHED[@]}]="$i"
          # Prove the implementation left the tree; a pathspec that missed a file would
          # make the red run meaningless.
          git -C "$abs" status --porcelain --untracked-files=all > "$TMPD/stashed.$i" 2>>"$LOG"
          left=""
          for p in "${IMPL[@]}"; do
            if grep -F -- " $p" "$TMPD/stashed.$i" | grep -qv '^.D'; then left="$left $p"; fi
          done
          if [ -n "$left" ]; then
            err "implementation still in the tree after the stash in '$rel':$left"
            say "UNIT red: could not separate the implementation from the tests in $rel"
            restore_all
            exit 1
          fi
        fi
        i=$((i + 1))
      done

      # One sync after every stash: the red runs must see the reverted tree.
      if ! sync_tree "after stash push"; then
        restore_all
        exit 1
      fi

      k=0
      while [ "$k" -lt "${#TEST_FILES[@]}" ]; do
        t="${TEST_FILES[$k]}"
        section "red: $t (implementation stashed)"
        if run_phpunit "$TMPD/red.$k" "$t"; then
          line="UNIT red: FAIL — $t passes with the implementation reverted"
          unit_fail "$t passes with the implementation reverted"
        else
          if grep -Eq 'Cannot open file|Could not read|No tests executed' "$TMPD/red.$k"; then
            line="UNIT red: FAIL — phpunit did not run $t: $(phpunit_summary "$TMPD/red.$k")"
            unit_fail "phpunit did not run $t"
          else
            line="UNIT red: OK — $t fails without the implementation ($(phpunit_summary "$TMPD/red.$k"))"
          fi
        fi
        log "$line"; say "$line"
        k=$((k + 1))
      done

      restore_all
      if [ -n "$RESTORE_FAILED" ]; then
        exit 1
      fi
      # And after the restore: the green runs must see the implementation again.
      sync_tree "after stash pop" || exit 1
    fi

    # --- green ---------------------------------------------------------------
    k=0
    while [ "$k" -lt "${#TEST_FILES[@]}" ]; do
      t="${TEST_FILES[$k]}"
      section "green: $t"
      if run_phpunit "$TMPD/green.$k" "$t"; then
        line="UNIT green: OK — $t ($(phpunit_summary "$TMPD/green.$k"))"
        log "$line"; say "$line"
      else
        line="UNIT green: FAIL — $t fails with the implementation in place ($(phpunit_summary "$TMPD/green.$k"))"
        log "$line"; say "$line"
        excerpt "$TMPD/green.$k" 30
        unit_fail "$t fails with the implementation in place"
      fi
      k=$((k + 1))
    done

    # --- suite ---------------------------------------------------------------
    # One run per distinct tests/src ancestor, so a ticket touching two modules' tests
    # runs both suites and nothing else.
    : > "$TMPD/suites"
    for t in "${TEST_FILES[@]}"; do
      case "$t" in
        */tests/src/*) s="${t%%/tests/src/*}/tests/src" ;;
        tests/src/*)   s="tests/src" ;;
        *)             s="$(dirname "$t")" ;;
      esac
      printf '%s\n' "$s" >> "$TMPD/suites"
    done
    sort -u "$TMPD/suites" > "$TMPD/suites.u"
    n_suites=0
    while IFS= read -r s; do
      [ -n "$s" ] || continue
      n_suites=$((n_suites + 1))
      section "suite: $s"
      if run_phpunit "$TMPD/suite.$n_suites" "$s"; then
        line="UNIT suite: OK — $s ($(phpunit_summary "$TMPD/suite.$n_suites"))"
        log "$line"; say "$line"
      else
        line="UNIT suite: FAIL — $s ($(phpunit_summary "$TMPD/suite.$n_suites"))"
        log "$line"; say "$line"
        excerpt "$TMPD/suite.$n_suites" 30
        unit_fail "the target suite $s fails"
      fi
    done < "$TMPD/suites.u"

    if [ -n "$UNIT_FAIL" ]; then
      line="UNIT mechanical: FAIL — $UNIT_FAIL"
    elif [ "$total_impl" -eq 0 ]; then
      line="UNIT mechanical: PASS — test-only change: ${#TEST_FILES[@]} test file(s) green, $n_suites suite(s) green; red not applicable"
    else
      line="UNIT mechanical: PASS — ${#TEST_FILES[@]} test file(s) red without the implementation, green with it; $n_suites suite(s) green"
    fi
    log "$line"; say "$line"
    say "JUDGE: gates/unit.md §1 — Red evidence recorded in the ticket for every requirement; §3 — over-implementation. Then emit the GATE unit line."
  fi
fi

case "$TIER" in
  config|visual)
    say "NEXT: GATE $TIER is not mechanical — follow gates/$TIER.md by hand, then the pre-commit phase"
    ;;
esac

# ---------------------------------------------------------------------------
# Close
# ---------------------------------------------------------------------------

section "summary"
cat "$SUMMARY" >> "$LOG"
log "verify.sh exit=$MECH_STATUS"
printf 'LOG: %s\n' "$LOG"
exit "$MECH_STATUS"
