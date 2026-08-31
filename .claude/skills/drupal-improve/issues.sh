#!/usr/bin/env bash
# Drupal pipeline — one GitHub issue per unit of work, on the package repository.
#
# The local files under docs/plans/ and docs/improvements/ are the site's ledger: they are
# written by the skills, re-read by the run, and never leave the site. A package, though, is
# installed by many sites, and each site's ledger is invisible to the others. This script
# keeps the cross-site record: an issue on the package's GitHub repository, created when a
# candidate is recorded, updated as the spec, tickets and commits land, and closed when
# git can prove the work is on the package's development branch.
#
# It renders every issue body from the local files, whole, every time — so re-running it is
# idempotent — and writes the issue number back into the entry (`**Issue:** owner/name#N`)
# so the next call finds the same issue. It never blocks the pipeline: no GitHub remote, no
# `gh`, no login, no network → exit 3, one line on stdout, and the caller carries on with
# the local files alone.
#
# Usage:
#   issues.sh slug <repo>                      owner/name from the repository's origin
#   issues.sh ready                            gh installed and authenticated?
#   issues.sh ensure-labels <repo>             create the four labels (idempotent)
#   issues.sh list <repo> [--body <n>]         TSV: number, state, labels, title
#   issues.sh comment <repo> <n> --body <text>
#   issues.sh publish-candidate --module <m> --candidate <n|title> [--site <root>]
#   issues.sh publish-plan --plan <name> [--close] [--site <root>]
#   issues.sh backfill [--dry-run] [--refresh] [--site <root>]
#
# Exit codes:
#   0  done
#   1  gh (or git) failed — its stderr is passed through
#   2  bad arguments
#   3  not applicable: no GitHub remote, gh missing or not logged in, nothing to publish
#
# Conventions: bash 3.2, LC_ALL=C, BSD tools, every path quoted. Fields are read by name,
# never by column position, as the extension does.

set -o pipefail
export LC_ALL=C

PROG="issues"
LABEL_ALL="improve"
LABEL_OPEN="status:open"
LABEL_PLANNED="status:planned"
LABEL_REJECTED="rejected"
LABEL_ADOPTED="adopted"
LABEL_BUG="bug"       # GitHub's own; added when the entry says **Category:** bug

warn() { printf '%s: warning: %s\n' "$PROG" "$1" >&2; }
err()  { printf '%s: error: %s\n'   "$PROG" "$1" >&2; }

usage() {
  cat <<'EOF'
issues.sh — one GitHub issue per unit of work, on the package repository.

  slug <repo>                        owner/name from the repository's origin remote
  ready                              exit 0 when gh is installed and logged in
  ensure-labels <repo>               create improve, status:open, status:planned, rejected
  list <repo> [--body <n>]           issues labelled improve, all states, as TSV
  comment <repo> <n> --body <text>   add a comment
  publish-candidate --module <m> --candidate <n|title>
                                     create or update the candidate's issue from its entry
  publish-plan --plan <name> [--close]
                                     create or update the plan's issue; close when adopted
  backfill [--dry-run] [--refresh]   every candidate and plan of the site, once;
                                     --refresh re-renders the ones already published too

  --site <root>   the site root (default: $CLAUDE_PROJECT_DIR, else resolved from the cwd)

Exit codes: 0 done, 1 gh failed, 2 bad arguments, 3 not applicable (no GitHub remote,
            gh missing or not logged in, nothing to publish).
EOF
}

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------

CMD=""
SITE_OPT=""
REPO_ARG=""
NUMBER=""
BODY_TEXT=""
BODY_OF=""
MODULE=""
CANDIDATE=""
PLAN=""
FORCE_CLOSE=""
DRY_RUN=""
REFRESH=""

[ $# -gt 0 ] || { usage; exit 2; }
case "$1" in
  -h|--help) usage; exit 0 ;;
  slug|ready|ensure-labels|list|comment|publish-candidate|publish-plan|backfill) CMD="$1"; shift ;;
  *) err "unknown command '$1'"; exit 2 ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --site) [ -n "${2:-}" ] || { err "--site needs a value"; exit 2; }; SITE_OPT="$2"; shift ;;
    --site=*) SITE_OPT="${1#*=}" ;;
    --body) [ -n "${2:-}" ] || { err "--body needs a value"; exit 2; }
            if [ "$CMD" = "list" ]; then BODY_OF="$2"; else BODY_TEXT="$2"; fi; shift ;;
    --module) [ -n "${2:-}" ] || { err "--module needs a value"; exit 2; }; MODULE="$2"; shift ;;
    --module=*) MODULE="${1#*=}" ;;
    --candidate) [ -n "${2:-}" ] || { err "--candidate needs a value"; exit 2; }; CANDIDATE="$2"; shift ;;
    --candidate=*) CANDIDATE="${1#*=}" ;;
    --plan) [ -n "${2:-}" ] || { err "--plan needs a value"; exit 2; }; PLAN="$2"; shift ;;
    --plan=*) PLAN="${1#*=}" ;;
    --close) FORCE_CLOSE=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --refresh) REFRESH=1 ;;
    -h|--help) usage; exit 0 ;;
    -*) err "unknown argument '$1'"; exit 2 ;;
    *)
      if [ -z "$REPO_ARG" ]; then REPO_ARG="$1"
      elif [ -z "$NUMBER" ]; then NUMBER="$1"
      else err "unexpected argument '$1'"; exit 2; fi
      ;;
  esac
  shift
done

case "$CMD" in
  slug|ensure-labels|list) [ -n "$REPO_ARG" ] || { err "$CMD needs a repository path"; exit 2; } ;;
  comment)
    [ -n "$REPO_ARG" ] && [ -n "$NUMBER" ] || { err "comment needs <repo> <n>"; exit 2; }
    [ -n "$BODY_TEXT" ] || { err "comment needs --body <text>"; exit 2; }
    ;;
  publish-candidate)
    [ -n "$MODULE" ] || { err "publish-candidate needs --module <m>"; exit 2; }
    [ -n "$CANDIDATE" ] || { err "publish-candidate needs --candidate <n|title>"; exit 2; }
    ;;
  publish-plan) [ -n "$PLAN" ] || { err "publish-plan needs --plan <name>"; exit 2; } ;;
esac

# ---------------------------------------------------------------------------
# Site, contract, temp
# ---------------------------------------------------------------------------

phys() { ( cd "$1" 2>/dev/null && pwd -P ) || printf '%s' "$1"; }

resolve_site_dir() {
  if [ -n "$SITE_OPT" ]; then
    [ -d "$SITE_OPT" ] || return 2
    phys "$SITE_OPT"; printf '\n'; return 0
  fi
  if [ -n "${CLAUDE_PROJECT_DIR:-}" ]; then
    [ -d "$CLAUDE_PROJECT_DIR" ] || return 2
    phys "$CLAUDE_PROJECT_DIR"; printf '\n'; return 0
  fi
  local start home_boundary dir
  start="$(cd "$PWD" 2>/dev/null && pwd -P)" || start="$PWD"
  home_boundary=""
  if [ -n "${HOME:-}" ]; then
    home_boundary="$(cd "$HOME" 2>/dev/null && pwd -P)" || home_boundary="$HOME"
  fi
  dir="$start"
  while [ -n "$dir" ] && [ "$dir" != "/" ]; do
    if [ -n "$home_boundary" ] && [ "$dir" = "$home_boundary" ]; then break; fi
    if [ -d "$dir/.claude" ]; then printf '%s\n' "$dir"; return 0; fi
    dir="$(dirname "$dir")"
  done
  return 1
}

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/issues.XXXXXX")" || { err "mktemp failed"; exit 1; }
trap 'rm -rf "$TMPD"' EXIT

