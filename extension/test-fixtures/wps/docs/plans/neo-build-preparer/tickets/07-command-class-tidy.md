# 07 — Command class tidy: the other commands take injected services

**Blocked by:** 06 (The preparer and the prepare result; the collection goes pure; `neo:build` becomes a shell)
**Target:** neo_build
**Tier:** lint
**Status:** complete

## What to build

**Context.** With `neo:build` reduced to a shell and the constructor rewritten in 06, the
remaining commands still reach into the container statically — the theme manager and the
`system.theme` config in the scopes command, the config factory in dev-cleanup, the file system
in the template command, the plugin cache clearer in cache-clear. Four of those are phpcs
warnings in the module's hottest file. Drush commands have no seam above lint here; the
behaviour worth testing lives in the preparer and is already tested.

**The tidy.** Every remaining command takes its services by injection; no static container
call remains in the command class. Behaviour and output do not change: `neo-scopes` keeps its
admin-theme pruning and its `--format=json` shape (the npm CLI parses it); `neo-status`,
`neo-cc`, `neo-template`, `neo-dev-*` and `neo-install` print what they printed. If 06 left any
root resolution in the command, it now goes through the project-root service.

**Manual runs, recorded in the ticket:** `drush neo-scopes --format=json`, `drush neo-status`,
`drush neo-cc`, `drush neo front`, `drush neo back`. **Do not run** `neo-install` (rewrites root
scaffolding files), `neo-dev-enable/disable/cleanup` (writes the compiled-versions config, a git
hook and the lock file) or `neo-template` (interactive, writes into a theme).

## Acceptance criteria

- [x] the scopes, cleanup, template and cache-clear commands take their services by injection and no static container call remains in the command class
- [x] `neo-scopes --format=json` returns the same shape as before
- [x] `neo-status`, `neo-scopes`, `neo-cc`, `neo front` and `neo back` run and print as before, recorded in this ticket
- [x] the changed files pass phpcs (Drupal, DrupalPractice) and phpstan level 1, with the four previous phpcs warnings gone

## Run notes (2026-08-22)

- **Injected:** `theme.manager`, `config.factory`, `plugin.cache_clearer` and
  `neo_build.project_root` (the project-root service from 06). `\Drupal::` no longer appears in
  the class; `neo-template` uses the already-injected file system; the private `getRoot()` /
  `getDocRoot()` helpers are gone — `neo-status`, `neo-dev-enable`, `neo-dev-cleanup` and
  `neo-install` resolve the root through the service, and `neo-install`'s "Could not find project
  root" message survives as a catch of the service's exception.
- **Lint:** phpcs on `src/Commands/DrushCommands.php` → 0 errors, 0 warnings (the four `\Drupal
  calls` warnings are gone); phpstan → no errors; whole-tree phpstan over neo_build → no findings.
  Suite still OK (28 tests, 169 assertions).
- **Manual runs, recorded** (after `ddev drush cr`; each diffed byte-for-byte against its
  pre-change capture and identical):
  - `drush neo-scopes --format=json`:
    ```json
    {
        "front": {
            "id": "front",
            "label": "Frontend Theme",
            "description": "Focus on assets built for the frontend."
        },
        "back": {
            "id": "back",
            "label": "Backend Theme",
            "description": "Focus on assets built for the backend."
        }
    }
    ```
  - `drush neo-scopes` (table): same two rows, `Id / Label / Description`, identical to before.
  - `drush neo-status`:
    ```
     ---------------------- ------------------------------------------- 
      Status                 PROD — assets served from compiled dist/.  
      Dev mode                                                          
      Dev scope              back                                       
      Dev server URL         https://wps.ddev.site:5173/                
      Dev server answering                                              
      Lock file                                                         
     ---------------------- -------------------------------------------
    ```
  - `drush neo-cc`: exit 0, no output — identical to before.
  - `drush neo front` / `drush neo back`: `⟢ [neo] Prepare Scope: Frontend Theme` / `Backend
    Theme`, the `✓ [neo] Extension added` lines, `⟢ [neo] Prepare Success`; tracked
    `neo.tsconfig.json` back in its committed (back-scope) state; site repo clean.
- Not run, by the ticket's instruction: `neo-install`, `neo-dev-enable/disable/cleanup`,
  `neo-template`.
