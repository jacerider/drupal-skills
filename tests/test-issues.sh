#!/usr/bin/env bash
# issues.sh — one GitHub issue per unit of work: slug and readiness, publishing a candidate
# and a plan, adoption derived from git, folding, the backfill and its dry run.

TMP="$(new_tmpdir)"
export FAKE_LOG="$TMP/fake.log"
export FAKE_GH_STATE="$TMP/gh-state"
export FAKE_GH_AUTH=yes

# A package repository on GitHub with a develop branch and one commit on it.
#   make_pkg <dir> <origin-url>  -> prints the develop commit's short sha
make_pkg() {
  mkdir -p "$1"
  git -C "$1" init -q
  git -C "$1" config user.email verify@test
  git -C "$1" config user.name verify
  git -C "$1" checkout -q -b develop
  printf '<?php\n' > "$1/pkg.module"
  git -C "$1" add pkg.module
  git -C "$1" commit -q -m "init"
  git -C "$1" remote add origin "$2"
  printf '<?php\n// one\n' > "$1/pkg.module"
  git -C "$1" commit -q -am "feat: one"
  git -C "$1" rev-parse --short HEAD
}

# The fixture site: contract, three packages, three backlogs, four plans.
#   build_site <dir>
build_site() {
  local S="$1" sha1 sha2
  make_git_repo "$S" >/dev/null
  mkdir -p "$S/.claude" "$S/docs/improvements" "$S/web/modules/contrib"
  sha1="$(make_pkg "$S/web/modules/contrib/pkg" git@github.com:jacerider/pkg.git)"
  # an unmerged commit on a feature branch of pkg
  git -C "$S/web/modules/contrib/pkg" checkout -q -b feature/p2
  printf '<?php\n// two\n' > "$S/web/modules/contrib/pkg/pkg.module"
  git -C "$S/web/modules/contrib/pkg" commit -q -am "feat: two"
  sha2="$(git -C "$S/web/modules/contrib/pkg" rev-parse --short HEAD)"
  git -C "$S/web/modules/contrib/pkg" checkout -q develop
  make_pkg "$S/web/modules/contrib/other" https://github.com/jacerider/other.git >/dev/null
  make_pkg "$S/web/modules/contrib/nogh" https://example.com/nogh.git >/dev/null

  cat > "$S/.claude/drupal.md" <<'EOF'
# Site contract: fixture

## Site

- **DDEV project:** `fix`

## Repositories

A run commits inside the site repo, and inside any `web/modules/contrib/*` or
`web/themes/contrib/*` git checkout whose remote is `github.com/jacerider/*`. Nothing else.
EOF

  cat > "$S/docs/improvements/pkg.md" <<'EOF'
# Improvements: pkg

### First candidate

**Strength:** Strong
**Where:** `src/A.php`
**Friction:** it hurts, with evidence
**Change:** fix it
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p1/` on fix

---

### Second `candidate`

**Category:** bug
**Strength:** Worth exploring
**Where:** x, seen on othersite and on fix
**Friction:** y, shared by roughly thirty sites and 41 Twig call sites
**Change:** z
**Blast radius:** internals only
**Verified by:** lint
**Status:** open

---

### Third candidate

**Strength:** Speculative
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** lint
**Status:** rejected — not worth it, and two of its
three sites disagree

---

### Fourth candidate

**Strength:** Strong
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p5/`

---

### Absorbed by the first

**Strength:** Worth exploring
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p1/` (absorbed by #1)

## Batches

### Batch — pkg, 2026-08-28

| Plan | Tickets |
|---|---|
| p1 | 2 |
EOF

  cat > "$S/docs/improvements/other.md" <<'EOF'
# Improvements: other

### Same work seen from other

**Strength:** Strong
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p1/`
EOF

  cat > "$S/docs/improvements/nogh.md" <<'EOF'
# Improvements: nogh

### Local only

**Strength:** Strong
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** open
EOF

  # p1: complete, adopted (sha1 on develop), from candidate 1 of pkg (and other's)
  mkdir -p "$S/docs/plans/p1/tickets"
  cat > "$S/docs/plans/p1/plan.md" <<EOF
# Plan: p1

**Status:** complete
**Spec:** [spec.md](spec.md)
**Created:** 2026-08-28

## Objective

Make one promise true.

## Run record

- **Snapshot:** \`p1-1\`
- **Branches:** \`feature/p1\` in: \`web/modules/contrib/pkg\`
- **Commits:** (appended as the run makes them)
  - \`pkg\` \`$sha1\` — ✨ feat: one (ticket 01)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | The first slice | — | pkg | unit | — | complete |
| 02 | The second slice | 01 | pkg | lint | — | complete |
EOF
  cat > "$S/docs/plans/p1/spec.md" <<'EOF'
# Spec: Alt reaches the image

**Plan:** `p1`

## Problem Statement

Nothing reaches the image today.
Second line of the same paragraph.

Another paragraph that is not the first.

## Solution

One derivation behind every render path.
EOF
  printf '# 01 — The first slice\n\n**Blocked by:** None\n**Target:** pkg\n**Tier:** unit\n**Status:** complete\n' > "$S/docs/plans/p1/tickets/01-first.md"
  printf '# 02 — The second slice\n\n**Blocked by:** 01\n**Target:** pkg\n**Tier:** lint\n**Status:** complete\n' > "$S/docs/plans/p1/tickets/02-second.md"

  # p2: complete but its commit is on an unmerged branch; spec-first (no candidate)
  mkdir -p "$S/docs/plans/p2/tickets"
  cat > "$S/docs/plans/p2/plan.md" <<EOF
# Plan: p2

**Status:** complete
**Spec:** [spec.md](spec.md)

## Run record

- **Commits:** (appended as the run makes them)
  - \`pkg\` \`$sha2\` — ✨ feat: two (ticket 01)

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | Only slice | — | pkg | lint | — | complete |
EOF
  printf '# Spec: Two of them\n\n## Problem Statement\n\nP.\n\n## Solution\n\nS.\n' > "$S/docs/plans/p2/spec.md"
  printf '# 01 — Only slice\n\n**Target:** pkg\n**Tier:** lint\n**Status:** complete\n' > "$S/docs/plans/p2/tickets/01-only.md"

  # p3: site-only; p4: targets a package with no GitHub remote
  mkdir -p "$S/docs/plans/p3/tickets" "$S/docs/plans/p4/tickets"
  printf '# Plan: p3\n\n**Status:** ready\n**Spec:** [spec.md](spec.md)\n\n## Tickets\n\n| # | Title | Target | Tier | Status |\n|---|---|---|---|---|\n| 01 | Site thing | fix | config | pending |\n' > "$S/docs/plans/p3/plan.md"
  printf '# 01 — Site thing\n\n**Target:** fix\n**Tier:** config\n**Status:** pending\n' > "$S/docs/plans/p3/tickets/01-site.md"
  printf '# Plan: p4\n\n**Status:** ready\n**Spec:** [spec.md](spec.md)\n\n## Tickets\n\n| # | Title | Target | Tier | Status |\n|---|---|---|---|---|\n| 01 | Nogh thing | nogh | lint | pending |\n' > "$S/docs/plans/p4/plan.md"
  printf '# 01 — Nogh thing\n\n**Target:** nogh\n**Tier:** lint\n**Status:** pending\n' > "$S/docs/plans/p4/tickets/01-nogh.md"

  # p6: spec-first, complete and adopted, with every commit-line shape a Run record has used
  local site_sha
  site_sha="$(git -C "$S" rev-parse --short HEAD)"
  mkdir -p "$S/docs/plans/p6/tickets"
  cat > "$S/docs/plans/p6/plan.md" <<EOF
# Plan: p6

**Status:** complete
**Spec:** [spec.md](spec.md)

## Run record

- **Snapshot:** \`p6-1\`
- **Commits:**
  - pkg \`$sha1\` — ✨ feat: one (01)
  - \`fix (site)\` \`$site_sha\` — 🔧 chore: site leg (ticket 01)
  | Repository | Commit | Subject | Ticket |
  |---|---|---|---|
  | pkg | \`$sha1\` | ✨ feat: one again | 02 |
- **Adopted:** yes.

## Tickets

| # | Title | Blocked by | Target | Tier | Isolated | Status |
|---|---|---|---|---|---|---|
| 01 | Slice | — | pkg, fix | lint | — | complete |
| 02 | Slice two | 01 | pkg | lint | — | complete |
EOF
  printf '# Spec: Six shapes\n\n**Plan:** `p6`\n\n## Problem Statement\n\nP6.\n\n## Solution\n\nS6.\n' > "$S/docs/plans/p6/spec.md"
  printf '# 01 — Slice\n\n**Target:** pkg, fix\n**Tier:** lint\n**Status:** complete\n' > "$S/docs/plans/p6/tickets/01-slice.md"
  printf '# 02 — Slice two\n\n**Target:** pkg\n**Tier:** lint\n**Status:** complete\n' > "$S/docs/plans/p6/tickets/02-two.md"

  # p7: its only candidate lives in other's backlog, but every ticket targets pkg
  mkdir -p "$S/docs/plans/p7/tickets"
  printf '# Plan: p7\n\n**Status:** ready\n**Spec:** [spec.md](spec.md)\n\n## Tickets\n\n| # | Title | Target | Tier | Status |\n|---|---|---|---|---|\n| 01 | Pkg work | pkg | lint | pending |\n' > "$S/docs/plans/p7/plan.md"
  printf '# Spec: Seven from other\n\n**Plan:** `p7`\n\n## Problem Statement\n\nP7.\n\n## Solution\n\nS7.\n' > "$S/docs/plans/p7/spec.md"
  printf '# 01 — Pkg work\n\n**Target:** pkg\n**Tier:** lint\n**Status:** pending\n' > "$S/docs/plans/p7/tickets/01-pkg.md"
  cat >> "$S/docs/improvements/other.md" <<'EOF'

---

### Other owns seven

**Strength:** Strong
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p7/`

---

### Rejected, mentions a plan

**Strength:** Speculative
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** lint
**Status:** rejected — folded; arrives in docs/plans/p1/
EOF

  # p5: spec only — the state /drupal-spec leaves before /drupal-tickets runs
  mkdir -p "$S/docs/plans/p5"
  printf '# Spec: Five alive\n\n**Plan:** `p5`\n**Status:** ready\n\n## Problem Statement\n\nP5.\n\n## Solution\n\nS5.\n' > "$S/docs/plans/p5/spec.md"
}