SITE=""
CONTRACT=""
SITE_NAME=""
need_site() {
  [ -z "$SITE" ] || return 0
  SITE="$(resolve_site_dir)"
  local st=$?
  if [ "$st" -eq 2 ]; then err "the site root given is not a directory"; exit 1; fi
  if [ "$st" -ne 0 ]; then
    err "cannot determine the site root from '$PWD' — pass --site <root> or set CLAUDE_PROJECT_DIR"
    exit 1
  fi
  CONTRACT="$SITE/.claude/drupal.md"
  if [ ! -f "$CONTRACT" ]; then
    err "no site contract at '$CONTRACT' — run /drupal-setup first"
    exit 1
  fi
  SITE_NAME="$(sed -n 's/^- \*\*DDEV project:\*\*[[:space:]]*//p' "$CONTRACT" | head -n 1 | tr -d '`' | sed 's/[[:space:]]*$//')"
  [ -n "$SITE_NAME" ] || SITE_NAME="$(basename "$SITE")"
}

# ---------------------------------------------------------------------------
# Site names never reach GitHub
# ---------------------------------------------------------------------------
# The package repositories are public. Everything rendered into an issue is quoted from the
# site's local files, and those name sites freely — the status tail ("on wps"), the site
# repository in a commit row, prose evidence comparing sites. Before anything is published
# the body is scrubbed: every site name known on this machine is replaced, whole-word and
# case-insensitively — this site's names by "this site", any other by "another site" — and
# the site repository in a commit row by `site`. Replacements are reported as a WARN so the
# local entry can be reworded at the source.
#
# Names come from `ddev list` plus the site and client directories beside this site
# (directories holding a .ddev/ or composer.json two levels under this site's grandparent,
# and their parents). ISSUES_SITE_TOKENS, when set, replaces that discovery (tests). A name
# shorter than three characters, or one that is also a package installed here, is dropped.
THIS_TOKENS=""; OTHER_TOKENS=""; TOKENS_READY=""
site_tokens_init() {
  [ -z "$TOKENS_READY" ] || return 0
  TOKENS_READY=1
  local raw="" up d t low base parent seen=" "
  if [ -n "${ISSUES_SITE_TOKENS+x}" ]; then
    raw="$ISSUES_SITE_TOKENS"
  else
    raw="$(ddev list -j 2>/dev/null | tr ',' '\n' | sed -n 's/.*"name":"\([^"]*\)".*/\1/p' | tr '\n' ' ')"
    up="$(dirname "$(dirname "$SITE")")"
    for d in "$up"/*/ "$up"/*/*/; do
      [ -d "$d/.ddev" ] || [ -f "$d/composer.json" ] || continue
      raw="$raw $(basename "$d") $(basename "$(dirname "$d")")"
    done
  fi
  base="$(basename "$SITE")"; parent="$(basename "$(dirname "$SITE")")"
  for t in $SITE_NAME $base $parent $raw; do
    low="$(printf '%s' "$t" | tr 'A-Z' 'a-z')"
    [ "${#low}" -ge 3 ] || continue
    case "$low" in sites|site|www|htdocs|projects|src|web|dev|test|local|home|users) continue ;; esac
    case "$seen" in *" $low "*) continue ;; esac
    [ -d "$SITE/web/modules/contrib/$low" ] || [ -d "$SITE/web/themes/contrib/$low" ] && continue
    seen="$seen$low "
    case "$low" in
      "$(printf '%s' "$SITE_NAME" | tr 'A-Z' 'a-z')"|"$(printf '%s' "$base" | tr 'A-Z' 'a-z')"|"$(printf '%s' "$parent" | tr 'A-Z' 'a-z')")
        case "$low" in sites|www|htdocs|projects) ;; *) THIS_TOKENS="$THIS_TOKENS $low" ;; esac ;;
      *) OTHER_TOKENS="$OTHER_TOKENS $low" ;;
    esac
  done
}

