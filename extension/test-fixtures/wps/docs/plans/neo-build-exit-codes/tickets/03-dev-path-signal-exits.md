# 03 — The dev path: a signal exit is not a failure, a failed dev server is

**Blocked by:** 02 (Fatal steps end the prod build non-zero, with a failure report)
**Target:** neo_build, wps (site)
**Tier:** lint
**Status:** pending

## What to build

**Context.** Ticket 02 left the dev server's own child status deliberately unread, because the
everyday way a dev session ends is Ctrl-C — and a child ended by a signal reports a null status
with a signal name, which a naive check reads as a failure. Getting that wrong would break the
most common thing anyone does with this CLI: quit the watcher and let the prod rebuild follow.

**What ships.** The dev server's status is read, and the two cases are told apart:

- **Signal exit** — the dev session ended by a signal. Not a failure. The prod rebuild of every
  scope follows exactly as it does today, and the process exits 0. Nothing about this path's
  output changes.
- **A genuine non-zero status** — the dev server could not start. The failure report names the
  dev server as the failing step, the run exits non-zero, and **no rebuild happens**. Today this
  case silently triggers a full production rebuild of every scope that nobody asked for.

**Verifying this.** The signal case is the Ctrl-C one: start a dev session on one scope, quit it,
and confirm the prod rebuild runs and the process exits 0.

For the failure case, occupy the dev server port and start a dev session. The generated Vite
server config sets `strictPort`, so an occupied port is a real non-zero exit rather than a silent
port bump. **Occupy it with a listener that does not answer HTTP**: the CLI probes the port for a
Vite client before starting, and treats *any* HTTP answer as "a dev server is already running",
printing "leaving it alone" and exiting 0 — which is a different code path and not what this
ticket is testing.

Restore the port and finish with a full prod build so the tracked build outputs are regenerated
across both scopes before anything is committed.

## Acceptance criteria

- [ ] quitting a dev session with Ctrl-C runs the prod rebuild of every scope exactly as it does today and exits 0
- [ ] a dev server that exits with a genuine non-zero status is reported as the dev server failing, and the run exits non-zero
- [ ] that failure does not trigger the prod rebuild