reset_gh() { rm -rf "$FAKE_GH_STATE"; mkdir -p "$FAKE_GH_STATE"; : > "$FAKE_LOG"; }

S="$TMP/site"
build_site "$S"
reset_gh

# --- arguments -------------------------------------------------------------------
run_issues "$S" --help >/dev/null 2>&1
assert_exit "it exits 0 for --help" 0 $?
err="$(run_issues "$S" nope 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 2 for an unknown command" 2 "$code"
err="$(run_issues "$S" publish-candidate --candidate 1 2>&1 >/dev/null)"; code=$?
assert_exit "publish-candidate without --module exits 2" 2 "$code"
err="$(run_issues "$S" comment pkg 1 2>&1 >/dev/null)"; code=$?
assert_exit "comment without --body exits 2" 2 "$code"

# --- slug and readiness ----------------------------------------------------------
assert_eq "it derives the slug from an ssh origin" "jacerider/pkg" "$(run_issues "$S" slug pkg 2>/dev/null)"
assert_eq "it derives the slug from an https origin" "jacerider/other" "$(run_issues "$S" slug web/modules/contrib/other 2>/dev/null)"
out="$(run_issues "$S" slug nogh 2>/dev/null)"; code=$?
assert_exit "a non-GitHub origin exits 3" 3 "$code"
assert_contains "it says the repository is local" "$out" "LOCAL nogh"