# scrub_sites <file> — rewrite in place; prints the number of replacements.
scrub_sites() {
  site_tokens_init
  awk -v this="$THIS_TOKENS" -v other="$OTHER_TOKENS" '
    BEGIN { nt = split(this, T, " "); no = split(other, O, " "); count = 0 }
    function isword(c) { return c ~ /[A-Za-z0-9_-]/ }
    function repl(line, tok, with,    low, out, p, i, n, before, after) {
      out = ""; p = 1; n = length(tok)
      while (1) {
        low = tolower(substr(line, p))
        i = index(low, tok)
        if (i == 0) { out = out substr(line, p); break }
        before = (p + i - 2 >= 1) ? substr(line, p + i - 2, 1) : ""
        after = substr(line, p + i - 1 + n, 1)
        if (!isword(before) && !isword(after)) {
          out = out substr(line, p, i - 1) with; count++
        } else {
          out = out substr(line, p, i - 1 + n)
        }
        p = p + i - 1 + n
      }
      return out
    }
    # A count of sites — "roughly thirty sites", "~30 sites", "two of nine sites" — is a
    # guess dressed as a fact: nobody knows how many sites install a package. The whole
    # phrase, with any "roughly", "about" or "~" in front of it, becomes "many sites";
    # "call sites" is code and stays.
    function counts(line,    low, out, p, m, s, l, before_c) {
      out = ""; p = 1
      while (1) {
        low = tolower(substr(line, p))
        if (!match(low, /(^|[^a-z0-9])(roughly |about |around |some |~ ?)?([0-9]+|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|twenty|thirty|forty|fifty|sixty|hundred|dozens?)( [a-z0-9-]+){0,3} sites([^a-z]|$)/)) {
          out = out substr(line, p); break
        }
        s = RSTART; l = RLENGTH; m = substr(low, s, l)
        if (m ~ /call sites/) { out = out substr(line, p, s + l - 1); p = p + s + l - 1; continue }
        # keep the leading boundary character and the trailing one
        before_c = (substr(m, 1, 1) ~ /[a-z0-9~]/) ? "" : substr(m, 1, 1)
        trail = substr(m, length(m), 1); if (trail ~ /[a-z]/) trail = ""
        out = out substr(line, p, s - 1) before_c "many sites" trail
        p = p + s + l - 1; count++
      }
      return out
    }
    {
      line = $0
      # Structural mentions — the status tail ("on wps") and a commit row naming the site
      # repository — are expected local content: rewritten silently, never counted. Only
      # prose that names a site is worth a WARN, because only prose can be reworded.
      structural = (line ~ /^\*\*Status:\*\*/ || line ~ /^- `[^`]+` `[0-9a-fA-F]+`/)
      if (line ~ /^- `[^`]+` `[0-9a-fA-F]+`/) {
        r = line; sub(/^- `/, "", r); sub(/`.*$/, "", r); lr = tolower(r)
        for (k = 1; k <= nt; k++) if (lr == T[k]) { sub(/^- `[^`]+`/, "- `site`", line); break }
      }
      before = count
      for (k = 1; k <= nt; k++) if (T[k] != "") line = repl(line, T[k], "this site")
      for (k = 1; k <= no; k++) if (O[k] != "") line = repl(line, O[k], "another site")
      if (structural) count = before
      line = counts(line)
      print line
    }
    END { printf "%d\n", count > "/dev/stderr" }
  ' "$1" > "$1.scrubbed" 2> "$1.count" && mv "$1.scrubbed" "$1"
  cat "$1.count"; rm -f "$1.count"
}

# publish_scrub <file> <slug> <n-or-empty> — scrub and warn once when anything changed.
publish_scrub() {
  local k
  k="$(scrub_sites "$1")"
  if [ "${k:-0}" -gt 0 ]; then
    say "WARN $2${3:+#$3}: $k site name(s) or count(s) replaced in the rendered body — reword the local entry so it names or counts no site"
  fi
}

# The contract is stateless: it records the eligibility rule, never a roster. Names resolve
# against the working tree; the site is known by its DDEV name from the contract's Site
# section, its directory name, or the literal `site`.
contract_site_name() {
  sed -n 's/^- \*\*DDEV project:\*\* *`\{0,1\}\([^`]*\)`\{0,1\}.*$/\1/p' "$CONTRACT" | head -1
}

# The branch adoption is judged against. Convention, not a record: packages develop on
# `develop`; the site's mainline is whichever of master/main exists, else its current branch.
adoption_branch() { # <abs path>
  if [ "$(phys "$1")" = "$(phys "$SITE")" ]; then
    if git -C "$1" show-ref --verify --quiet refs/heads/master; then echo master
    elif git -C "$1" show-ref --verify --quiet refs/heads/main; then echo main
    else git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null || echo develop; fi
  else
    echo develop
  fi
}

# Absolute path of a repository, resolved against the working tree.
repo_abs() {
  local r="$1" d
  r="${r% (site)}"
  case "$r" in
    /*) printf '%s' "$(phys "$r")"; return 0 ;;
    .|site) need_site; printf '%s' "$SITE"; return 0 ;;
  esac
  need_site
  if [ "$r" = "$(contract_site_name)" ] || [ "$r" = "$(basename "$SITE")" ]; then
    printf '%s' "$SITE"; return 0
  fi
  if [ -d "$SITE/$r/.git" ]; then printf '%s' "$(phys "$SITE/$r")"; return 0; fi
  for d in web docroot; do
    if [ -d "$SITE/$d/modules/contrib/$r/.git" ]; then printf '%s' "$(phys "$SITE/$d/modules/contrib/$r")"; return 0; fi
    if [ -d "$SITE/$d/themes/contrib/$r/.git" ]; then printf '%s' "$(phys "$SITE/$d/themes/contrib/$r")"; return 0; fi
  done
  return 1
}

# ---------------------------------------------------------------------------
# GitHub: slug, readiness, gh wrappers
# ---------------------------------------------------------------------------

# slug_of <repo-abs> -> owner/name, or return 3 when origin is not on GitHub
slug_of() {
  local url
  url="$(git -C "$1" remote get-url origin 2>/dev/null)" || return 3
  case "$url" in
    git@github.com:*) url="${url#git@github.com:}" ;;
    ssh://git@github.com/*) url="${url#ssh://git@github.com/}" ;;
    https://github.com/*) url="${url#https://github.com/}" ;;
    http://github.com/*) url="${url#http://github.com/}" ;;
    *) return 3 ;;
  esac
  url="${url%/}"; url="${url%.git}"
  case "$url" in */*/*|"") return 3 ;; esac
  printf '%s' "$url"
}

READY_REASON=""
gh_ready() {
  if ! command -v gh >/dev/null 2>&1; then READY_REASON="gh is not installed"; return 3; fi
  if ! gh auth status >/dev/null 2>&1; then READY_REASON="gh is not logged in — run: gh auth login"; return 3; fi
  return 0
}

# Every gh call goes through here. A burst of edits trips GitHub's secondary rate limit
# (HTTP 403, "submitted too quickly"); the answer is to wait and try again, which is safe
# because every call but create is idempotent — create guards itself by title below.
GH_TRIES="${ISSUES_GH_TRIES:-4}"
GH_DELAY="${ISSUES_RETRY_DELAY:-2}"
gh_run() {
  local i=1 delay="$GH_DELAY" st
  while :; do
    "$@" 2> "$TMPD/gh.err"; st=$?
    if [ "$st" -eq 0 ]; then return 0; fi
    if [ "$i" -ge "$GH_TRIES" ]; then cat "$TMPD/gh.err" >&2; return "$st"; fi
    warn "gh failed (attempt $i/$GH_TRIES): $(head -n 1 "$TMPD/gh.err") — retrying in ${delay}s"
    sleep "$delay"; delay=$((delay * 2)); i=$((i + 1))
  done
}

# Labels are created once per repository per invocation.
ensure_labels() { # <slug>
  local key="$TMPD/labels.$(printf '%s' "$1" | tr '/' '_')"
  [ -f "$key" ] && return 0
  gh_run gh label create "$LABEL_ALL" --repo "$1" --color 0e8a16 --description "Drupal pipeline: an improvement candidate or plan" --force >/dev/null 2>&1 || return 1
  gh_run gh label create "$LABEL_OPEN" --repo "$1" --color 1d76db --description "Candidate: no spec yet" --force >/dev/null 2>&1 || return 1
  gh_run gh label create "$LABEL_PLANNED" --repo "$1" --color fbca04 --description "Spec and tickets exist; not yet adopted" --force >/dev/null 2>&1 || return 1
  gh_run gh label create "$LABEL_REJECTED" --repo "$1" --color d73a4a --description "Decided against; never re-proposed" --force >/dev/null 2>&1 || return 1
  gh_run gh label create "$LABEL_ADOPTED" --repo "$1" --color 6f42c1 --description "Adopted: every commit of its plan is on the package's branch" --force >/dev/null 2>&1 || return 1
  gh_run gh label create "$LABEL_BUG" --repo "$1" --color d73a4a --description "Something is broken" --force >/dev/null 2>&1 || return 1
  : > "$key"
}

# gh_view <slug> <n> -> "STATE<TAB>label,label<TAB>title"
gh_view() {
  gh_run gh issue view "$2" --repo "$1" --json state,labels,title \
    --jq '[.state, ([.labels[].name] | join(",")), .title] | @tsv'
}

# gh_create <slug> <title> <bodyfile> <label>... -> number
gh_create() {
  local slug="$1" title="$2" body="$3" url; shift 3
  local args=()
  local l
  for l in "$@"; do args[${#args[@]}]="--label"; args[${#args[@]}]="$l"; done
  local i=1 delay="$GH_DELAY" existing
  while :; do
    url="$(gh issue create --repo "$slug" --title "$title" --body-file "$body" "${args[@]}" 2> "$TMPD/gh.err")" && break
    # The create may have landed before the error came back: look for the title first.
    existing="$(gh issue list --repo "$slug" --label "$LABEL_ALL" --state all --limit 200 \
      --json number,title --jq '.[] | [.number, .title] | @tsv' 2>/dev/null \
      | awk -F'\t' -v t="$title" '$2 == t { print $1; exit }')"
    if [ -n "$existing" ]; then printf '%s' "$existing"; return 0; fi
    if [ "$i" -ge "$GH_TRIES" ]; then cat "$TMPD/gh.err" >&2; return 1; fi
    warn "gh issue create failed (attempt $i/$GH_TRIES): $(head -n 1 "$TMPD/gh.err") — retrying in ${delay}s"
    sleep "$delay"; delay=$((delay * 2)); i=$((i + 1))
  done
  url="${url%%[[:space:]]*}"
  printf '%s' "${url##*/}"
}

# gh_update <slug> <n> <title> <bodyfile> <wanted labels, comma-separated>
# Adds and removes only what differs from the issue's current labels.
gh_update() {
  local slug="$1" n="$2" title="$3" body="$4" want="$5" cur have l args=()
  cur="$(gh_view "$slug" "$n")" || return 1
  have="$(printf '%s' "$cur" | cut -f2)"
  args=(--title "$title" --body-file "$body")
  for l in $(printf '%s' "$want" | tr ',' ' '); do
    case ",$have," in *",$l,"*) ;; *) args[${#args[@]}]="--add-label"; args[${#args[@]}]="$l" ;; esac
  done
  for l in $(printf '%s' "$have" | tr ',' ' '); do
    case "$l" in
      "$LABEL_OPEN"|"$LABEL_PLANNED"|"$LABEL_REJECTED"|"$LABEL_ADOPTED")
        case ",$want," in *",$l,"*) ;; *) args[${#args[@]}]="--remove-label"; args[${#args[@]}]="$l" ;; esac
        ;;
    esac
  done
  gh_run gh issue edit "$n" --repo "$slug" "${args[@]}" >/dev/null || return 1
}

gh_state() { gh_view "$1" "$2" | cut -f1; }

gh_close() { # <slug> <n> <comment>
  if [ -n "$3" ]; then gh_run gh issue close "$2" --repo "$1" --comment "$3" >/dev/null || return 1
  else gh_run gh issue close "$2" --repo "$1" >/dev/null || return 1; fi
}

gh_comment() { gh_run gh issue comment "$2" --repo "$1" --body "$3" >/dev/null; }
gh_reopen()  { gh_run gh issue reopen "$2" --repo "$1" >/dev/null; }

# ---------------------------------------------------------------------------
# Parsers — backlog entries, plan.md, spec.md, tickets
# ---------------------------------------------------------------------------

# backlog_candidates <file> -> TSV: ordinal, heading line, title, status (first line), issue
# A candidate is a ### section carrying **Status:**; ### headings without one (the
# `## Batches` records) are not counted, so ordinals match /drupal-spec <module> <n>.
backlog_candidates() {
  awk '
    function flush() { if (inblk && status != "") { n++; print n "\t" hl "\t" title "\t" status "\t" issue } }
    /^```/ { fence = !fence }
    fence { next }
    /^## /  { flush(); inblk = 0; next }
    /^### / { flush(); inblk = 1; hl = NR; title = substr($0, 5); status = ""; issue = ""; instatus = 0; next }
    inblk && /^\*\*Status:\*\*/ { s = $0; sub(/^\*\*Status:\*\*[ \t]*/, "", s); status = s; instatus = 1; next }
    inblk && instatus {
      # A Status value may wrap; it ends at the next field, rule, heading or blank line.
      if ($0 ~ /^(\*\*|---|#)/ || $0 ~ /^[ \t]*$/) { instatus = 0 }
      else { s = $0; gsub(/^[ \t]+|[ \t]+$/, "", s); status = status " " s; next }
    }
    inblk && /^\*\*Issue:\*\*/  { s = $0; sub(/^\*\*Issue:\*\*[ \t]*/, "", s); gsub(/[` \t]/, "", s); issue = s; next }
    END { flush() }
  ' "$1"
}

