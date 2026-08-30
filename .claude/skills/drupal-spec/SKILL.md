---
name: drupal-spec
description: "Interview a feature request into a spec at docs/plans/<plan>/spec.md, maintaining the owning repository's glossary (site or package) as terms resolve and offering ADRs sparingly. Use when a Drupal feature needs specifying before tickets, or when a triage brief marked ready-for-agent needs turning into a plan."
argument-hint: "[request | module candidate] [--auto]"
disable-model-invocation: true
---

# /drupal-spec

Turn a feature request into a spec complete enough that ticket-writing needs no further
questions. Discover the codebase first, then interview in frontier rounds; maintain the
glossary as terms resolve, never batched to the end.

Assembled from four sources and standalone by design — the grilling and domain-modeling logic
below is vendored, not borrowed from any installed plugin, because this pipeline must not
depend on something that can be uninstalled underneath it.

Read `$SITE/.claude/drupal.md` first. It names the gates, tiers and repositories this spec's
tickets will eventually declare, and a spec that proposes work the site cannot verify is wrong
before it starts.

A **site-only feature is the common case**: the spec's tickets then target the site repo
alone, and nothing downstream assumes a package is involved.

## Asking the user

**Every question this skill puts to the user goes through the AskUserQuestion tool** — at
the moment it arises, mid-step included, not restated as prose. Options are the genuine
alternatives, the recommended one first and labelled "(Recommended)" with its one-line
reason; an open-ended question still goes through the tool, whose built-in free-text path
carries the user's own words. If a question is worth stopping for, it is worth making
answerable in one click — a prose paragraph the user must answer by essay is the failure
this rule ends.

## Auto mode: `--auto`

`--auto` anywhere in the arguments means: **take every recommended answer without
asking.** The interview still happens — the frontier is still walked, rounds still resolve
in dependency order, the glossary and ADR discipline still apply — but each must-answer
question resolves to its own recommendation instead of stopping, and the spec gains an
**`## Assumed decisions`** section (after Implementation Decisions) listing every one:
the question, the answer taken, the one-line reason. Review shifts from answering up
front to scanning assumptions afterwards — nothing is decided invisibly.

Two things auto mode never does:

- **Answer an unrankable question.** A recommendation exists because the options can be
  ranked; where they genuinely cannot — two readings of scope that produce materially
  different work, a naming collision only the user can resolve — stop and ask that one
  question, even in auto mode. Auto accepts recommendations; it does not invent them.
- **Pick the work item.** Bare `/drupal-spec --auto` still presents the backlog picker —
  choosing what to spend a plan on is not a design question.

## In a batch

When a `/drupal-backlog` subagent is following this skill, `--auto` is implied and **there
is no user on the other end**. A question auto mode would stop for — a genuinely unrankable
one — is not asked: stop, leave the candidate `open`, and end with the exact line
`NEEDS_DECISION {candidate}: {question}` so the batch records it and moves on. Everything
else is unchanged — same discovery, same frontier walked in order, same `## Assumed
decisions` section, same backlog bookkeeping, everything left uncommitted.

## Nothing given

Bare `/drupal-spec`, with no request in the message and none standing earlier in the
conversation, selects deterministically rather than improvising:

- Scan `docs/improvements/*.md` for entries with **status `open`** — candidates scanned but
  neither planned nor rejected. Any found → offer them through the **AskUserQuestion
  tool**: the strongest open candidates as options, ordered by grade with the top one
  first and labelled "(Recommended)", each description carrying module, grade, and the
  one-line friction; a fresh feature request instead arrives through the tool's free-text
  path. The chosen candidate proceeds as Step 0b.
- None found → one line: nothing is queued — give a feature request, or run
  `/drupal-improve {module}` to generate candidates. Do not invent work.

A request the user *did* give — in the message, the argument, or the conversation — always
wins over the backlog; this section exists only for the truly bare invocation.

## Step 0: The fully-specified check

If the request already settles **scope, data model, and integration points** — a triage brief
that names the bundle, the fields and the display, say — do a brief existence check (do the
named entities, views and modules actually exist?) and **skip the interview entirely**. Go
straight to Step 4. Interviewing a complete request teaches the user to stop writing complete
requests.

An under-specified request continues below. The two are ends of a spectrum: skip the questions
whose answers the request already contains, ask the rest.

## Step 0b: An improvement candidate

