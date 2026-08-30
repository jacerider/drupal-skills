# CONTEXT.md — the glossary, and where it lives

A `CONTEXT.md` is one bounded context's vocabulary: the terms specific to that domain, each
defined once, with the names not to use for it. `/drupal-spec` maintains it as terms
resolve; every other `/drupal-*` skill reads it, so specs, tickets, candidates and reviews
say the same word for the same thing. It is a glossary — not a design log, not a changelog,
and not where reasoning goes.

## Where it lives: one per repository that owns terms

**Contexts follow repositories.** A site's working tree holds several git repositories —
the site, and every `jacerider/*` package installed from source — and each is its own
bounded context:

| Context | File | Holds |
|---|---|---|
| The site | `<site root>/CONTEXT.md` | The site's own domain: its content model, its business terms, the names its editors use. |
| A package | `<package root>/CONTEXT.md` — e.g. `web/modules/contrib/neo_build/CONTEXT.md` | That package's internals and public vocabulary. |

A package's vocabulary belongs to the package because the package is shared: the same
`neo_build` runs on every site that installs it, and a term defined in one site's file is invisible to the
next site that specs against the module — which then invents its own. In the package it
travels with the code and is there for every site, every spec, and `git blame`.

A term is defined **where it is owned** and referenced from anywhere else — a site's file
may say "uses `neo_build`'s *scope*", but never defines *scope* a second time. A spec that
touches both writes to both files, each its own terms.

ADRs follow the same rule: `docs/adr/` of the owning repository, numbered past the highest
existing **in that repository**.

## The ADR shape

An ADR is *where* an entry's rationale goes — and one paragraph of it, not five sections.
Its readers, in order of how often: the skills (`/drupal-spec` before it interviews,
`/drupal-improve` so it never re-proposes a decided thing, `/drupal-review` checking a spec
against it), then any later session on any site the package ships to, then a person asking
"why is this duplicated?". All three want the decision in the first ten lines.

```markdown
# NNNN — {the decision, as one sentence}

**Status:** accepted · **Date:** {YYYY-MM-DD}
**Context:** {repository} — {the concept, in glossary vocabulary}
**Issue:** {owner/name#n}

**Decision.** {two or three sentences: what is so, and what is deliberately not done}

**Why it needs recording.** {one paragraph — the surprising part: what a future reader
will take for a mistake, and why it is not}

**Rejected.**
- {alternative — why not, one line; "likely to win later" belongs here too}
- {alternative — why not}

**Cost.** {a paragraph or a line: what this leaves worse, on purpose, and the test that
pins it}
```

- **Forty lines at most.** The decision sentence is the title. No Consequences section: a
  consequence worth keeping is a test, and the Cost line names it.
- **`Issue:` is the only pointer.** The package's GitHub issue exists on every site the ADR
  travels to, and its body names the site and the plan; the plan directory exists on one
  site, so the ADR never names it. The issue number comes from the backlog entry's
  `**Issue:**` line (or the plan's); `—` when there is none.
- **A package file never names a site.** Not the DDEV project, not the directory, not a
  host path, not "this site" — a package runs wherever it is installed, and the reader is on
  another site.
  Write "a site", "the installing site", or say nothing. This holds for everything a
  package carries — code, comments, tests, the glossary, ADRs, commit messages — and
  `/drupal-run` refuses a package commit that breaks it (`site-refs.sh`).
- **No count of sites, ever.** "Roughly thirty sites", "two of nine sites", "~30 sites" — a
  package has no idea how many sites install it or will, and the number is wrong the day
  after it is written. Say "every site that installs it", "some sites", "the sites
  surveyed". `site-refs.sh` refuses a count in a package commit.
- **An ADR travels only once it is committed in the package**, then pushed and released
  like any other file there. `pkg status` shows one that has not.

**The site contract's Repositories table is the context map.** Every repository in it may
carry a `CONTEXT.md` and a `docs/adr/`; there is no separate map file to keep current.
Create a file lazily, on the first term that belongs to it.

## Structure

```markdown
# CONTEXT — {context name}

{One or two sentences: what this context is, and what the file covers.}

## {Concept cluster}

**Term** — one or two sentences: what it IS. _Avoid:_ the rejected synonyms.

**Another term** — … _Avoid:_ …

## {Another cluster}
```

Clusters are **concepts** — "The build", "Render time", "Fonts and roles" — and a new term
merges into the cluster it belongs to. A flat list is fine while the file is small.

## Rules

- **Be opinionated.** Several words for one concept: pick the best, list the others under
  `_Avoid:_`.
- **Define what it IS, tightly.** One or two sentences. Not what it does, not how it got
  that way.
- **Only terms specific to this context.** General Drupal vocabulary (node, view, block,
  library, service) and general programming concepts do not belong, however often the code
  uses them.
- **Cluster by concept — never by spec, plan or date.** A heading names an idea, not the
  interview that produced it: no "settled by the X spec" sections, no provenance in
  headings. Each spec merges its terms into the clusters that exist and adds a cluster only
  for a genuinely new idea. This is what keeps the file from growing by one block per plan.
- **No history, no rationale in an entry.** "It was called `getThemeName()` until…" is the
  plan's and git's to remember. "It is a service rather than a method because…" is a
  decision: if it meets the three-part ADR test it is an ADR in the same repository, and the
  entry may end with `See ADR 0004.`; if it does not, it is not worth the lines. An entry
  longer than two sentences is almost always one of these two wearing a definition's clothes.
- **Retire, don't accumulate.** When a spec replaces a concept, the old name becomes an
  `_Avoid:_` on its successor and the old entry is deleted. The glossary says what the words
  mean **now**.
- **Challenge collisions immediately.** One name for two things, or two names for one, is
  settled in the interview the moment it appears, never left for a later reader.

## A site file that already holds package terms

A site whose `CONTEXT.md` predates this rule may carry whole sections of a package's
vocabulary — a `## … (\`neo_build\`)` heading naming a repository from the contract's
table — and ADRs whose `Context:` names a package. On the first `/drupal-spec` that sees
one, the skill says so and offers (AskUserQuestion: *move now* — recommended — or *leave*)
to move each such section and ADR into the repository that owns it, **content as-is**;
tightening old entries to the rules above is a separate, deliberate pass, not something to
do silently while moving. Auto mode and a batch take the move. Declining leaves the file
alone; the offer returns on a later run, because the misplacement is still there.