out="$(FAKE_GH_AUTH=no run_issues "$S" ready 2>/dev/null)"; code=$?
assert_exit "not logged in exits 3" 3 "$code"
assert_contains "it says how to log in" "$out" "gh auth login"
out="$(env -u CLAUDE_PROJECT_DIR PATH=/usr/bin:/bin "$ISSUES_SRC" ready --site "$S" 2>/dev/null)"; code=$?
assert_exit "no gh at all exits 3" 3 "$code"
assert_contains "it says gh is not installed" "$out" "not installed"
assert_eq "logged in exits 0" "gh ready" "$(run_issues "$S" ready 2>/dev/null)"

# --- publish-candidate ------------------------------------------------------------
out="$(run_issues "$S" publish-candidate --module pkg --candidate 2 2>&1)"; code=$?
assert_exit "an open candidate publishes with exit 0" 0 "$code"
assert_contains "it reports the created issue with the title unbackticked" "$out" "ISSUE jacerider/pkg#1: created — Second candidate"
assert_contains "it creates on the package repository with both labels" "$(cat "$FAKE_LOG")" "issue create --repo jacerider/pkg --title Second candidate --body-file"
assert_contains "the create carries status:open" "$(cat "$FAKE_LOG")" "--label improve --label status:open"
assert_contains "the body carries the entry" "$(cat "$FAKE_GH_STATE/1.body")" "**Strength:** Worth exploring"
assert_contains "the body carries the footer" "$(cat "$FAKE_GH_STATE/1.body")" "<!-- drupal-pipeline module=pkg candidate=2 -->"
assert_contains "a Category: bug entry carries GitHub's bug label" "$(cat "$FAKE_GH_STATE/1.labels")" "bug"
assert_contains "site names in the quoted entry are replaced" "$(cat "$FAKE_GH_STATE/1.body")" "x, seen on another site and on this site"
assert_not_contains "the other site's name never reaches the body" "$(cat "$FAKE_GH_STATE/1.body")" "othersite"
assert_contains "a count of sites becomes many sites" "$(cat "$FAKE_GH_STATE/1.body")" "y, shared by many sites and 41 Twig call sites"
assert_not_contains "the number never reaches the body" "$(cat "$FAKE_GH_STATE/1.body")" "thirty"
assert_contains "replacements are reported" "$out" "WARN jacerider/pkg: 3 site name(s) or count(s) replaced"
assert_not_contains "the body does not carry an Issue line" "$(cat "$FAKE_GH_STATE/1.body")" "**Issue:**"
assert_contains "the entry gains the Issue line before its Status" "$(grep -B1 '^\*\*Status:\*\* open' "$S/docs/improvements/pkg.md")" "**Issue:** jacerider/pkg#1"
assert_contains "labels were ensured on the repository" "$(cat "$FAKE_LOG")" "label create improve --repo jacerider/pkg"