`/drupal-spec {module} {number-or-name}`, matching an entry in
`docs/improvements/{module}.md`, is the resume path from `/drupal-improve` — a
**partially specified request**: the facts are settled (the scan's quoted evidence), the
decisions are open, and closing open decisions is exactly this skill's job.

- **An entry carrying `**Brief:**` was written by `/drupal-triage`** and is the fully
  specified case of Step 0: a reproduced bug (or a settled enhancement) with named
  interfaces, testable acceptance criteria and an out-of-scope line. Do the existence check,
  then write the spec from the entry **without an interview** — Problem Statement from
  `Friction` and `Reproduced`, Solution from `Change`, the brief's criteria carried into
  the spec verbatim so `/drupal-tickets` can lift them, its out-of-scope line into Out of
  Scope, `Category` into the spec's Source line. Ask only when the brief itself names an
  open decision. Everything else below — the glossary, the backlog bookkeeping,
  `publish-plan` — applies as usual.
- Load the candidate's entry and evidence from the backlog; re-read the files it names so
  the picture is current. That replaces most of Step 1 — do not re-scan the module. Do read
  the module's own `CONTEXT.md` and `docs/adr/` at its package root, and the site's
  `CONTEXT.md`: the module's vocabulary is the interview's vocabulary (see
  [CONTEXT-FORMAT.md](CONTEXT-FORMAT.md)).
- Skip Step 2's brainstorm: the candidate *is* the axis. Interview per Step 3, with the
  refactor's design tree as the frontier, roughly in dependency order:
  1. **Constraints** — what cannot change: the public API sites call, config schemas
     already deployed, behaviour other packages depend on.
  2. **The new interface** — its exact shape, in glossary vocabulary: what a caller sees,
     and what disappears behind it.
  3. **What sits behind it** — what moves in, what dissolves, what was already condemned.
  4. **Migration order** — expand–contract for anything public: what is added beside the
     old, how call sites move in batches, when the old form dies.
  5. **What survives** — which existing tests hold, which new seams need tests, the tier
     each resulting ticket verifies at.
  6. **Out of scope** — the neighbouring candidates this plan deliberately does not absorb.
- Write the spec as usual (Step 4), then update the backlog entry:
  `planned → docs/plans/{plan}/ on {site}` — the contract's DDEV project name, so this
  site's own sidebar can tell its plans from ones pulled in from the package's issues,
  which never name a site (the package repositories are public; those entries read
  `elsewhere`).
- An interview may honestly **kill the candidate** — that is a success, not a failure.
  Mark it `rejected — {reason}` in the backlog, offer an ADR on the three-part test so a
  future scan does not re-suggest it, and write no spec. Then
  `.claude/skills/drupal-improve/issues.sh publish-candidate --module {module} --candidate {n}`,
  so the package's issue closes with the reason; a `LOCAL` answer is fine — say so, move on.
- A candidate already `rejected` is settled: quote the recorded reason, then ask through
  AskUserQuestion — *leave it rejected* (Recommended) / *reopen it and spec it now*.
  Reopening is a decision, so it is recorded: the entry's status becomes
  `open — reopened {YYYY-MM-DD}: {the user's one-line why}`, then
  `.claude/skills/drupal-improve/issues.sh publish-candidate --module {module} --candidate {n}`
  reopens the package's issue with that reason as its comment, and the interview proceeds as
  for any open candidate. In auto mode or a batch a rejected candidate is never reopened.
  One already `planned` points at its plan. Decisions a previous interrupted session recorded
  in the entry stay settled; resume the frontier from what is still open.

## Step 1: Discover the codebase

Before asking anything. The user's time is spent on decisions; facts come from the site.

On a Drupal site the exported config **is** the data model, so the sync directory answers most
of it without touching the database:

```bash
ls config/node.type.*.yml config/taxonomy.vocabulary.*.yml config/views.view.*.yml \
   config/field.storage.*.yml 2>/dev/null
grep -l "{domain terms from the request}" config/*.yml
```

- **Entity types, bundles, fields** — `node.type.*`, `field.storage.*`, `field.field.*`,
  `media.type.*`, and their view/form displays.
- **Views and pages** — `views.view.*`, and which displays route where.
- **Patterns to conform to** — the custom modules and themes: how services are registered,
  which plugin types exist, how the Neo components are structured. Read the nearest neighbour
  to the requested feature, because the new work should read like it.
- **The glossaries and ADRs** — the site's `CONTEXT.md` and `docs/adr/`, **and** those at
  the root of every repository the request can touch (any package Step 2's "which
  repository" axis names). Contexts follow repositories: a package's vocabulary lives in the
  package, the site's own domain at the site root — [CONTEXT-FORMAT.md](CONTEXT-FORMAT.md)
  says where each term lives and how an entry is written. Every term the spec uses must come
  from a glossary or be added to the one that owns it.
- **Greenfield vs. extension** — what already exists that this request overlaps, extends, or
  duplicates.

## Step 2: Permutation and hidden-axis brainstorm

For each noun and verb in the request, enumerate the plausible interpretations. Then the
**hidden axes** — decisions the request almost certainly never considered but the implementer
needs settled. Surface the ones a senior Drupal builder catches and a junior misses:

- Content model: new bundle vs. new fields on an existing one vs. a vocabulary term?
- Revisionable, translatable, publishable? Who edits it, with which role?
- Display: a view, a controller, a block, a Neo component? Where does it route?
- Storage: config entity, content entity, third-party settings, a Neo site setting?
- Which repository does each part belong to — the site, or a `jacerider/*` package shared by
  every site that installs it? Site-specific behaviour in a shared package is a decision,
  not a default.
- Migration of existing content, and what deploys: config, code, or both.

Keep only permutations that meaningfully change **scope, data model, or architecture**. Field
naming, UI minutiae and other bikesheds are the implementer's to default.

## Step 3: Interview in frontier rounds

Present findings first, so the questions land on shared ground:

> **What I found** — {existing bundles/views/patterns; greenfield vs. extension; the glossary
> terms already covering parts of this}
>
> **Key axes to resolve** — {one to three sentences naming what genuinely shapes the design}

Then work the interview as a **design tree**: every decision branches into the decisions that
hang off it. The **frontier** is every question whose prerequisites are already settled — the
questions askable *now* without guessing at answers not yet heard. Ask the whole frontier in
one round; a question depending on another question still open in this round belongs to a
later round.

Each round splits into two lists:

**Must answer** — decisions that force a rewrite if assumed wrong. In auto mode these
resolve to their own recommendations and land in `## Assumed decisions` (see Auto mode).
Otherwise **ask them through the AskUserQuestion tool**, so answering is a selection
rather than an essay: up to four
questions per call, and a larger frontier is consecutive calls within the same round. Each
question's options are the genuine alternatives — the recommended one first, labelled
"(Recommended)", its one-line reason in the option description — with multi-select when
the options are not mutually exclusive. An open-shaped question still goes through the
tool: offer the recommendation and the plausible alternatives as options, and the user's
own words arrive through the tool's built-in free-text path. Questions rendered as prose
paragraphs force the user to write essays back — the failure this rule exists to end.

Only where the tool is unavailable, fall back to numbered text:

> ❓ **Q1 — {title}**: {the question, with the real options}
>
> ➡️ {your recommended answer, and the one-line reason}

**Will default** — safe to assume, **stated as plain text, never asked**, so silence
accepts them:

> - {dimension}: {the default}

Facts are never the user's job. A frontier question needing a fact from the site (does this
field exist? which display renders that?) gets looked up, not asked; only the questions
downstream of a pending lookup wait for it. No cap on rounds or questions — the interview ends
when the frontier is empty, and not before. An empty frontier with silent assumptions left is
not an empty frontier.

### Glossary, inline

Vendored from domain-modeling, and it runs *during* the rounds, never after. Format and
placement are in [CONTEXT-FORMAT.md](CONTEXT-FORMAT.md); the short version:

- **The moment a term resolves, write it to the `CONTEXT.md` of the repository that owns
  it** — a package's term at that package's root, the site's own domain at the site root —
  creating the file on its first term. Merge the entry into the concept cluster it belongs
  to; never append a section per spec. One or two sentences, what it IS, the rejected
  synonyms under `_Avoid:_` — no history, no rationale (that is an ADR's to carry, or
  nobody's). Only terms specific to that context; general Drupal vocabulary (node, view,
  block) does not belong.
- **Retire what a spec replaces**: the old name moves to `_Avoid:_` on its successor and its
  entry goes. The file says what the words mean now.
- **Challenge conflicts immediately.** When the user's word collides with the glossary —
  "`CONTEXT.md` defines *listing* as the /programs view; you seem to mean the card component.
  Which is it?" — settle it before building on it. A later session must not find two names for
  one thing, or one name for two.
- **Sharpen fuzzy terms** by proposing a precise one and asking. Where code and the user
  disagree about how something works, surface the contradiction rather than picking a side.
- **Misplaced sections move first.** A site `CONTEXT.md` carrying a package's section — a
  `##` heading naming a repository in the contract's table — or a site ADR whose `Context:`
  names one, predates this rule. Say so once and ask (AskUserQuestion: *move now*
  (Recommended) / *leave*) before the first term is written; auto mode and a batch take the
  move. Content moves as-is — tightening old entries is a separate pass.

### ADRs, sparingly

Offer an ADR **only** when all three hold:

1. **Hard to reverse** — changing it later costs something real.
2. **Surprising without context** — a future reader would ask why on earth.
3. **A genuine trade-off** — real alternatives existed and one was chosen for reasons.

All three, or no ADR — and when declining one the user floats, **say which criterion fails**.
Write accepted ADRs to `docs/adr/NNNN-slug.md` **in the repository that owns the decision** —
a package's ADR inside the package — numbered past the highest existing there, in the shape
and within the **forty lines** [CONTEXT-FORMAT.md](CONTEXT-FORMAT.md) gives. The value is
*that* and *why*, and a reader finds both in the first ten lines; the wps trial's first
eighteen ran 46–125 lines each, which is the glossary bloat by another door. The `Issue:`
line is the backlog entry's (or the plan's) `**Issue:**` value — the one reference that
exists on every site. **Nothing written into a package names a site**: not this site's
DDEV project or directory, not "this site", and never a count of sites ("roughly thirty
sites" — nobody knows how many install it) — a package's glossary and ADRs are read on
every installing site by people who were never here. The site's own `CONTEXT.md` and ADRs
may say what they like.

## Step 4: Write the spec

`docs/plans/<plan>/spec.md`, kebab-case plan name derived from the feature. The format is the
one this pipeline's own spec demonstrates:

```markdown
# Spec: {Feature Name}

**Plan:** `{plan-name}`
**Created:** {YYYY-MM-DD}
**Status:** ready
**Source:** {the request, and how many interview rounds it took}

## Problem Statement
{the problem from the user's perspective — what is wrong or missing today}

## Solution
{the solution from the user's perspective, one level above implementation}

## User Stories
{a numbered, extensive list: As a <actor>, I want <feature>, so that <benefit>}

## Implementation Decisions
{every decision the interview settled: content model, storage, display, routing,
which repository each part lands in, integration points. Glossary vocabulary
throughout. No file paths or code snippets — they stale fast.}

## Testing Decisions
{how each part of this will be verified, in the tiers the site contract offers:
which parts have a real seam (unit), which are config with enumerable objects,
which are visual. If a part fits no tier above lint, say so here rather than
letting ticket-writing discover it.}

## Out of Scope
{what was explicitly excluded, and the near-misses the interview declined}

## Further Notes
{anything that shaped the spec but fits no section above}
```

Testing Decisions is where this diverges from the generic template and it is load-bearing:
`/drupal-tickets` assigns tiers from it, and a `config` ticket's expected-objects list starts
from the config objects this section names. A spec that cannot say how a piece will be
verified has an unsettled decision in it, and the frontier was not actually empty.

## Done when

- The frontier is empty: every branch of the design tree visited, nothing silently assumed.
- `spec.md` is written, and every term in it is defined in the `CONTEXT.md` of the
  repository that owns it.
- Every settled decision that met the three ADR criteria has its ADR; every declined one was
  declined out loud with the failing criterion named.
- Ticket-writing could start cold from the spec alone — that is the test, and the user has
  confirmed it before this skill ends.
- The package knows: `.claude/skills/drupal-improve/issues.sh publish-plan --site "{site
  root}" --plan {plan}` ran once after `spec.md` was written. For a candidate it moves the
  candidate's issue to `status:planned`, retitles it to the spec, and records
  `**Issue:**` in `spec.md`; a spec-first plan whose targets are not yet known answers
  `LOCAL` until `/drupal-tickets` runs, and that is the whole answer — one line, no wait.
Everything this skill wrote — the spec, `CONTEXT.md` updates, any ADRs — is deliberately
**left uncommitted, in the repository each belongs to** (a package's glossary and ADRs
inside that package), for the user's review; committing it is their step, in their own
conventions. `/drupal-run` treats these paths as pipeline workspace in every repository, so
leaving them uncommitted blocks nothing — though a dirty package does block `pkg update-all`
until its files are committed, so they travel best with the package's next commit.