# backlog_block <file> <heading line> -> the entry body (without the Issue line)
backlog_block() {
  awk -v hl="$2" '
    NR <= hl { next }
    /^```/ { fence = !fence }
    !fence && /^##/ { exit }
    /^\*\*Issue:\*\*/ { next }
    { print }
  ' "$1" | sed -e :a -e '/^[[:space:]]*$/{$d;N;ba' -e '}' | sed '$!b' | sed -e '${/^---[[:space:]]*$/d;}'
}

# status_kind <status value> -> open | planned | rejected | other
status_kind() {
  local s
  s="$(printf '%s' "$1" | tr -d '`*' | sed 's/^[[:space:]]*//' | tr 'A-Z' 'a-z')"
  case "$s" in
    open*) printf 'open' ;;
    planned*) printf 'planned' ;;
    rejected*) printf 'rejected' ;;
    *) printf 'other' ;;
  esac
}

status_plan() { printf '%s' "$1" | sed -n 's|.*docs/plans/\([A-Za-z0-9._-]*\).*|\1|p' | head -n 1; }

# The reason after "rejected — " (first line only).
status_reason() { printf '%s' "$1" | tr -d '`' | sed 's/^[[:space:]]*rejected[[:space:]]*[—-]*[[:space:]]*//'; }

plan_field() { # <plan.md> <Field>
  awk -v f="$2" '
    /^## / { exit }
    index($0, "**" f ":**") == 1 { s = $0; sub(/^\*\*[^*]*:\*\*[ \t]*/, "", s); print s; exit }
  ' "$1"
}

# plan_tickets <plan.md> -> TSV: number, title, tier, status — columns by header name
plan_tickets() {
  awk '
    BEGIN { FS = "|" }
    /^## / { intab = ($0 ~ /^## Tickets/); hdr = 0; next }
    intab && /^[[:space:]]*\|/ {
      if (!hdr) {
        for (i = 1; i <= NF; i++) { h = $i; gsub(/^[ \t]+|[ \t]+$/, "", h); H[tolower(h)] = i }
        hdr = 1; next
      }
      if ($0 ~ /^[[:space:]]*\|[ \t]*-/) next
      if (!("#" in H)) next
      t = ("title" in H) ? H["title"] : (("ticket" in H) ? H["ticket"] : 0)
      r = ("tier" in H) ? H["tier"] : (("verification" in H) ? H["verification"] : 0)
      s = ("status" in H) ? H["status"] : 0
      num = $(H["#"]); gsub(/^[ \t]+|[ \t]+$/, "", num)
      title = (t ? $t : ""); gsub(/^[ \t]+|[ \t]+$/, "", title)
      tier = (r ? $r : ""); gsub(/^[ \t]+|[ \t]+$/, "", tier)
      st = (s ? $s : ""); gsub(/^[ \t]+|[ \t]+$/, "", st)
      if (num != "") print num "\t" title "\t" tier "\t" st
    }
  ' "$1"
}

