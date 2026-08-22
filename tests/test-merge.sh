#!/usr/bin/env bash
# Source precedence, override, and site-root resolution.

TMP="$(new_tmpdir)"
PIPELINE="$(make_pipeline_root "$TMP/pipeline" alpha.md shadow-global.md Apple.md banana.md)"
HOME_DIR="$(make_claude_dir "$TMP/home")"
SITE="$(make_claude_dir "$TMP/site")"

# --- the three sources are all scanned --------------------------------------
put_agent "$HOME_DIR" defaults.md
put_skill "$SITE" "neo-modal" tiered.md
put_skill "$SITE" "neo-component" noname.md

all="$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)"
assert_contains "it finds a bundled gate" "$(normalize_ws "$all")" "name=alpha tier=always kind=gate origin=pipeline"
assert_contains "it finds a global agent" "$(normalize_ws "$all")" "name=defaults tier=always kind=agent origin=global"
assert_contains "it finds a site skill" "$(normalize_ws "$all")" "name=tiered tier=config kind=skill origin=site"

# A skill file is always called SKILL.md, so the directory supplies the name
# when the frontmatter declares none.
assert_contains "it names an unnamed site skill after its directory" "$(normalize_ws "$all")" "name=neo-component"
assert_not_contains "it never names a step after the SKILL.md filename" "$all" "name=SKILL "

# A declared name still wins over the directory, so a skill can be renamed
# without moving it, and overriding one is a matter of matching its name.
assert_not_contains "a declared name wins over the directory name" "$all" "name=neo-modal"

# --- site overrides global overrides pipeline -------------------------------
put_skill "$HOME_DIR" "shadow" shadow-global.md
before="$(normalize_ws "$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)")"
assert_contains "a global file overrides a bundled gate of the same name" "$before" "name=shadow tier=always kind=skill origin=global"

put_skill "$SITE" "shadow" shadow-site.md
after="$(normalize_ws "$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" 2>/dev/null)")"
assert_contains "a site file overrides a global file of the same name" "$after" "order=90 name=shadow tier=visual kind=skill origin=site"
assert_not_contains "the overridden global copy is gone entirely" "$after" "name=shadow tier=always"

# Override is total, not field-level: the site copy's phase wins too.
assert_contains "the overriding file supplies the phase as well" \
  "$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=post-run 2>/dev/null)" "shadow"
assert_not_contains "the overridden phase no longer lists it" \
  "$(run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase=pre-run 2>/dev/null)" "shadow"

# --- sort and tie-break ------------------------------------------------------
# Compare the name sequence rather than the rendered line, so column padding and
# the path field stay cosmetic.
order_of() {
  run_script "$PIPELINE" "$HOME_DIR" "$SITE" --phase="$1" 2>/dev/null \
    | sed -n 's/.*name=\([^ ]*\).*/\1/p' | tr '\n' ' ' | sed 's/ $//'
}
assert_eq "it sorts by order ascending, then by name case-insensitively" \
  "Apple banana defaults" "$(order_of pre-run)"

# --- site resolution ---------------------------------------------------------
# CLAUDE_PROJECT_DIR set but pointing nowhere must fail loudly. Falling back
# would produce a well-formed answer that silently omits every site step.
err="$(env HOME="$HOME_DIR" CLAUDE_PROJECT_DIR="$TMP/does-not-exist" \
  "$PIPELINE/discover-phases.sh" --phase=pre-run 2>&1 >/dev/null)"; code=$?
assert_exit "it exits 1 when CLAUDE_PROJECT_DIR is not a directory" 1 "$code"
assert_contains "it says CLAUDE_PROJECT_DIR is wrong" "$err" "which is not a directory"

# With CLAUDE_PROJECT_DIR unset it walks up for a .claude/ — the path a skill's
# Bash call actually takes.
mkdir -p "$SITE/web/modules/custom"
walked="$(cd "$SITE/web/modules/custom" && run_script_cwd "$PIPELINE" "$HOME_DIR" 2>/dev/null)"
assert_contains "it walks up from a subdirectory to the site root" "$(normalize_ws "$walked")" "name=tiered tier=config kind=skill origin=site"

# $HOME is a boundary, so the developer's own ~/.claude is never mistaken for a
# site — it is the global source, and scanning it twice would double-enroll it.
solo="$(cd "$HOME_DIR" && run_script_cwd "$PIPELINE" "$HOME_DIR" --phase=pre-run 2>/dev/null)"
assert_contains "the global source is still scanned when it is also the cwd" "$solo" "defaults"
assert_eq "a step in the global source is enrolled exactly once" \
  "1" "$(printf '%s\n' "$solo" | grep -c 'name=defaults')"

rm -rf "$TMP"