: > "$FAKE_LOG"
out="$(run_issues "$S" publish-candidate --module pkg --candidate 2 2>&1)"; code=$?
assert_contains "a second publish updates instead of creating" "$out" "ISSUE jacerider/pkg#1: updated"
assert_not_contains "no second create" "$(cat "$FAKE_LOG")" "issue create"
assert_eq "the Issue line is written once" "1" "$(grep -c '^\*\*Issue:\*\* jacerider/pkg#1' "$S/docs/improvements/pkg.md")"

out="$(run_issues "$S" publish-candidate --module pkg --candidate "Third candidate" 2>&1)"; code=$?
assert_exit "a rejected candidate publishes by title" 0 "$code"
assert_contains "it is closed" "$out" "ISSUE jacerider/pkg#2: closed — rejected"
assert_eq "the issue state is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/2.state")"
assert_contains "it carries the rejected label" "$(cat "$FAKE_GH_STATE/2.labels")" "rejected"
assert_contains "the closing comment carries the reason" "$(cat "$FAKE_GH_STATE/2.comments")" "not worth it"
assert_contains "a wrapped reason is carried whole" "$(cat "$FAKE_GH_STATE/2.comments")" "three sites disagree"

# reopening is a decision recorded in the entry; the issue follows
perl -0pi -e 's/\*\*Status:\*\* rejected — not worth it, and two of its\nthree sites disagree/**Status:** open — reopened 2026-08-28: level 6 is now the gate/' "$S/docs/improvements/pkg.md"
out="$(run_issues "$S" publish-candidate --module pkg --candidate 3 2>&1)"; code=$?
assert_exit "a rejected entry set back to open publishes" 0 "$code"
assert_contains "it reopens the issue" "$out" "ISSUE jacerider/pkg#2: reopened — open"
assert_eq "the issue is OPEN again" "OPEN" "$(cat "$FAKE_GH_STATE/2.state")"
assert_contains "it carries status:open" "$(cat "$FAKE_GH_STATE/2.labels")" "status:open"
assert_not_contains "the rejected label is gone" "$(cat "$FAKE_GH_STATE/2.labels")" "rejected"
assert_contains "the reopening comment carries the reason" "$(cat "$FAKE_GH_STATE/2.comments")" "Reopened: reopened 2026-08-28: level 6 is now the gate"
assert_not_contains "the reopening comment does not name the site" "$(cat "$FAKE_GH_STATE/2.comments")" "on fix"

: > "$FAKE_LOG"
out="$(run_issues "$S" publish-candidate --module nogh --candidate 1 2>&1)"; code=$?
assert_exit "a package without GitHub exits 3" 3 "$code"
assert_contains "it says the candidate stays local" "$out" "LOCAL nogh"
assert_empty "no gh call for a local package" "$(cat "$FAKE_LOG")"