# plan_commits <plan.md> -> TSV: repo, sha, rest   from the Run record's Commits list.
# Run records are written by the run's model and have used every shape below; all are read:
#   - `neo` `92c2ac3` — subject (ticket 01)      - neo `77901c9` — subject (01)
#   - `neo` 92c2ac3 — subject (ticket 01)        - `wps (site)` `c2c1fd4` — subject (ticket 02)
#   | neo_font | `47f5b8f` | subject | 01 |       (a table under the same bullet)
plan_commits() {
  awk '
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    function ishex(s,   i, c) {
      if (length(s) < 7 || length(s) > 40) return 0
      for (i = 1; i <= length(s); i++) { c = substr(s, i, 1); if (index("0123456789abcdefABCDEF", c) == 0) return 0 }
      return 1
    }
    /^- \*\*Commits:\*\*/ { inc = 1; next }
    inc && (/^- \*\*/ || /^## /) { inc = 0 }
    inc && /^[ \t]*\|/ {
      if ($0 ~ /^[ \t]*\|[ \t]*-/) next
      n = split($0, c, "|")
      repo = trim(c[2]); sha = trim(c[3]); subj = trim(c[4]); tk = trim(c[5])
      gsub(/`/, "", repo); gsub(/`/, "", sha); sub(/[ \t]*\(site\)$/, "", repo)
      if (ishex(sha)) print repo "\t" sha "\t" subj (tk != "" ? " (ticket " tk ")" : "")
      next
    }
    inc && /^[ \t]*- / {
      line = $0; sub(/^[ \t]*- /, "", line); gsub(/`/, "", line)
      n = split(line, w, " ")
      repo = w[1]; sha = ""; at = 0
      for (i = 2; i <= n && i <= 4; i++) { if (ishex(w[i])) { sha = w[i]; at = i; break } }
      if (sha == "") next
      if (at > 2 && w[2] == "(site)") { }  # "wps (site)" — the name is w[1]
      rest = ""
      for (i = at + 1; i <= n; i++) rest = rest (rest == "" ? "" : " ") w[i]
      # LC_ALL=C: an em dash is three bytes, and a bracket expression would eat only one.
      if (substr(rest, 1, 3) == "—") rest = substr(rest, 4)
      else if (substr(rest, 1, 1) == "-") rest = substr(rest, 2)
      sub(/^[ \t]+/, "", rest)
      print repo "\t" sha "\t" rest
      next
    }
  ' "$1"
}

spec_title() { sed -n 's/^# [[:space:]]*//p' "$1" | head -n 1 | sed 's/^Spec:[[:space:]]*//'; }

# spec_paragraph <spec.md> <Heading> -> the first paragraph under "## Heading"
spec_paragraph() {
  awk -v h="$2" '
    $0 ~ ("^## " h "[ \t]*$") { on = 1; next }
    on && /^## / { exit }
    on {
      if ($0 ~ /^[ \t]*$/) { if (got) exit; else next }
      got = 1; print
    }
  ' "$1"
}

# ticket_targets <plan dir> -> "count name" lines, most frequent first
ticket_targets() {
  cat "$1"/tickets/*.md 2>/dev/null | sed -n 's/^\*\*Target:\*\*[[:space:]]*//p' \
    | tr ',' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/`//g' | sed '/^$/d' \
    | sort | uniq -c | sort -rn | sed 's/^[[:space:]]*//'
}

# ---------------------------------------------------------------------------
# Writing the issue number back
# ---------------------------------------------------------------------------

rewrite() { # <file> <awk program> [awk -v args...]
  local file="$1"; shift
  local prog="$1"; shift
  awk "$@" "$prog" "$file" > "$TMPD/rewrite" && cat "$TMPD/rewrite" > "$file"
}

# The Issue line goes BEFORE the entry's Status line: a Status value may wrap onto
# continuation lines, and a line inserted after it would swallow them.
write_issue_backlog() { # <file> <heading line> <owner/name#n>
  rewrite "$1" '
    NR == hl { inblk = 1 }
    inblk && NR > hl && /^##/ { inblk = 0 }
    inblk && /^\*\*Issue:\*\*/ { if (!done) { print "**Issue:** " val; done = 1 } next }
    inblk && /^\*\*Status:\*\*/ && !done { print "**Issue:** " val; done = 1 }
    { print }
  ' -v hl="$2" -v val="$3"
}

# plan.md and spec.md carry the Issue line in their top metadata block, after the anchor
# field (**Spec:** in plan.md, **Plan:** in spec.md) — both single-line values.
write_issue_meta() { # <file> <anchor field> <owner/name#n>
  if awk 'NR > 40 { exit } /^\*\*Issue:\*\*/ { found = 1 } END { exit !found }' "$1"; then
    rewrite "$1" 'NR <= 40 && /^\*\*Issue:\*\*/ && !done { print "**Issue:** " val; done = 1; next } { print }' -v val="$3"
  else
    # No anchor field (a spec with no metadata block): the line goes after the title.
    local pat="index(\$0, \"**\" a \":**\") == 1"
    awk -v a="$2" 'NR > 40 { exit } index($0, "**" a ":**") == 1 { f = 1 } END { exit !f }' "$1" || pat='$0 ~ /^# /'
    rewrite "$1" "{ print } NR <= 40 && ($pat) && !done { print \"**Issue:** \" val; done = 1 }" -v val="$3" -v a="$2"
  fi
}

# ---------------------------------------------------------------------------
# Adoption: are the plan's commits on the package's branch?
# ---------------------------------------------------------------------------

ADOPT_REASON=""
plan_adopted() { # <plan.md> -> 0 adopted, 1 not; ADOPT_REASON explains
  local status n=0 repo sha rest abs branch
  [ -f "$1" ] || { ADOPT_REASON="tickets not written yet (no plan.md)"; return 1; }
  status="$(plan_field "$1" Status | tr -d '`' | tr 'A-Z' 'a-z')"
  case "$status" in complete*) ;; *) ADOPT_REASON="plan status is ${status:-unknown}"; return 1 ;; esac
  while IFS="$(printf '\t')" read -r repo sha rest; do
    [ -n "$sha" ] || continue
    n=$((n + 1))
    abs="$(repo_abs "$repo")" || { ADOPT_REASON="commit $sha names repository '$repo', which is not on this site"; return 1; }
    branch="$(adoption_branch "$abs")"
    if ! git -C "$abs" rev-parse --verify --quiet "$sha^{commit}" >/dev/null 2>&1; then
      ADOPT_REASON="commit $sha is not in $repo (rewritten or rolled back?)"; return 1
    fi
    if ! git -C "$abs" merge-base --is-ancestor "$sha" "$branch" 2>/dev/null; then
      ADOPT_REASON="commit $sha is not on $repo's $branch"; return 1
    fi
  done < "$TMPD/commits"
  if [ "$n" -eq 0 ]; then ADOPT_REASON="the Run record lists no commits"; return 1; fi
  ADOPT_REASON="$n commit(s) on the package's branch"
  return 0
}

# ---------------------------------------------------------------------------
# Rendering
# ---------------------------------------------------------------------------

render_candidate_body() { # <backlog file> <heading line> <module> <ordinal> -> stdout
  backlog_block "$1" "$2"
  # Nothing rendered here names the site: the package's repository is public and installed
  # by many sites, and the plan name identifies the work without identifying a client.
  printf '\n\n---\n_Candidate %s of `%s`. Body rendered by the Drupal pipeline from the planning site'"'"'s `docs/improvements/%s.md`; edits here are overwritten._\n' "$4" "$3" "$3"
  printf '<!-- drupal-pipeline module=%s candidate=%s -->\n' "$3" "$4"
}

render_plan_section() { # <plan dir> <adopted: yes|no> <reason> -> stdout
  local dir="$1" plan spec status title
  plan="$(basename "$dir")"
  spec="$dir/spec.md"
  if [ -f "$dir/plan.md" ]; then
    status="$(plan_field "$dir/plan.md" Status | tr -d '`')"
  else
    status="spec written, tickets not yet"
  fi
  title="$( [ -f "$spec" ] && spec_title "$spec" )"
  printf '\n\n## Plan — `%s`\n\n' "$plan"
  [ -n "$title" ] && printf '**Spec:** %s\n' "$title"
  if [ "$2" = "yes" ]; then
    printf '**Status:** %s — adopted (%s)\n' "${status:-unknown}" "$3"
  else
    printf '**Status:** %s — not adopted: %s\n' "${status:-unknown}" "$3"
  fi
  if [ -f "$spec" ]; then
    local p
    p="$(spec_paragraph "$spec" "Problem Statement")"
    [ -n "$p" ] && printf '\n### Problem\n\n%s\n' "$p"
    p="$(spec_paragraph "$spec" "Solution")"
    [ -n "$p" ] && printf '\n### Solution\n\n%s\n' "$p"
  fi
  if [ -s "$TMPD/tickets" ]; then
    printf '\n### Tickets\n\n| # | Ticket | Tier | Status |\n|---|---|---|---|\n'
    awk 'BEGIN { FS = "\t" } { printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4 }' "$TMPD/tickets"
  fi
  if [ -s "$TMPD/commits" ]; then
    printf '\n### Commits\n\n'
    awk 'BEGIN { FS = "\t" } { printf "- `%s` `%s` — %s\n", $1, $2, $3 }' "$TMPD/commits"
  fi
  printf '\n<!-- drupal-pipeline plan=%s -->\n' "$plan"
}

# ---------------------------------------------------------------------------
# Commands
# ---------------------------------------------------------------------------

STATUS=0
say() { printf '%s\n' "$*"; }

cmd_slug() {
  local abs s
  abs="$(repo_abs "$REPO_ARG")" || { err "repository '$REPO_ARG' not found"; exit 1; }
  s="$(slug_of "$abs")" || { say "LOCAL $REPO_ARG: origin is not a GitHub repository"; exit 3; }
  say "$s"
}

cmd_ready() {
  if gh_ready; then say "gh ready"; exit 0; fi
  say "LOCAL: $READY_REASON"; exit 3
}

cmd_ensure_labels() {
  local abs s
  abs="$(repo_abs "$REPO_ARG")" || { err "repository '$REPO_ARG' not found"; exit 1; }
  s="$(slug_of "$abs")" || { say "LOCAL $REPO_ARG: origin is not a GitHub repository"; exit 3; }
  gh_ready || { say "LOCAL: $READY_REASON"; exit 3; }
  ensure_labels "$s" || { err "could not create labels on $s"; exit 1; }
  say "labels ready on $s"
}

cmd_list() {
  local abs s
  abs="$(repo_abs "$REPO_ARG")" || { err "repository '$REPO_ARG' not found"; exit 1; }
  s="$(slug_of "$abs")" || { say "LOCAL $REPO_ARG: origin is not a GitHub repository"; exit 3; }
  gh_ready || { say "LOCAL: $READY_REASON"; exit 3; }
  if [ -n "$BODY_OF" ]; then
    gh issue view "$BODY_OF" --repo "$s" --json body --jq .body || exit 1
    return
  fi
  gh issue list --repo "$s" --label "$LABEL_ALL" --state all --limit 200 \
    --json number,state,labels,title \
    --jq '.[] | [.number, .state, ([.labels[].name] | join(",")), .title] | @tsv' || exit 1
}

cmd_comment() {
  local abs s
  abs="$(repo_abs "$REPO_ARG")" || { err "repository '$REPO_ARG' not found"; exit 1; }
  s="$(slug_of "$abs")" || { say "LOCAL $REPO_ARG: origin is not a GitHub repository"; exit 3; }
  gh_ready || { say "LOCAL: $READY_REASON"; exit 3; }
  gh_comment "$s" "$NUMBER" "$BODY_TEXT" || exit 1
  say "ISSUE $s#$NUMBER: commented"
}

# publish_candidate <module> <ordinal|title> -> prints one ISSUE/SKIP/LOCAL line; sets PC_ISSUE
PC_ISSUE=""
publish_candidate() {
  local module="$1" which="$2" file abs slug line ord hl title status issue kind labels bodyf n action state reason cur note
  need_site
  file="$SITE/docs/improvements/$module.md"
  [ -f "$file" ] || { err "no backlog at docs/improvements/$module.md"; return 1; }
  abs="$(repo_abs "$module")" || { say "LOCAL $module: not a repository on this site — candidate stays local"; return 3; }
  slug="$(slug_of "$abs")" || { say "LOCAL $module: origin is not a GitHub repository — candidate stays local"; return 3; }
  line="$(backlog_candidates "$file" | awk -v w="$which" 'BEGIN { FS = "\t" } $1 == w || $3 == w { print; exit }')"
  [ -n "$line" ] || { err "candidate '$which' not found in docs/improvements/$module.md"; return 1; }
  ord="$(printf '%s' "$line" | cut -f1)"
  hl="$(printf '%s' "$line" | cut -f2)"
  title="$(printf '%s' "$line" | cut -f3 | tr -d '`')"
  status="$(printf '%s' "$line" | cut -f4)"
  issue="$(printf '%s' "$line" | cut -f5)"
  kind="$(status_kind "$status")"
  case "$kind" in
    open)     labels="$LABEL_ALL,$LABEL_OPEN"; state="open" ;;
    planned)  labels="$LABEL_ALL,$LABEL_PLANNED"; state="open" ;;
    rejected) labels="$LABEL_ALL,$LABEL_REJECTED"; state="closed" ;;
    *)        labels="$LABEL_ALL"; state="open" ;;
  esac
  # A triaged bug (**Category:** bug, written by /drupal-triage) carries GitHub's bug label.
  case "$(backlog_block "$file" "$hl" | sed -n 's/^\*\*Category:\*\*[[:space:]]*//p' | head -n 1 | tr 'A-Z' 'a-z')" in
    bug*) labels="$labels,$LABEL_BUG" ;;
  esac
  if [ -n "$issue" ]; then action="update"; else action="create"; fi
  if [ -n "$DRY_RUN" ]; then
    printf 'candidate\t%s\t%s\t%s\t%s %s\t%s\n' "$slug" "$title" "$action" "$state" "${labels#$LABEL_ALL,}" "status: $kind"
    return 0
  fi
  gh_ready || { say "LOCAL: $READY_REASON"; return 3; }
  ensure_labels "$slug" || { err "could not create labels on $slug"; return 1; }
  cur=""
  bodyf="$TMPD/body.candidate"
  render_candidate_body "$file" "$hl" "$module" "$ord" > "$bodyf"
  publish_scrub "$bodyf" "$slug" "${issue##*#}"
  if [ "$action" = "create" ]; then
    n="$(gh_create "$slug" "$title" "$bodyf" $(printf '%s' "$labels" | tr ',' ' '))" || { err "gh issue create failed on $slug"; return 1; }
    write_issue_backlog "$file" "$hl" "$slug#$n"
    say "ISSUE $slug#$n: created — $title"
  else
    n="${issue##*#}"
    case "$issue" in "$slug#"*) ;; *) warn "entry names $issue but the repository is $slug; updating $issue anyway" ; slug="${issue%#*}" ;; esac
    view="$(gh_view "$slug" "$n")" || { err "gh issue view failed on $slug#$n"; return 1; }
    cur="$(printf '%s' "$view" | cut -f1)"
    # A planned entry whose issue is already closed was adopted, closed with --close, or
    # folded into another plan: the local file has no "done" status by design, so the closed
    # issue IS the record. Keep it closed with the label it has — it is not a hand-reopen,
    # and a refresh must never flip it.
    if [ "$kind" = "planned" ] && [ "$cur" = "CLOSED" ]; then
      case ",$(printf '%s' "$view" | cut -f2)," in
        *",$LABEL_REJECTED,"*) labels="$LABEL_ALL,$LABEL_REJECTED" ;;
        *)                     labels="$LABEL_ALL,$LABEL_ADOPTED" ;;
      esac
    fi
    # Once a candidate is planned, the issue's title is the spec's, set by publish-plan; the
    # candidate pass keeps whatever the issue is called rather than renaming it back and
    # forth on every refresh.
    if [ "$kind" = "planned" ]; then title="$(printf '%s' "$view" | cut -f3)"; fi
    gh_update "$slug" "$n" "$title" "$bodyf" "$labels" || { err "gh issue edit failed on $slug#$n"; return 1; }
    say "ISSUE $slug#$n: updated — $title"
  fi
  [ -n "${cur:-}" ] || cur="$(gh_state "$slug" "$n")"
  if [ "$state" = "closed" ] && [ "$cur" != "CLOSED" ]; then
    reason="$(status_reason "$status")"
    gh_close "$slug" "$n" "Rejected: ${reason:-see the entry}" || { err "gh issue close failed on $slug#$n"; return 1; }
    say "ISSUE $slug#$n: closed — rejected"
  elif [ "$state" = "open" ] && [ "$cur" = "CLOSED" ] && [ "$kind" = "open" ]; then
    # The entry was set back to open (or planned) by hand — a reopening is a decision, and
    # the note after the status word is its reason: "open — reopened 2026-08-28: why".
    note="$(printf '%s' "$status" | tr -d '`*' | sed 's/^[[:space:]]*[A-Za-z]*[[:space:]]*[—-]*[[:space:]]*//')"
    gh_reopen "$slug" "$n" || { err "gh issue reopen failed on $slug#$n"; return 1; }
    gh_comment "$slug" "$n" "Reopened${note:+: $note}" || true
    say "ISSUE $slug#$n: reopened — $kind"
  fi
  PC_ISSUE="$slug#$n"
  return 0
}

