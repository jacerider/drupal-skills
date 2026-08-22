# 10 — End-to-end trial on a live site

**Blocked by:** 03 (/drupal-setup), 04 (/drupal-spec), 05 (/drupal-tickets), 09 (run commit and report)
**Target:** a real DDEV site — proposed: `~/Sites/augustAsh/wps`
**Verification:** This ticket *is* the verification. It is done when one real feature has gone spec → tickets → run unattended and the result is reviewable in Tower.
**Prior art:** None. Neither repo ships a trial of itself, which is arguably why HCF's commit stage has a bug that only shows up in a real multi-repo checkout.

## What to build

Nothing new. This is the trial that decides whether the core four actually work, run against a
real feature on a real site with a real database.

Pick a feature that exercises more than one tier — ideally one PHP ticket, one config ticket,
and one theme ticket — so that the config scope check and the visual gate are both proven
rather than assumed. It should touch at least one `jacerider/*` package as well as the site
repo, so the commit fan-out is exercised for real.

Run it the way it is meant to be run: start it and walk away.

What this trial is looking for is not "did it produce code" but whether the **format and the
gates** hold up: whether the tickets were the right size, whether the tier assignments were
right, whether the config scope declaration was possible to write in advance, and whether the
morning report told you what you needed without reading the transcript.

Findings become fixes to tickets 01–09 before anything is promoted.

## Acceptance criteria

- [ ] A feature covering at least the `unit`, `config`, and `visual` tiers is specced.
- [ ] The plan touches the site repo and at least one package repo.
- [ ] The run completes unattended, or halts with a report good enough to act on cold.
- [ ] Commits land in the correct repositories and nothing is pushed.
- [ ] The config scope check is exercised — including one deliberate out-of-scope change.
- [ ] Findings are written up and applied to tickets 01–09.
- [ ] An explicit decision is recorded: promote, or iterate and re-trial.