# --- publish-plan ------------------------------------------------------------------
: > "$FAKE_LOG"
out="$(run_issues "$S" publish-plan --plan p1 2>&1)"; code=$?
assert_exit "an adopted plan publishes with exit 0" 0 "$code"
assert_contains "it creates the plan's issue from the candidate" "$out" "ISSUE jacerider/pkg#3: created — Alt reaches the image"
assert_contains "it closes it as adopted" "$out" "ISSUE jacerider/pkg#3: closed — adopted"
assert_eq "the issue is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/3.state")"
assert_contains "the closing comment says adopted" "$(cat "$FAKE_GH_STATE/3.comments")" "Adopted: "
assert_not_contains "the closing comment does not name the site" "$(cat "$FAKE_GH_STATE/3.comments")" "on fix"
assert_contains "an adopted plan is labelled adopted, not planned" "$(cat "$FAKE_GH_STATE/3.labels")" "adopted"
assert_not_contains "the planned label is gone once adopted" "$(cat "$FAKE_GH_STATE/3.labels")" "status:planned"
body="$(cat "$FAKE_GH_STATE/3.body")"
assert_contains "the body carries the candidate entry" "$body" "**Friction:** it hurts, with evidence"
assert_contains "the body carries the plan heading" "$body" "## Plan — \`p1\`"
assert_contains "the status tail's site name is replaced" "$body" "planned → \`docs/plans/p1/\` on this site"
assert_not_contains "the site's own name never reaches the body" "$body" "on fix"
assert_not_contains "no rendered body names the site" "$(cat "$FAKE_GH_STATE"/*.body)" "fix**"
assert_not_contains "no rendered marker names the site" "$(cat "$FAKE_GH_STATE"/*.body)" "site="
assert_contains "the body says adopted" "$body" "adopted (1 commit(s) on the package's branch)"
assert_contains "the body carries the problem paragraph" "$body" "Nothing reaches the image today."
assert_not_contains "only the first paragraph is quoted" "$body" "Another paragraph"
assert_contains "the body carries the ticket table" "$body" "| 01 | The first slice | unit | complete |"
assert_contains "the body carries the commit" "$body" "feat: one (ticket 01)"
assert_contains "the body carries the plan footer" "$body" "<!-- drupal-pipeline plan=p1 -->"
assert_contains "plan.md gains the Issue line after Spec" "$(grep -A1 '^\*\*Spec:\*\*' "$S/docs/plans/p1/plan.md")" "**Issue:** jacerider/pkg#3"
assert_contains "the originating candidate gains the Issue line" "$(grep -B1 'planned → `docs/plans/p1/`' "$S/docs/improvements/pkg.md")" "**Issue:** jacerider/pkg#3"
assert_contains "the second candidate for the same plan is folded" "$out" "ISSUE jacerider/other#4: folded into p1"
assert_eq "the folded issue is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/4.state")"
assert_contains "the folded issue carries rejected" "$(cat "$FAKE_GH_STATE/4.labels")" "rejected"
assert_contains "the folded issue points at the plan's issue" "$(cat "$FAKE_GH_STATE/4.comments")" "jacerider/pkg#3"
assert_contains "other.md gains its Issue line" "$(cat "$S/docs/improvements/other.md")" "**Issue:** jacerider/other#4"
assert_contains "a same-backlog candidate absorbed by the plan is folded too" "$out" "ISSUE jacerider/pkg#5: folded into p1"
assert_eq "the absorbed candidate is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/5.state")"

# A refresh never reopens what adoption (or a fold) closed: a planned entry whose issue is
# closed IS the record — the local file has no "done" status by design.
before3="$(cat "$FAKE_GH_STATE/3.comments")"; before5="$(cat "$FAKE_GH_STATE/5.comments")"
out="$(run_issues "$S" publish-candidate --module pkg --candidate 1 2>&1)"; code=$?
assert_exit "re-publishing the adopted candidate exits 0" 0 "$code"
assert_contains "it updates the adopted issue" "$out" "ISSUE jacerider/pkg#3: updated"
assert_not_contains "it never reopens an adopted issue" "$out" "reopened"
assert_eq "the adopted issue stays CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/3.state")"
assert_contains "the adopted label survives a refresh" "$(cat "$FAKE_GH_STATE/3.labels")" "adopted"
assert_not_contains "no planned label is reintroduced" "$(cat "$FAKE_GH_STATE/3.labels")" "status:planned"
assert_eq "no comment is added to the adopted issue" "$before3" "$(cat "$FAKE_GH_STATE/3.comments")"
assert_eq "the spec's title survives a candidate refresh" "Alt reaches the image" "$(cat "$FAKE_GH_STATE/3.title")"
out="$(run_issues "$S" publish-candidate --module pkg --candidate "Absorbed by the first" 2>&1)"; code=$?
assert_eq "the folded issue stays CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/5.state")"
assert_contains "the folded issue keeps rejected" "$(cat "$FAKE_GH_STATE/5.labels")" "rejected"
assert_not_contains "the folded issue is not relabelled adopted" "$(cat "$FAKE_GH_STATE/5.labels")" "adopted"
assert_eq "no comment is added to the folded issue" "$before5" "$(cat "$FAKE_GH_STATE/5.comments")"