# Every backlog entry that names this plan: TSV module, ordinal, heading line, title, issue
plan_candidates() { # <plan>
  local f module
  for f in "$SITE"/docs/improvements/*.md; do
    [ -f "$f" ] || continue
    module="$(basename "$f" .md)"
    backlog_candidates "$f" | awk -v m="$module" -v p="$1" '
      BEGIN { FS = "\t"; OFS = "\t" }
      {
        k = tolower($4); gsub(/[`*]/, "", k); sub(/^[ \t]+/, "", k)
        if (k !~ /^planned/) next
        if (!match($4, /docs\/plans\/[A-Za-z0-9._-]+/)) next
        if (substr($4, RSTART + 11, RLENGTH - 11) != p) next
        print m, $1, $2, $3, $5
      }'
  done
}

# publish_plan <plan> -> ISSUE/SKIP/LOCAL lines
publish_plan() {
  local plan="$1" dir owner="" owner_abs slug cand cand_line n issue title bodyf adopted reason state labels action
  local cmodule cord chl ctitle cissue cfile
  need_site
  dir="$SITE/docs/plans/$plan"
  if [ ! -f "$dir/plan.md" ] && [ ! -f "$dir/spec.md" ]; then
    err "no plan at docs/plans/$plan/ (neither plan.md nor spec.md)"; return 1
  fi
  # A spec-only plan is the state /drupal-spec leaves; tickets and commits arrive later.
  : > "$TMPD/tickets"; : > "$TMPD/commits"
  if [ -f "$dir/plan.md" ]; then
    plan_tickets "$dir/plan.md" > "$TMPD/tickets"
    plan_commits "$dir/plan.md" > "$TMPD/commits"
  fi
  plan_candidates "$plan" > "$TMPD/cands"

  # The owning package, and the owning candidate. The issue the plan already names is
  # authoritative: when several candidates point at this plan, the one whose Issue line IS
  # that issue is the plan's own candidate, and the others fold into it. Picking by file
  # order here once closed a plan's own issue as rejected and left it "tracked at" itself.
  issue=""
  [ -f "$dir/plan.md" ] && issue="$(plan_field "$dir/plan.md" Issue | tr -d '` ')"
  if [ -z "$issue" ] && [ -f "$dir/spec.md" ]; then issue="$(plan_field "$dir/spec.md" Issue | tr -d '` ')"; fi

  cand_line=""
  if [ -n "$issue" ]; then
    cand_line="$(awk -v i="$issue" 'BEGIN { FS = "\t" } { v = $5; gsub(/[` ]/, "", v) } v == i { print; exit }' "$TMPD/cands")"
    if [ -n "$cand_line" ]; then
      cmodule="$(printf '%s' "$cand_line" | cut -f1)"
      if owner_abs="$(repo_abs "$cmodule" 2>/dev/null)" && slug="$(slug_of "$owner_abs")"; then
        owner="$cmodule"
      else
        cand_line=""
      fi
    fi
  fi

  # No issue named, or no candidate carries it. Exactly one candidate names the plan → its
  # module, wherever the tickets landed: the candidate is where the work came from. Several →
  # the one whose module is the GitHub-backed target with the most tickets; the others fold
  # into it. None (a spec-first plan) → the GitHub-backed target with the most tickets.
  ncands="$(grep -c . "$TMPD/cands" 2>/dev/null)"; ncands="${ncands:-0}"
  if [ -z "$owner" ] && [ "$ncands" -eq 1 ]; then
    cmodule="$(cut -f1 "$TMPD/cands")"
    if owner_abs="$(repo_abs "$cmodule" 2>/dev/null)" && slug="$(slug_of "$owner_abs")"; then owner="$cmodule"; fi
  fi
  if [ -z "$owner" ] && [ "$ncands" -ge 2 ]; then
    while read -r count name; do
      [ -n "$name" ] || continue
      grep -q "^$name	" "$TMPD/cands" || continue
      owner_abs="$(repo_abs "$name" 2>/dev/null)" || continue
      slug="$(slug_of "$owner_abs")" || continue
      owner="$name"; break
    done <<EOF
$(ticket_targets "$dir")
EOF
    if [ -z "$owner" ]; then
      while IFS="$(printf '\t')" read -r cmodule cord chl ctitle cissue; do
        [ -n "$cmodule" ] || continue
        owner_abs="$(repo_abs "$cmodule" 2>/dev/null)" || continue
        slug="$(slug_of "$owner_abs")" || continue
        owner="$cmodule"; break
      done < "$TMPD/cands"
    fi
  fi
  if [ -z "$owner" ]; then
    while read -r count name; do
      [ -n "$name" ] || continue
      owner_abs="$(repo_abs "$name" 2>/dev/null)" || continue
      slug="$(slug_of "$owner_abs")" || continue
      owner="$name"; break
    done <<EOF
$(ticket_targets "$dir")
EOF
  fi
  if [ -z "$owner" ]; then
    say "LOCAL $plan: no GitHub-backed repository among its targets — plan stays local"
    return 3
  fi
  [ -n "$cand_line" ] || cand_line="$(awk -v m="$owner" 'BEGIN { FS = "\t" } $1 == m { print; exit }' "$TMPD/cands")"
  if [ -z "$issue" ] && [ -n "$cand_line" ]; then issue="$(printf '%s' "$cand_line" | cut -f5)"; fi
  title="$( [ -f "$dir/spec.md" ] && spec_title "$dir/spec.md" )"
  [ -n "$title" ] || title="$(printf '%s' "$cand_line" | cut -f4 | tr -d '`')"
  [ -n "$title" ] || title="$plan"

  if plan_adopted "$dir/plan.md"; then adopted="yes"; else adopted="no"; fi
  reason="$ADOPT_REASON"
  if [ "$adopted" = "yes" ] || [ -n "$FORCE_CLOSE" ]; then state="closed"; else state="open"; fi
  # A closed plan issue is an adopted one; the label says so instead of a stale "planned".
  if [ "$state" = "closed" ]; then labels="$LABEL_ALL,$LABEL_ADOPTED"; else labels="$LABEL_ALL,$LABEL_PLANNED"; fi
  if [ -n "$issue" ]; then action="update"; else action="create"; fi

  if [ -n "$DRY_RUN" ]; then
    printf 'plan\t%s\t%s\t%s\t%s %s\t%s\n' "$slug" "$title" "$action" "$state" "${labels#$LABEL_ALL,}" "$reason"
    while IFS="$(printf '\t')" read -r cmodule cord chl ctitle cissue; do
      [ -n "$cmodule" ] && [ "$cmodule	$cord" != "$(printf '%s' "$cand_line" | cut -f1,2)" ] || continue
      printf 'candidate\t%s\t%s\tfold\tclosed %s\tfolded into %s\n' "$(slug_of "$(repo_abs "$cmodule")" 2>/dev/null || printf local)" "$(printf '%s' "$ctitle" | tr -d '`')" "$LABEL_REJECTED" "$plan"
    done < "$TMPD/cands"
    return 0
  fi

  gh_ready || { say "LOCAL: $READY_REASON"; return 3; }
  ensure_labels "$slug" || { err "could not create labels on $slug"; return 1; }
  bodyf="$TMPD/body.plan"
  if [ -n "$cand_line" ]; then
    cfile="$SITE/docs/improvements/$owner.md"
    render_candidate_body "$cfile" "$(printf '%s' "$cand_line" | cut -f3)" "$owner" "$(printf '%s' "$cand_line" | cut -f2)" | sed '/^<!-- drupal-pipeline /d' > "$bodyf"
  else
    : > "$bodyf"
  fi
  render_plan_section "$dir" "$adopted" "$reason" >> "$bodyf"
  publish_scrub "$bodyf" "$slug" "${issue##*#}"

  if [ "$action" = "create" ]; then
    n="$(gh_create "$slug" "$title" "$bodyf" $(printf '%s' "$labels" | tr ',' ' '))" || { err "gh issue create failed on $slug"; return 1; }
    say "ISSUE $slug#$n: created — $title"
  else
    n="${issue##*#}"
    case "$issue" in "$slug#"*) ;; *) slug="${issue%#*}" ;; esac
    gh_update "$slug" "$n" "$title" "$bodyf" "$labels" || { err "gh issue edit failed on $slug#$n"; return 1; }
    say "ISSUE $slug#$n: updated — $title"
  fi
  [ -f "$dir/plan.md" ] && write_issue_meta "$dir/plan.md" Spec "$slug#$n"
  [ -f "$dir/spec.md" ] && write_issue_meta "$dir/spec.md" Plan "$slug#$n"
  if [ -n "$cand_line" ]; then
    write_issue_backlog "$SITE/docs/improvements/$owner.md" "$(printf '%s' "$cand_line" | cut -f3)" "$slug#$n"
  fi
  if [ "$state" = "closed" ] && [ "$(gh_state "$slug" "$n")" != "CLOSED" ]; then
    if [ "$adopted" = "yes" ]; then
      gh_close "$slug" "$n" "Adopted: $reason." || { err "gh issue close failed on $slug#$n"; return 1; }
    else
      gh_close "$slug" "$n" "Closed (--close)." || { err "gh issue close failed on $slug#$n"; return 1; }
    fi
    say "ISSUE $slug#$n: closed — adopted"
  fi

  # Every other candidate that planned the same work — in another backlog or the same
  # one ("absorbed by #1") — is folded into it.
  while IFS="$(printf '\t')" read -r cmodule cord chl ctitle cissue; do
    [ -n "$cmodule" ] && [ "$cmodule	$cord" != "$(printf '%s' "$cand_line" | cut -f1,2)" ] || continue
    # Never fold the plan's own issue, whatever candidate claims it — folding it would close
    # the issue this very publish just wrote and point it at itself.
    [ "$(printf '%s' "$cissue" | tr -d '` ')" != "$slug#$n" ] || continue
    local cabs cslug cn cfile_f
    cabs="$(repo_abs "$cmodule" 2>/dev/null)" || continue
    cslug="$(slug_of "$cabs")" || continue
    ensure_labels "$cslug" || continue
    cfile_f="$SITE/docs/improvements/$cmodule.md"
    printf 'Folded into `%s`, tracked at %s#%s.\n\n<!-- drupal-pipeline module=%s candidate=%s -->\n' "$plan" "$slug" "$n" "$cmodule" "$cord" > "$TMPD/body.fold"
    if [ -n "$cissue" ]; then
      cn="${cissue##*#}"; cslug="${cissue%#*}"
      gh_update "$cslug" "$cn" "$(printf '%s' "$ctitle" | tr -d '`')" "$TMPD/body.fold" "$LABEL_ALL,$LABEL_REJECTED" 2>/dev/null || true
    else
      cn="$(gh_create "$cslug" "$(printf '%s' "$ctitle" | tr -d '`')" "$TMPD/body.fold" "$LABEL_ALL" "$LABEL_REJECTED")" || continue
      # Heading lines move once an Issue line is inserted above them: read this one fresh.
      chl="$(backlog_candidates "$cfile_f" | awk -F'\t' -v o="$cord" '$1 == o { print $2; exit }')"
      write_issue_backlog "$cfile_f" "$chl" "$cslug#$cn"
    fi
    if [ "$(gh_state "$cslug" "$cn")" != "CLOSED" ]; then
      gh_close "$cslug" "$cn" "Folded into \`$plan\` — see $slug#$n." || true
    fi
    say "ISSUE $cslug#$cn: folded into $plan"
  done < "$TMPD/cands"
  return 0
}

cmd_backfill() {
  local f module line ord issue title rc any="" d plan pissue
  need_site
  if [ -z "$DRY_RUN" ]; then
    gh_ready || { say "LOCAL: $READY_REASON"; exit 3; }
  else
    printf 'KIND\tREPO\tTITLE\tACTION\tRESULT\tWHY\n'
  fi
  for f in "$SITE"/docs/improvements/*.md; do
    [ -f "$f" ] || continue
    module="$(basename "$f" .md)"
    backlog_candidates "$f" > "$TMPD/bf.$module"
    while IFS="$(printf '\t')" read -r ord _hl title _status issue; do
      [ -n "$ord" ] || continue
      any=1
      if [ -n "$issue" ] && [ -z "$REFRESH" ]; then
        [ -n "$DRY_RUN" ] && printf 'candidate\t%s\t%s\tskip\t—\talready %s\n' "$module" "$(printf '%s' "$title" | tr -d '`')" "$issue"
        continue
      fi
      publish_candidate "$module" "$ord"; rc=$?
      [ "$rc" -eq 1 ] && STATUS=1
      [ -n "$DRY_RUN" ] || sleep "${ISSUES_PACE:-1}"
    done < "$TMPD/bf.$module"
  done
  for d in "$SITE"/docs/plans/*/; do
    [ -f "$d/plan.md" ] || [ -f "$d/spec.md" ] || continue
    any=1
    plan="$(basename "$d")"
    pissue=""
    [ -f "$d/plan.md" ] && pissue="$(plan_field "$d/plan.md" Issue | tr -d '` ')"
    if [ -z "$pissue" ] && [ -f "$d/spec.md" ]; then pissue="$(plan_field "$d/spec.md" Issue | tr -d '` ')"; fi
    if [ -n "$pissue" ] && [ -z "$REFRESH" ]; then
      [ -n "$DRY_RUN" ] && printf 'plan\t—\t%s\tskip\t—\talready %s\n' "$plan" "$pissue"
      continue
    fi
    publish_plan "$plan"; rc=$?
    [ "$rc" -eq 1 ] && STATUS=1
    [ -n "$DRY_RUN" ] || sleep "${ISSUES_PACE:-1}"
  done
  [ -n "$any" ] || { say "LOCAL: nothing to publish under docs/improvements/ or docs/plans/"; exit 3; }
  exit "$STATUS"
}

case "$CMD" in
  slug) cmd_slug ;;
  ready) cmd_ready ;;
  ensure-labels) cmd_ensure_labels ;;
  list) cmd_list ;;
  comment) cmd_comment ;;
  publish-candidate) publish_candidate "$MODULE" "$CANDIDATE"; exit $? ;;
  publish-plan) publish_plan "$PLAN"; exit $? ;;
  backfill) cmd_backfill ;;
esac
