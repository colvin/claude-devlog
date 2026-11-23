# devlog

Working state for tickets, maintained by the `devlog` Claude Code plugin and by hand. Everything here is plain
markdown; edit freely. This repo is one devlog workspace; other workspaces (if any) are separate repos with the same
layout, and ticket keys are routed to them by prefix.

## Layout

```
index.md                  one line per ticket: status and title
inbox.md                  ideas and follow-ups not tied to a ticket
tickets/<KEY>/
  ticket.md               current state: resume point and item lists
  log.md                  append-only dated journal
  reviews/<date>-<name>.md  one checklist per review (later phase)
  spec/                   design spec, owned by the architect agent
    spec.md               the design as currently intended
    decisions.md          the user's decisions and divergences, D1, D2, ...
    qa.md                 append-only questions to the architect and its answers
    vetting.md            what vetting a divergence found, V1, V2, ...
```

## Item IDs

Items in `ticket.md` carry a per-ticket ID by type, numbered upward and never reused:

| Prefix | Section    | Form                                  |
|--------|------------|---------------------------------------|
| T      | Todo       | `- [ ] T4 text`                       |
| Q      | Questions  | `- [ ] Q2 (ask: who) text`            |
| F      | Follow-ups | `- [ ] F1 text`                       |
| I      | Ideas      | `- I3 text`                           |

Items recorded from conversation rather than an explicit request end with `_(inferred)_`. Closed items stay in
place, checked, with a short resolution: `- [x] Q2 ... → always hourly`. Dropped items are deleted.

Inbox items use the prefix `N` (`N1`, `N2`, ...).

The `branch:` line in a `ticket.md` header is the ticket's code branch, or empty when it isn't known. Nothing here
records a code repo's git state (commits, uncommitted changes); the plugin leaves code repos' git to the user.

## Design spec

`tickets/<KEY>/spec/` is written by the plugin's architect agent through `/devlog:design` and `/devlog:ask` (and by
hand). The architect proposes; only the user decides. Each file is created when it first has content.

The spec is a plan, not a rule: the code may diverge from it when the user chooses. **spec.md** is a free-form design
document describing the design as currently intended. Suggested skeleton:

```
# <KEY> — <title>: design spec
source: ~/docs/profiles-architecture.md

## Context and goals
## Design
## Interfaces and data
## Open points
```

The `source:` line appears only when the spec was seeded or merged from an existing document (one line each). The
original document is never changed; from then on this file is the one to edit. Sections are cited as
`spec §Design > Caching`.

**decisions.md** records decisions the user has made, never the architect's own:

```
## D3 — Cache profiles per account
date: 2026-11-23 · supersedes: D1 · settles: qa 2026-11-23 14:05
Decision: one cache entry per account, invalidated on profile import
Reason: imports are the only writer
Alternatives: per-request cache (repeated loads); none (slow quotes)
```

IDs `D1`, `D2`, … are per ticket and never reused. The `date:` line may add, separated by ` · `: `source: <path>`
(a decision stated in a seeded document; reason and alternatives only if the document gives them), `supersedes: Dn`,
`settles: qa <time>`, `resolves: Vn`. A superseded entry stays, with ` (superseded by Dm)` appended to its heading.

A **divergence** (the code departs from the plan and the user keeps it) is a `D` entry tagged `divergence`, with the
user's reason, the old plan in `Planned:` and the code in `Code:`; spec.md is then updated to the new intent:

```
## D5 — Cache profiles in-process
date: 2026-11-24 · divergence · supersedes: D3
Decision: in-process cache in each API instance, one entry per account
Reason: a shared cache wasn't worth it for two instances
Planned: one shared cache, invalidated on profile import (D3; spec §Design > Caching)
Code: src/cache/profile.ts:12
```

When no earlier `D` entry covered what diverged, `changes: spec §<heading>` takes the place of `supersedes:`.

**qa.md** is an append-only log of questions to the architect:

```
## 2026-11-23 14:05 — open
Q: are intervals ever 15-minute?
A: The spec doesn't settle this; the importer accepts both (src/import/intervals.ts:22).
Options: (a) hourly only: simpler storage; (b) both: needs resampling
Refs: spec §Interfaces and data; D2
```

The heading's status is `answered` or `open`; an open entry later settled by a decision becomes `settled: D4`.
Entries are otherwise never rewritten.

**vetting.md** records the findings from vetting a divergence: other parts of the spec, decisions, open questions or code
that assumed the old plan.

```
## V2 — Import invalidation reaches one instance only
time: 2026-11-24 10:12 · from: D5
Affects: spec §Design > Invalidation; src/import/run.ts:48
Problem: the import clears the cache of the instance that ran it; the other instance serves the old profile.
Options: (a) broadcast an invalidation event; (b) short TTL as the bound on staleness
Status: open
```

IDs `V1`, `V2`, … are per ticket and never reused; `from:` is the divergence. `Status:` is `open`, `resolved: <how,
or Dn>` or `dismissed: <reason>`, and is the only line that changes.

In `log.md`, a `spec` entry records seeding or merging a document (with its `source:`) and a `decision` entry names
the `D` IDs written (for a divergence, also the `V` IDs its vet found).

## Sync

Commits happen when `/devlog:ticket`, `/devlog:park`, `/devlog:checkpoint`, `/devlog:import` or `/devlog:sync` run,
when `/devlog:design` seeds or merges a document, and at session start and end where the plugin's hooks are enabled.
Push and pull happen only when this repo has an `origin` remote and `1.1.1.1` answers a ping; otherwise the skip is
reported in the sync line. The sync line says what happened (e.g. `sync: committed, pushed`, `sync: up to date with
origin`).