: > "$FAKE_LOG"
out="$(run_issues "$S" publish-plan --plan p1 2>&1)"; code=$?
assert_contains "a second publish-plan updates" "$out" "ISSUE jacerider/pkg#3: updated"
assert_not_contains "no create on the second run" "$(cat "$FAKE_LOG")" "issue create"
assert_eq "plan.md keeps one Issue line" "1" "$(grep -c '^\*\*Issue:\*\*' "$S/docs/plans/p1/plan.md")"

out="$(run_issues "$S" publish-plan --plan p2 2>&1)"; code=$?
assert_exit "an unadopted plan publishes with exit 0" 0 "$code"
assert_contains "it creates a spec-first issue with the spec title" "$out" "ISSUE jacerider/pkg#6: created — Two of them"
assert_eq "it stays OPEN" "OPEN" "$(cat "$FAKE_GH_STATE/6.state")"
assert_contains "the body says why it is not adopted" "$(cat "$FAKE_GH_STATE/6.body")" "not adopted: commit"
assert_contains "the reason names the branch" "$(cat "$FAKE_GH_STATE/6.body")" "is not on pkg's develop"

out="$(run_issues "$S" publish-plan --plan p2 --close 2>&1)"; code=$?
assert_contains "--close closes an unadopted plan" "$out" "ISSUE jacerider/pkg#6: closed"
assert_eq "it is CLOSED after --close" "CLOSED" "$(cat "$FAKE_GH_STATE/6.state")"

: > "$FAKE_LOG"
out="$(run_issues "$S" publish-plan --plan p3 2>&1)"; code=$?
assert_exit "a site-only plan exits 3" 3 "$code"
assert_contains "it says the plan stays local" "$out" "LOCAL p3"
out="$(run_issues "$S" publish-plan --plan p4 2>&1)"; code=$?
assert_exit "a plan on a package without GitHub exits 3" 3 "$code"
assert_empty "no gh call for local plans" "$(cat "$FAKE_LOG")"

out="$(run_issues "$S" publish-plan --plan p5 2>&1)"; code=$?
assert_exit "a spec-only plan publishes with exit 0" 0 "$code"
assert_contains "it creates from the candidate with the spec's title" "$out" "ISSUE jacerider/pkg#7: created — Five alive"
assert_eq "a spec-only plan stays OPEN" "OPEN" "$(cat "$FAKE_GH_STATE/7.state")"
assert_contains "the body says the tickets are not written" "$(cat "$FAKE_GH_STATE/7.body")" "tickets not written yet"
assert_contains "spec.md gains the Issue line after Plan" "$(grep -A1 '^\*\*Plan:\*\*' "$S/docs/plans/p5/spec.md")" "**Issue:** jacerider/pkg#7"
assert_contains "the fourth candidate gains the Issue line" "$(grep -B1 'docs/plans/p5/' "$S/docs/improvements/pkg.md")" "**Issue:** jacerider/pkg#7"

out="$(run_issues "$S" publish-plan --plan p6 2>&1)"; code=$?
assert_exit "every commit-line shape is read" 0 "$code"
assert_contains "the mixed Run record is adopted on three commits" "$(cat "$FAKE_GH_STATE/8.body")" "adopted (3 commit(s) on the package's branch)"
assert_contains "a bare-repo line is read" "$(cat "$FAKE_GH_STATE/8.body")" "feat: one (01)"
assert_contains "a site-row line is read" "$(cat "$FAKE_GH_STATE/8.body")" "\`site\` \`$(git -C "$S" rev-parse --short HEAD)\` — 🔧 chore: site leg (ticket 01)"
assert_contains "a table row is read" "$(cat "$FAKE_GH_STATE/8.body")" "feat: one again (ticket 02)"
assert_eq "the spec-first plan is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/8.state")"

out="$(run_issues "$S" publish-plan --plan p7 2>&1)"; code=$?
assert_exit "a plan whose only candidate sits in another package publishes" 0 "$code"
assert_contains "it attaches to that candidate's repository, not the tickets' target" "$out" "ISSUE jacerider/other#9: created — Seven from other"
assert_not_contains "nothing is folded when one candidate names the plan" "$out" "folded"

