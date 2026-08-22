#!/usr/bin/env bash
# Drupal pipeline phase discovery — deterministic enumeration of enrolled steps.
#
# Ported from markshust/hcf's hooks/discover-hooks.sh, which exists because HCF's
# discovery routine used to be prose that the in-session model executed by
# improvising a bash glob loop. Different sessions wrote different scripts, one
# of them had a syntax error, the partial output was consumed as complete, every
# hook resolved empty, and the empty-hook silence rule made the failure
# invisible. See https://github.com/markshust/hcf/issues/4.
#
# This script is the single implementation of PHASES.md's discovery routine.
# Callers run it and read its output; nobody enumerates step files by hand.
#
# Usage:
#   discover-phases.sh                      # all 5 phases (by-hand debugging view)
#   discover-phases.sh --phase=<name>       # one phase; empty prints nothing
#   discover-phases.sh --json               # machine-readable
#   discover-phases.sh --fingerprint        # stable enrollment digest
#   discover-phases.sh --expect=<value>     # halt if enrollment drifted
#
# Exit codes:
#   0  success (including a legitimately empty phase)
#   1  runtime error (gates dir or site root unresolvable)
#   2  bad arguments (incl. a malformed --expect value)
#   3  enrollment validation failure (invalid phase, order or tier)
#   4  enrollment drift (--expect mismatch)

set -o pipefail

PROG="discover-phases"
VALID_PHASES="pre-run pre-ticket verify pre-commit post-run"
VALID_TIERS="lint unit config visual always"
FP_PREFIX="drupal-phases-fingerprint"
FP_VERSION="1"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PIPELINE_GATES="$SCRIPT_DIR/gates"

PHASE_FILTER=""
WANT_JSON=""
WANT_FINGERPRINT=""
EXPECT=""
HAVE_EXPECT=""

warn() { printf '%s: warning: %s\n' "$PROG" "$1" >&2; }
err()  { printf '%s: error: %s\n'   "$PROG" "$1" >&2; }

usage() {
  cat <<'EOF'
discover-phases.sh — resolve which steps run at a pipeline phase.

  --phase=<name>    Restrict output to one phase. Prints nothing when the phase
                    resolves empty (callers treat exit 0 + empty stdout as
                    "empty phase"). Omit to print all 5 phases with explicit
                    empty markers, which is the by-hand debugging view.
  --json            Emit JSON instead of the human table.
  --fingerprint     Print a stable digest of the full resolved enrollment
                    across all 5 phases, then exit.
  --expect=<value>  Compare current enrollment against a previously captured
                    fingerprint. Exits 4 if it changed. Accepts either the
                    full versioned line or the bare 64-hex digest.
  -h, --help        Show this help.

Phases: pre-run pre-ticket verify pre-commit post-run
Tiers:  lint unit config visual always   (default: always)

Exit codes: 0 success, 1 runtime error, 2 bad arguments,
            3 enrollment validation failure, 4 enrollment drift.
EOF
}

is_valid_phase() {
  case " $VALID_PHASES " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

is_valid_tier() {
  case " $VALID_TIERS " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

while [ $# -gt 0 ]; do
  case "$1" in
    --phase=*)
      PHASE_FILTER="${1#*=}"
      if [ -z "$PHASE_FILTER" ]; then
        err "--phase requires a value; use --phase=<name>"
        exit 2
      fi
      if ! is_valid_phase "$PHASE_FILTER"; then
        err "unknown phase '$PHASE_FILTER'"
        err "  valid phases: $VALID_PHASES"
        exit 2
      fi
      ;;
    --phase)
      err "--phase must be given as --phase=<name>, not as two arguments"
      exit 2
      ;;
    --expect=*)
      EXPECT="${1#*=}"
      HAVE_EXPECT=1
      ;;
    --expect)
      err "--expect must be given as --expect=<value>, not as two arguments"
      exit 2
      ;;
    --json)        WANT_JSON=1 ;;
    --fingerprint) WANT_FINGERPRINT=1 ;;
    -h|--help)     usage; exit 0 ;;
    *)
      err "unknown argument '$1'"
      err "  run with --help for usage"
      exit 2
      ;;
  esac
  shift
done

