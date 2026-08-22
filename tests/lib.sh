#!/usr/bin/env bash
# Shared assertions and fixture helpers for the drupal-pipeline test suite.
#
# Ported from markshust/hcf's tests/lib.sh. Zero dependencies beyond
# bash/awk/sed/sort/grep, and must run under bash 3.2 (stock macOS /bin/bash)
# as well as modern Linux bash.

TESTS_RUN=0
TESTS_FAILED=0

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FIXTURES="$REPO_ROOT/tests/fixtures"
SCRIPT_SRC="$REPO_ROOT/.claude/skills/drupal-run/discover-phases.sh"

# Every invocation runs through here. The suite executes inside a Claude Code
# session where CLAUDE_PROJECT_DIR may be exported; if it leaked in, the script
# would resolve a real site instead of the fixture sandbox and the tests would
# silently test the wrong thing. HOME is redirected for the same reason — the
# global source is $HOME/.claude, and the developer's own one must never
# participate.
#
#   run_script <pipeline-root> <home> <site> [args...]
run_script() {
  local pipeline_root="$1"; shift
  local home_dir="$1"; shift
  local site_dir="$1"; shift
  env HOME="$home_dir" CLAUDE_PROJECT_DIR="$site_dir" \
    "$pipeline_root/discover-phases.sh" "$@"
}

# Like run_script, but with CLAUDE_PROJECT_DIR unset, so the site is resolved
# from the working directory instead. That path is how the script actually runs
# from a skill — CLAUDE_PROJECT_DIR is not exported to a skill's Bash calls —
# and run_script always setting it is why the equivalent bug in HCF went
# unnoticed. Callers set the cwd.
#
#   run_script_cwd <pipeline-root> <home> [args...]
run_script_cwd() {
  local pipeline_root="$1"; shift
  local home_dir="$1"; shift
  # -u must precede the assignment: `env VAR=x -u FOO cmd` makes `-u` the
  # utility on macOS, and the script never runs at all.
  env -u CLAUDE_PROJECT_DIR HOME="$home_dir" \
    "$pipeline_root/discover-phases.sh" "$@"
}

# Build a throwaway pipeline root: a copy of the real script plus a gates/ dir
# composed from the named fixtures. The script self-locates from
# ${BASH_SOURCE[0]}, so copying it in is how tests point it at fixture gates —
# there is deliberately no --gates flag to override that path.
#
#   make_pipeline_root <dest> [fixture-file ...]
make_pipeline_root() {
  local dest="$1"; shift
  mkdir -p "$dest/gates"
  cp "$SCRIPT_SRC" "$dest/discover-phases.sh"
  chmod +x "$dest/discover-phases.sh"
  local f
  for f in "$@"; do
    cp "$FIXTURES/$f" "$dest/gates/"
  done
  printf '%s' "$dest"
}

#   make_claude_dir <dest>  -> a root holding an empty .claude/
make_claude_dir() {
  mkdir -p "$1/.claude"
  printf '%s' "$1"
}

#   put_agent <root> <fixture-file ...>   -> <root>/.claude/agents/
put_agent() {
  local root="$1"; shift
  mkdir -p "$root/.claude/agents"
  local f
  for f in "$@"; do
    cp "$FIXTURES/$f" "$root/.claude/agents/"
  done
}

#   put_skill <root> <skill-name> <fixture-file>  -> <root>/.claude/skills/<name>/SKILL.md
put_skill() {
  local root="$1" name="$2" fixture="$3"
  mkdir -p "$root/.claude/skills/$name"
  cp "$FIXTURES/$fixture" "$root/.claude/skills/$name/SKILL.md"
}

new_tmpdir() {
  mkdir -p "$REPO_ROOT/tests/.tmp"
  mktemp -d "$REPO_ROOT/tests/.tmp/t.XXXXXX"
}

_pass() {
  TESTS_RUN=$((TESTS_RUN + 1))
  printf '  \033[32m✓\033[0m %s\n' "$1"
}

_fail() {
  TESTS_RUN=$((TESTS_RUN + 1))
  TESTS_FAILED=$((TESTS_FAILED + 1))
  printf '  \033[31m✗\033[0m %s\n' "$1"
  shift
  local line
  for line in "$@"; do
    printf '      %s\n' "$line"
  done
}

assert_eq() { # <desc> <expected> <actual>
  if [ "$2" = "$3" ]; then _pass "$1"; else
    _fail "$1" "expected: [$2]" "actual:   [$3]"
  fi
}

assert_exit() { # <desc> <expected-code> <actual-code>
  if [ "$2" = "$3" ]; then _pass "$1"; else
    _fail "$1" "expected exit $2, got $3"
  fi
}

assert_contains() { # <desc> <haystack> <needle>
  case "$2" in
    *"$3"*) _pass "$1" ;;
    *) _fail "$1" "expected to contain: [$3]" "actual: [$2]" ;;
  esac
}

assert_not_contains() { # <desc> <haystack> <needle>
  case "$2" in
    *"$3"*) _fail "$1" "expected NOT to contain: [$3]" "actual: [$2]" ;;
    *) _pass "$1" ;;
  esac
}

assert_empty() { # <desc> <actual>
  if [ -z "$2" ]; then _pass "$1"; else
    _fail "$1" "expected empty output" "actual: [$2]"
  fi
}

# Collapses runs of whitespace so assertions describe fields rather than column
# padding. The exact alignment of the human table is cosmetic; what it *says* is
# not.
normalize_ws() {
  printf '%s' "$1" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'
}