# --- two same-module candidates, the spec names the later one's issue ---------------------
# Regression: publish_plan once picked the owning candidate by file order, closed the plan's
# own issue as rejected and left it "tracked at" itself (neo_loader#14).
cat >> "$S/docs/improvements/other.md" <<'EOF'

---

### Absorbed sibling

**Strength:** Weak
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** lint
**Status:** planned → `docs/plans/p8/` (absorbed by the next entry)

---

### Owns the plan

**Strength:** Strong
**Where:** x
**Friction:** y
**Change:** z
**Blast radius:** internals only
**Verified by:** unit
**Status:** planned → `docs/plans/p8/`
EOF
out="$(run_issues "$S" publish-candidate --module other --candidate "Absorbed sibling" 2>&1)"
assert_contains "the sibling gets its own issue" "$out" "ISSUE jacerider/other#10: created"
out="$(run_issues "$S" publish-candidate --module other --candidate "Owns the plan" 2>&1)"
assert_contains "the owner gets its own issue" "$out" "ISSUE jacerider/other#11: created"
mkdir -p "$S/docs/plans/p8"
printf '# Spec: Eight owns\n\n**Plan:** `p8`\n**Issue:** jacerider/other#11\n**Status:** ready\n\n## Problem Statement\n\nP8.\n\n## Solution\n\nS8.\n' > "$S/docs/plans/p8/spec.md"
out="$(run_issues "$S" publish-plan --plan p8 2>&1)"; code=$?
assert_exit "the two-candidate plan publishes" 0 "$code"
assert_contains "the issue the spec names is the plan's issue" "$out" "ISSUE jacerider/other#11: updated — Eight owns"
assert_eq "the plan's own issue stays OPEN" "OPEN" "$(cat "$FAKE_GH_STATE/11.state")"
assert_contains "it keeps the planned label" "$(cat "$FAKE_GH_STATE/11.labels")" "status:planned"
assert_not_contains "the plan's own issue is never folded" "$out" "ISSUE jacerider/other#11: folded"
assert_contains "the earlier candidate folds instead" "$out" "ISSUE jacerider/other#10: folded into p8"
assert_eq "the folded sibling is CLOSED" "CLOSED" "$(cat "$FAKE_GH_STATE/10.state")"
assert_contains "the folded sibling points at the plan's issue" "$(cat "$FAKE_GH_STATE/10.body")" "jacerider/other#11"

# The damaged-ledger shape: both candidates claim the plan's issue. Nothing self-folds.
sed -i.bak 's|\*\*Issue:\*\* jacerider/other#10|**Issue:** jacerider/other#11|' "$S/docs/improvements/other.md" && rm -f "$S/docs/improvements/other.md.bak"
out="$(run_issues "$S" publish-plan --plan p8 2>&1)"; code=$?
assert_exit "the damaged ledger still publishes" 0 "$code"
assert_contains "the plan's issue is still the one updated" "$out" "ISSUE jacerider/other#11: updated"
assert_not_contains "nothing is folded when both claim the plan's issue" "$out" "folded into p8"
assert_eq "the plan's own issue is still OPEN" "OPEN" "$(cat "$FAKE_GH_STATE/11.state")"
sed -i.bak 's|\*\*Issue:\*\* jacerider/other#11$|**Issue:** jacerider/other#10|' "$S/docs/improvements/other.md" && rm -f "$S/docs/improvements/other.md.bak"

# --- a rate-limited edit is retried --------------------------------------------------
: > "$FAKE_LOG"; rm -f "$FAKE_GH_STATE/failed-edits"
out="$(FAKE_GH_FAIL_EDITS=2 run_issues "$S" publish-candidate --module pkg --candidate 2 2>"$TMP/retry.err")"; code=$?
assert_exit "an edit that fails twice then succeeds exits 0" 0 "$code"
assert_eq "the edit was attempted three times" "3" "$(grep -c 'issue edit' "$FAKE_LOG")"
assert_contains "each retry is announced" "$(cat "$TMP/retry.err")" "retrying in 0s"
assert_contains "the issue was updated in the end" "$out" "ISSUE jacerider/pkg#1: updated"
rm -f "$FAKE_GH_STATE/failed-edits"
out="$(FAKE_GH_FAIL_EDITS=9 run_issues "$S" publish-candidate --module pkg --candidate 2 2>"$TMP/retry.err")"; code=$?
assert_exit "an edit that keeps failing exits 1" 1 "$code"
assert_contains "the last error is shown" "$(cat "$TMP/retry.err")" "secondary rate limit"
rm -f "$FAKE_GH_STATE/failed-edits"