if [ -n "$WANT_FINGERPRINT" ] && [ -n "$HAVE_EXPECT" ]; then
  err "--fingerprint and --expect are mutually exclusive"
  exit 2
fi

# --- frontmatter parsing ----------------------------------------------------
#
# Anchored at start-of-line inside the FIRST `---` block only, so a commented
# `# phase:` key never enrolls a step. This is what lets a gate or a site skill
# ship dormant, and an unanchored match would silently enable every one of them.

has_frontmatter() {
  # NOTE: awk's `exit` runs the END block, so the result is carried in a flag
  # rather than as an exit status from inside the body.
  LC_ALL=C awk '
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "---") { bad = 1; exit } ; next }
    /^---$/ { found = 1; exit }
    END { if (found && !bad) exit 0; exit 1 }
  ' "$1"
}

# fm_get <file> <key> — echoes the trimmed, unquoted, comment-stripped value.
fm_get() {
  LC_ALL=C awk -v key="$2" '
    { sub(/\r$/, "") }
    NR == 1 { next }
    /^---$/ { exit }
    index($0, key ":") == 1 {
      val = substr($0, length(key) + 2)
      sub(/^[ \t]+/, "", val)
      first = substr(val, 1, 1)
      if (first == "\"" || first == "'"'"'") {
        val = substr(val, 2)
        i = index(val, first)
        if (i > 0) val = substr(val, 1, i - 1)
      } else {
        # Strip a trailing inline comment, because PHASES.md documents
        # enrollment as `phase: verify   # runs after every ticket`, which is
        # the shape a copy-pasting user actually produces.
        sub(/[ \t]*#.*$/, "", val)
      }
      sub(/[ \t]+$/, "", val)
      print val
      exit
    }
  ' "$1"
}

# --- enumeration ------------------------------------------------------------

names=()
phases=()
orders=()
tiers=()
kinds=()
origins=()
paths=()

VALIDATION_ERRORS=0

index_of_name() {
  local target="$1" i=0 n=${#names[@]}
  while [ "$i" -lt "$n" ]; do
    if [ "${names[$i]}" = "$target" ]; then
      printf '%s' "$i"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

# scan_source <origin> <kind> <dir> <flat|skills>
#
# `flat`   — top-level *.md in <dir>. Not recursive.
# `skills` — <dir>/*/SKILL.md, exactly one level down, which is how Claude Code
#            lays out a skill directory.
scan_source() {
  local origin="$1" kind="$2" dir="$3" mode="$4"
  local f base name phase order tier existing seen_here

  [ -d "$dir" ] || return 0
  seen_here=""

  shopt -s nullglob
  if [ "$mode" = "skills" ]; then
    set -- "$dir"/*/SKILL.md
  else
    set -- "$dir"/*.md
  fi
  shopt -u nullglob

  for f in "$@"; do
    [ -f "$f" ] || continue
    has_frontmatter "$f" || continue

    name="$(fm_get "$f" name)"
    phase="$(fm_get "$f" phase)"
    order="$(fm_get "$f" order)"
    tier="$(fm_get "$f" tier)"

    if [ -z "$name" ]; then
      base="$(basename "$f")"
      if [ "$base" = "SKILL.md" ]; then
        # Every skill file is called SKILL.md, so the directory is the name.
        name="$(basename "$(dirname "$f")")"
      else
        name="${base%.md}"
      fi
    fi

    # No phase key means the step is not enrolled anywhere. Normal, not a
    # warning — most skills on a site have nothing to do with a run.
    [ -n "$phase" ] || continue

    if ! is_valid_phase "$phase"; then
      err "$f: step '$name' declares unknown phase '$phase'"
      err "  valid phases: $VALID_PHASES"
      err "  to unenroll this step instead, remove its 'phase' key entirely"
      VALIDATION_ERRORS=$((VALIDATION_ERRORS + 1))
      continue
    fi

    if [ -n "$tier" ] && ! is_valid_tier "$tier"; then
      err "$f: step '$name' declares unknown tier '$tier'"
      err "  valid tiers: $VALID_TIERS"
      VALIDATION_ERRORS=$((VALIDATION_ERRORS + 1))
      continue
    fi
    [ -n "$tier" ] || tier="always"

    if [ -n "$order" ]; then
      # HCF warns here and falls back to 100. We fail instead: this pipeline
      # runs unattended overnight, and a step silently moving to the end of its
      # phase is a different pipeline than the one the plan was reviewed
      # against. A typo should stop the run, not reorder it.
      case "$order" in
        ''|*[!0-9]*)
          err "$f: step '$name' declares non-numeric order '$order'"
          err "  order must be a non-negative integer; omit the key to use 100"
          VALIDATION_ERRORS=$((VALIDATION_ERRORS + 1))
          continue
          ;;
      esac
    else
      order="100"
    fi

    case " $seen_here " in
      *" $name "*)
        warn "duplicate name '$name' in $dir; '$f' wins over the earlier file"
        ;;
    esac
    seen_here="$seen_here $name"

    if existing="$(index_of_name "$name")"; then
      # A later source overrides an earlier one entirely — no field-level
      # merge. Within one source, last wins (warned about above).
      phases[existing]="$phase"
      orders[existing]="$order"
      tiers[existing]="$tier"
      kinds[existing]="$kind"
      origins[existing]="$origin"
      paths[existing]="$f"
    else
      names[${#names[@]}]="$name"
      phases[${#phases[@]}]="$phase"
      orders[${#orders[@]}]="$order"
      tiers[${#tiers[@]}]="$tier"
      kinds[${#kinds[@]}]="$kind"
      origins[${#origins[@]}]="$origin"
      paths[${#paths[@]}]="$f"
    fi
  done
}

# --- site root resolution ---------------------------------------------------
#
# Resolve from an anchor, never from wherever the shell happens to sit. The
# Bash tool's working directory persists across calls, so one stray `cd` earlier
# in a session would otherwise make every site-local step invisible — and the
# resulting enrollment is wrong but perfectly well-formed, which is the failure
# class this whole script exists to end.

resolve_site_dir() {
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
    # Set but pointing nowhere is the same silent-degradation trap: enumeration
    # would find no site steps and report a well-formed answer.
    [ -d "$CLAUDE_PROJECT_DIR" ] || return 2
    printf '%s\n' "$CLAUDE_PROJECT_DIR"
    return 0
  fi

  # Compared in physical form throughout. $PWD and $HOME are logical while
  # `git rev-parse` answers physical, and on macOS /var is a symlink to
  # /private/var, so mixing the two defeats the $HOME boundary for anyone whose
  # home is reached through a symlink.
  local start home_boundary dir git_root
  start="$(cd "$PWD" 2>/dev/null && pwd -P)" || start="$PWD"
  home_boundary=""
  if [ -n "${HOME:-}" ]; then
    home_boundary="$(cd "$HOME" 2>/dev/null && pwd -P)" || home_boundary="$HOME"
  fi

  dir="$start"
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    # $HOME is a boundary, not a candidate. ~/.claude is the *global* source
    # below; treating it as a site as well would enroll every global step twice.
    if [ -n "$home_boundary" ] && [ "$dir" = "$home_boundary" ]; then
      break
    fi
    if [ -d "$dir/.claude" ]; then
      printf '%s\n' "$dir"
      return 0
    fi
    dir="$(dirname "$dir")"
  done

  # Secondary anchor: a repository root is a real site boundary, and a site that
  # has not created .claude/ yet is still a site.
  if command -v git >/dev/null 2>&1; then
    git_root="$(git rev-parse --show-toplevel 2>/dev/null)"
    if [ -n "$git_root" ] && { [ -z "$home_boundary" ] || [ "$git_root" != "$home_boundary" ]; }; then
      printf '%s\n' "$git_root"
      return 0
    fi
  fi

  return 1
}

if [ ! -d "$PIPELINE_GATES" ]; then
  err "pipeline gates directory not found at '$PIPELINE_GATES'"
  err "  the script must stay in the drupal-run skill directory alongside gates/"
  exit 1
fi

# Refusing here is the point. Falling back to $PWD would enumerate the bundled
# gates alone and emit a well-formed answer that silently omits every
# site-local step — the failure this script exists to end.
SITE_DIR="$(resolve_site_dir)"
RESOLVE_STATUS=$?
if [ "$RESOLVE_STATUS" -eq 2 ]; then
  err "CLAUDE_PROJECT_DIR is set to '$CLAUDE_PROJECT_DIR', which is not a directory"
  err "  correct it, or unset it to resolve from the working directory"
  exit 1
elif [ "$RESOLVE_STATUS" -ne 0 ]; then
  err "cannot determine the site root from '$PWD'"
  err "  no ancestor holds a .claude/ directory, and this is not a git repository"
  err "  run from inside the site, or set CLAUDE_PROJECT_DIR to its path"
  exit 1
fi

phys() { ( cd "$1" 2>/dev/null && pwd -P ) || printf '%s' "$1"; }

GLOBAL_CLAUDE="${HOME:-}/.claude"
SITE_CLAUDE="$SITE_DIR/.claude"

# Sources are scanned in precedence order, lowest first. A later source
# overrides an earlier one by `name`, so a site file beats a global file beats a
# bundled gate.
scan_source pipeline gate  "$PIPELINE_GATES"       flat

if [ -n "${HOME:-}" ] && [ -d "$GLOBAL_CLAUDE" ]; then
  scan_source global agent "$GLOBAL_CLAUDE/agents" flat
  scan_source global skill "$GLOBAL_CLAUDE/skills" skills
fi

# A site whose root *is* $HOME/.claude's parent would otherwise be scanned
# twice, enrolling every global step a second time under origin `site`.
if [ "$(phys "$SITE_CLAUDE")" != "$(phys "$GLOBAL_CLAUDE")" ]; then
  scan_source site agent "$SITE_CLAUDE/agents" flat
  scan_source site skill "$SITE_CLAUDE/skills" skills
fi

pipeline_md_count=0
shopt -s nullglob
for _f in "$PIPELINE_GATES"/*.md; do pipeline_md_count=$((pipeline_md_count + 1)); done
shopt -u nullglob
if [ "$pipeline_md_count" -eq 0 ]; then
  warn "pipeline gates dir '$PIPELINE_GATES' contains no .md files"
fi

if [ "$VALIDATION_ERRORS" -gt 0 ]; then
  err "enrollment validation failed; fix the file(s) above and re-run"
  exit 3
fi

# --- fingerprint ------------------------------------------------------------

canonical_lines() {
  local i=0 n=${#names[@]}
  while [ "$i" -lt "$n" ]; do
    printf '%s|%s|%s|%s|%s|%s\n' \
      "${origins[$i]}" "${names[$i]}" "${phases[$i]}" \
      "${orders[$i]}" "${tiers[$i]}" "${kinds[$i]}"
    i=$((i + 1))
  done
}

compute_fingerprint() {
  local digest
  if command -v shasum >/dev/null 2>&1; then
    digest="$(canonical_lines | LC_ALL=C sort | shasum -a 256)"
  elif command -v sha256sum >/dev/null 2>&1; then
    digest="$(canonical_lines | LC_ALL=C sort | sha256sum)"
  else
    err "neither shasum nor sha256sum is available; cannot compute a fingerprint"
    exit 1
  fi
  # Both print "<hash>  -"; take field 1 identically from either.
  printf '%s' "${digest%% *}"
}

if [ -n "$WANT_FINGERPRINT" ]; then
  printf '%s-v%s %s\n' "$FP_PREFIX" "$FP_VERSION" "$(compute_fingerprint)"
  exit 0
fi

if [ -n "$HAVE_EXPECT" ]; then
  expect_hash=""
  expect_version=""
  case "$EXPECT" in
    "$FP_PREFIX"-v*\ *)
      expect_version="${EXPECT#"$FP_PREFIX"-v}"
      expect_version="${expect_version%% *}"
      expect_hash="${EXPECT##* }"
      ;;
    *)
      expect_hash="$EXPECT"
      expect_version="$FP_VERSION"
      ;;
  esac

  valid_hash=1
  case "$expect_hash" in
    *[!0-9a-f]*) valid_hash="" ;;
    *) [ "${#expect_hash}" -eq 64 ] || valid_hash="" ;;
  esac
  case "$expect_version" in
    ''|*[!0-9]*) valid_hash="" ;;
  esac

  if [ -z "$valid_hash" ]; then
    # A botched write must not masquerade as drift — that would halt the run
    # with a message pointing at entirely the wrong cause.
    err "malformed --expect value '$EXPECT'"
    err "  expected '$FP_PREFIX-v$FP_VERSION <64-hex>' or a bare 64-hex digest"
    exit 2
  fi

  if [ "$expect_version" != "$FP_VERSION" ]; then
    # The hash algorithm changed, not the enrollment. Treat like a missing
    # fingerprint so a format bump does not brick every existing plan.
    warn "fingerprint version v$expect_version predates this script (v$FP_VERSION); skipping the drift check"
  else
    actual="$(compute_fingerprint)"
    if [ "$actual" != "$expect_hash" ]; then
      err "phase enrollment changed since this run started"
      err "  expected fingerprint: $expect_hash"
      err "  current fingerprint:  $actual"
      err "  current enrollment:"
      if [ "${#names[@]}" -eq 0 ]; then
        err "    (no steps enrolled at any phase)"
      else
        canonical_lines | LC_ALL=C sort | while IFS='|' read -r o n p ord t k; do
          err "    $n ($p, order=$ord, tier=$t, $k, $o)"
        done
      fi
      err "The run halted. Re-run it to pick up the new configuration."
      err "if this change was intentional, delete"
      err "  docs/plans/<plan>/.phase-fingerprint and re-run to re-baseline."
      exit 4
    fi
  fi
fi

# --- output -----------------------------------------------------------------

# Emits "order|name|tier|kind|origin|path" for one phase, sorted by order asc
# then name case-insensitively. LC_ALL=C keeps the tie-break identical on a
# macOS en_US.UTF-8 box and a Linux C one.
rows_for_phase() {
  local phase="$1" i=0 n=${#names[@]}
  while [ "$i" -lt "$n" ]; do
    if [ "${phases[$i]}" = "$phase" ]; then
      printf '%s|%s|%s|%s|%s|%s\n' \
        "${orders[$i]}" "${names[$i]}" "${tiers[$i]}" \
        "${kinds[$i]}" "${origins[$i]}" "${paths[$i]}"
    fi
    i=$((i + 1))
  done | LC_ALL=C sort -t'|' -k1,1n -k2,2f
}

print_rows() {
  printf '%s\n' "$1" | while IFS='|' read -r ord nm tr kd og pt; do
    [ -n "$nm" ] || continue
    printf '  order=%-5s name=%-28s tier=%-7s kind=%-6s origin=%-8s path=%s\n' \
      "$ord" "$nm" "$tr" "$kd" "$og" "$pt"
  done
}

json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

if [ -n "$WANT_JSON" ]; then
  printf '{"phases":{'
  phase_sep=""
  for phase in ${PHASE_FILTER:-$VALID_PHASES}; do
    printf '%s"%s":[' "$phase_sep" "$phase"
    row_sep=""
    while IFS='|' read -r ord nm tr kd og pt; do
      [ -n "$nm" ] || continue
      printf '%s{"name":"%s","order":%s,"tier":"%s","kind":"%s","origin":"%s","path":"%s"}' \
        "$row_sep" "$(json_escape "$nm")" "$ord" "$(json_escape "$tr")" \
        "$(json_escape "$kd")" "$(json_escape "$og")" "$(json_escape "$pt")"
      row_sep=","
    done <<EOF
$(rows_for_phase "$phase")
EOF
    printf ']'
    phase_sep=","
  done
  printf '}}\n'
  exit 0
fi

if [ -n "$PHASE_FILTER" ]; then
  # Filtered and empty prints ABSOLUTELY NOTHING. A Bash call's stdout is
  # visible in the transcript, so any marker here would violate PHASES.md's
  # rule that an empty phase is completely invisible to the user.
  rows="$(rows_for_phase "$PHASE_FILTER")"
  [ -n "$rows" ] || exit 0
  printf '# phase: %s\n' "$PHASE_FILTER"
  print_rows "$rows"
  exit 0
fi

# Unfiltered: the by-hand debugging view, where explicit empty markers ARE
# wanted. Nothing consumes this programmatically.
first=1
for phase in $VALID_PHASES; do
  [ "$first" -eq 1 ] || printf '\n'
  first=0
  printf '# phase: %s\n' "$phase"
  rows="$(rows_for_phase "$phase")"
  if [ -z "$rows" ]; then
    printf '  (empty — no steps enrolled at this phase)\n'
  else
    print_rows "$rows"
  fi
done
exit 0