# --- list and comment ---------------------------------------------------------------
out="$(run_issues "$S" list pkg 2>/dev/null)"
assert_contains "list prints number, state, labels and title" "$out" "1	OPEN	improve,status:open,bug	Second candidate"
assert_contains "list includes closed issues" "$out" "3	CLOSED	improve,adopted	Alt reaches the image"
assert_contains "list --body prints one body" "$(run_issues "$S" list pkg --body 1 2>/dev/null)" "**Strength:** Worth exploring"
: > "$FAKE_LOG"
out="$(run_issues "$S" comment pkg 1 --body "hello" 2>&1)"
assert_contains "comment reports" "$out" "ISSUE jacerider/pkg#1: commented"
assert_contains "comment calls gh" "$(cat "$FAKE_LOG")" "issue comment 1 --repo jacerider/pkg --body hello"

# --- backfill --dry-run: prints, touches nothing -------------------------------------
S2="$TMP/site2"
build_site "$S2"
reset_gh
out="$(run_issues "$S2" backfill --dry-run 2>&1)"; code=$?
assert_exit "dry run exits 0" 0 "$code"
assert_contains "dry run prints the header" "$out" "KIND	REPO	TITLE	ACTION	RESULT	WHY"
assert_contains "dry run lists an open candidate" "$out" "candidate	jacerider/pkg	Second candidate	create	open status:open"
assert_contains "dry run lists a rejected candidate as closed" "$out" "candidate	jacerider/pkg	Third candidate	create	closed rejected"
assert_contains "dry run lists an adopted plan as closed" "$out" "plan	jacerider/pkg	Alt reaches the image	create	closed adopted"
assert_contains "dry run lists an unadopted plan as open" "$out" "plan	jacerider/pkg	Two of them	create	open status:planned"
assert_contains "dry run lists the fold" "$out" "candidate	jacerider/other	Same work seen from other	fold	closed rejected"
assert_contains "dry run lists local plans" "$out" "LOCAL p3"
assert_empty "dry run makes no gh call" "$(cat "$FAKE_LOG")"
assert_empty "dry run writes no Issue line" "$(grep -rl '^\*\*Issue:\*\*' "$S2/docs" 2>/dev/null)"

# --- backfill for real, twice -------------------------------------------------------------
out="$(run_issues "$S2" backfill 2>&1)"; code=$?
assert_exit "backfill exits 0" 0 "$code"
assert_eq "backfill creates one issue per candidate and spec-first plan" "10" "$(grep -c 'issue create' "$FAKE_LOG")"
assert_contains "the planned candidate and its plan share one issue" "$out" "ISSUE jacerider/pkg#4: updated — Alt reaches the image"
assert_contains "the spec-only plan shares its candidate's issue" "$out" "ISSUE jacerider/pkg#7: updated — Five alive"
assert_eq "adopted plan closed, unadopted open" "CLOSED OPEN" "$(printf '%s %s' "$(cat "$FAKE_GH_STATE/4.state")" "$(cat "$FAKE_GH_STATE/9.state")")"
assert_eq "every candidate, plan.md and spec.md carries exactly one Issue line" "17" "$(grep -rh '^\*\*Issue:\*\*' "$S2/docs" | wc -l | tr -d ' ')"
: > "$FAKE_LOG"
out="$(run_issues "$S2" backfill 2>&1)"; code=$?
assert_exit "a second backfill exits 0" 0 "$code"
assert_empty "a second backfill creates nothing" "$(grep 'issue create' "$FAKE_LOG")"
: > "$FAKE_LOG"
out="$(run_issues "$S2" backfill --refresh 2>&1)"; code=$?
assert_exit "a refresh exits 0" 0 "$code"
assert_empty "a refresh creates nothing" "$(grep 'issue create' "$FAKE_LOG")"
assert_contains "a refresh re-renders published issues" "$(cat "$FAKE_LOG")" "issue edit"
assert_eq "a refresh writes no duplicate Issue lines" "17" "$(grep -rh '^\*\*Issue:\*\*' "$S2/docs" | wc -l | tr -d ' ')"

# --- not logged in: local only, nothing written -------------------------------------------
S3="$TMP/site3"
build_site "$S3"
reset_gh
out="$(FAKE_GH_AUTH=no run_issues "$S3" backfill 2>&1)"; code=$?
assert_exit "backfill without login exits 3" 3 "$code"
assert_contains "it says why" "$out" "LOCAL: gh is not logged in"
assert_empty "nothing is written without login" "$(grep -rl '^\*\*Issue:\*\*' "$S3/docs" 2>/dev/null)"

rm -rf "$TMP"
