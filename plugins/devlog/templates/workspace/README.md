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
  reviews/                one checklist per review: R1-<date>-<slug>.md, R2-..., findings R1.1, ...
  spec/                   design spec, owned by the architect agent
    spec.md               the design as currently intended
    decisions.md          the user's decisions and divergences, D1, D2, ...
    qa.md                 append-only questions to the architect and its answers
    vetting.md            what vetting a divergence found, V1, V2, ...
```

## Ticket status

Each `ticket.md` has a `status:` header line, and each ticket has one line in `index.md` carrying the same status:

```
- [DL-1](tickets/DL-1/ticket.md) — active — devlog development
- [ACME-5722](tickets/ACME-5722/ticket.md) — done 2026-11-23 — Normalized profiles
```

| Status | Set by |
|---|---|
| `active` | `/devlog:ticket` (a new ticket, or resuming a parked one, or reopening a done one) |
| `parked` | `/devlog:park` |
| `done YYYY-MM-DD` | `/devlog:done`, only on the user's word |

Closing a ticket adds a `Done YYYY-MM-DD: <note>` line at the end of **Where I am** and a `done` entry in `log.md`
(the note, open items left, follow-ups moved to the inbox). Follow-ups moved to the inbox are closed in place, `- [x]
F2 ... → moved to inbox N7`, and the inbox item names its source: `- [ ] N7 ... (from DL-1 F2)`. Reopening sets the
status back to `active` and logs a `note` entry, `reopened`. `/devlog:status all` lists done tickets on one `Done:`
line per workspace instead of one line each.

## Item IDs

Items in `ticket.md` carry a per-ticket ID by type, numbered upward and never reused:

| Prefix | Section    | Form                                  |
|--------|------------|---------------------------------------|
| T      | Todo       | `- [ ] T4 text`                       |
| Q      | Questions  | `- [ ] Q2 (ask: who) text`            |
| F      | Follow-ups | `- [ ] F1 text`                       |
| I      | Ideas      | `- I3 text`                           |

Items recorded from conversation rather than an explicit request end with `_(inferred)_`. Closed items stay in
place, checked, with a short resolution: `- [x] Q2 ... → always hourly`. An idea has no checkbox while open and
gets one when closed, staying in place like the others: `- [x] I3 ... → became T9`. Dropped items are deleted (see
[Deleting entries](#deleting-entries)).

### Planned items

Todo items written from the design spec's implementation plan (`/devlog:design plan`) are **planned items**: their
text ends with the refs to what they implement, in parentheses, separated by `; `:

```
- [ ] T16 Add in-process profile cache (spec §Design > Caching; D5)
- [ ] T17 Invalidate the cache on profile import (spec §Design > Invalidation; D3; needs T16)
- [ ] T22 Rework profile loader for the shared store (was T14; D6)
```

Refs are spec sections (`spec §Design > Caching`) and decision IDs (`D5`), at least one of them, plus, only where
they matter, `needs Tn` (can't start before Tn) and `was Tn` (reworks the done item Tn). Todo items without refs are
**unplanned** (captured by hand); planning never changes them. Removing an item's refs by hand unplans it.

When a design change makes a planned item obsolete, it is closed rather than deleted, so the plan's history stays:

```
- [x] T5 Add Redis profile cache (spec §Design > Caching; D3) → superseded by T21 (D6)
- [x] T7 Add cache warm-up job (spec §Design > Warm-up) → dropped (D6)
```

An open item that delegated work left partly done may end with a note, after the refs on a planned item:
`- [ ] T17 Invalidate the cache on profile import (spec §Design > Invalidation; D3; needs T16) · partial 2026-11-23:
per-account keys left`. It doesn't change what the refs are.

`superseded by Tm` means Tm replaces it; `dropped` means it's no longer needed. The parenthesis names the decision
behind the change (or the spec section, when no decision covers it). A planned item that is done is closed like any
other and never reopened or reworded: rework a design change calls for is a new item with `was Tn`. An open planned
item may be reworded in place (same ID) when a design change refines it.

Inbox items use the prefix `N` (`N1`, `N2`, ...). An inbox item moved to a ticket (possibly in another workspace)
gets the next ID of its section there, Ideas unless a kind was given, and names its source: `- I3 ... (from inbox
N2)`; the inbox entry is closed in place, `- [x] N2 ... → moved to DL-1 I3`.

The `## Where I am` section of `ticket.md` is the resume point: a summary paragraph of 1–2 lines (what's in flight,
the next step), a blank line, then the detail (how far it got, the thread of thought and why, gaps and caveats that
aren't items, the user's notes). Open items are never repeated there, and open decisions are Question items, not
prose there. `/devlog:ticket`, `/devlog:status` and the status pane show the summary paragraph only. The assistant
keeps it current as work is done; `/devlog:park` and `/devlog:checkpoint` rewrite it.

The `## Reviews` section of `ticket.md` holds one rollup line per review, not items (see [Reviews](#reviews)).

A ticket may have a short description: a paragraph of plain prose (no list items or headings) between the header
lines and `## Where I am`, separated by blank lines. `/devlog:ticket` writes one from the Jira issue when it creates a
ticket in a workspace with a Jira site set; edit or write it by hand otherwise. Status views don't show it.

The `branch:` line in a `ticket.md` header is the ticket's code branch, or empty when it isn't known. Nothing here
records a code repo's git state (commits, uncommitted changes), which would go stale; the plugin never changes code
repos' git state unless asked. The one exception is a PR review's `commit:` lines (see [Reviews](#reviews)): citing
the commit that resolved a thread is part of answering PR feedback, and the PR's history isn't rebased during
review, so the hashes stay valid.

## Design spec

`tickets/<KEY>/spec/` is written by the plugin's architect agent through `/devlog:design` and `/devlog:ask` (and by
hand). The architect proposes; only the user decides. Each file is created when it first has content.

The spec is a plan, not a rule: the code may diverge from it when the user chooses. **spec.md** is a free-form design
document describing the design as currently intended. Suggested skeleton:

```
# <KEY> — <title>: design spec
status: accepted 2026-11-23
source: ~/docs/profiles-architecture.md

## Context and goals
## Design
## Interfaces and data
## Open points
```

The `status:` line is `draft` (a new or seeded spec; also when the line is missing) or `accepted YYYY-MM-DD`, set
when the user accepts the spec. Later design changes leave it as it is. Planning (see [Planned
items](#planned-items)) starts from an accepted spec. The `source:` line appears only when the spec was seeded or
merged from an existing document (one line each). The original document is never changed; from then on this file is
the one to edit. Sections are cited as
`spec §Design > Caching`.

**decisions.md** records decisions the user has made, never the architect's own:

```
## D3 — Cache profiles per account
date: 2026-11-23 · supersedes: D1 · settles: qa 2026-11-23 14:05
Decision: one cache entry per account, invalidated on profile import
Reason: imports are the only writer
Alternatives: per-request cache (repeated loads); none (slow quotes)
```

IDs `D1`, `D2`, … are per ticket and never reused, deleted ones included. The `date:` line may add, separated by
` · `: `source: <path>` (a decision stated in a seeded document; reason and alternatives only if the document gives
them), `supersedes: Dn`, `settles: qa <time>`, `resolves: Vn`. A superseded entry stays, with ` (superseded by Dm)`
appended to its heading.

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
Entries are otherwise never rewritten, only deleted on the user's word (see [Deleting entries](#deleting-entries)).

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

IDs `V1`, `V2`, … are per ticket and never reused, deleted ones included; `from:` is the divergence. `Status:` is
`open`, `resolved: <how, or Dn>` or `dismissed: <reason>`, and is the only line that changes.

In `log.md`, a `spec` entry records seeding or merging a document (with its `source:`) and a `decision` entry names
the `D` IDs written (for a divergence, also the `V` IDs its vet found), or `spec accepted`. A `plan` entry records
planned items added from the spec (their IDs and refs); changes to planned items that follow a design change are a
`plan:` line in that change's `decision` entry (`plan: refine T17 · replace T16 → T21 · drop T18 · add T22`).

## Reviews

`tickets/<KEY>/reviews/` holds one checklist per code review, written through `/devlog:review` (and by hand). A
review is run (Claude Code's code-review, plus the architect's spec check when the ticket has a spec) or imported (a
PR's review comments, a file, pasted text). Review IDs `R1`, `R2`, … are per ticket and never reused; findings inside
review R1 are `R1.1`, `R1.2`, …. Files are named `R<n>-<YYYY-MM-DD>-<slug>.md` (slug: `diff`, `pr-42`, a branch or
file name, `pasted`).

```
# R1 — code-review of current diff
ticket: DL-1 · date: 2026-11-23 14:05 · source: code-review (medium) + architect (spec)
target: current diff
mode: step

## Batch
<!-- Queued findings wait here until the user says to implement them. -->
queued: R1.2, R1.4 · files: src/cache.ts, src/quote.ts · size: small (two local changes)
interactions: R1.2 and R1.4 both change loadProfile(); do them together
last implemented: 2026-11-23 15:10: R1.1; lint pass; tests pass (14)

## Findings

### R1.1 — Retry loop never stops on 4xx
where: src/client/retry.ts:41 · severity: important · source: code-review
problem: Every non-2xx response is retried, including 400 and 404, so a bad request spins until the timeout.
fix: Stop on 4xx other than 429.
status: implemented (unverified) 2026-11-23 15:10: stop on 4xx except 429 in retry.ts · lint pass · tests pass (14)

### R1.3 — Quote total rounded per line, not per quote
where: src/quote/total.ts:22 · severity: minor · source: code-review
problem: Each line is rounded to cents before summing, so a quote's total can differ by a cent from rounding the sum.
status: dismissed by architect: settled by D4 — D4 rounds each line to cents so quote totals match the invoices

### R1.5 — Profiles cached in Redis, spec says in-process
where: src/cache/profile.ts:12 · source: architect · spec: diverges (spec §Design > Caching; D5)
problem: The change adds a Redis client for profiles; D5 records the in-process cache as the intended design.
status: open
```

- **mode:** how the review is worked, `step` (findings presented one after another, fixes queued for a batch) or
  `focus` (the user picks findings by ID, discusses them, and can have them fixed at once). A review from `run`
  starts in `step`, an imported one in `focus`; a review without the line is in step mode. It changes when the user
  switches modes.
- **Batch**: the queued findings, the files they touch, a rough size, and how they interact. Queued findings are
  fixed only when the user says to implement the batch (or, in focus mode, to fix named findings now), by the
  plugin's implementer agent, which never commits.
- **where:** is `path:line` in the code repo (or `PR`, or `unknown`), then any of `severity:` (the source's word),
  `source:` (`code-review`, `architect`, `import`), `by:` (the reviewer), `spec:` (`diverges` or `unrecorded
  decision`, with references). **problem:** is the source's own words; **fix:** appears when the source suggests one.
- **status:** is the only line that changes (besides the header's `mode:` and a PR review's ledger lines, below):
  `open` (`open: reviewer replied <date> · was <earlier status>` after a PR refresh reopened it), `queued[: <the
  user's instructions>]`,
  `implemented (unverified) <time>: <note> · lint <result> · tests <result>`, `fixed[: <note>]` (only on the user's
  word, or a PR thread resolved by the reviewer), `answered[: <note>]` (a PR finding answered by a reply alone, no
  code change), `won't fix: <reason>`, `deferred → F4[: <reason>]`, `dismissed: <reason>`, or `dismissed by
  architect: settled by D4 — <reason>`. A reason the user didn't give is `no reason given`, except that won't fix and
  defer take a PR finding's recorded `reply:` as their reason (joined to one line), also when the reply comes later.
- On a run for a ticket with a spec, the architect also vets the code-review findings against the current decisions
  and dismisses only those a `D` entry explicitly settles, as `dismissed by architect`. They stay in the file and the
  counts but aren't stepped through; reopening one (`reopen R1.3`) sets it back to `open`. Imported findings aren't
  vetted.

A deferred finding becomes a follow-up in `ticket.md` that names it: `- [ ] F4 R1.3: <title> (<where>)`.

Each review has one rollup line under `## Reviews` in `ticket.md`, kept current; zero counts other than `open` are
left out:

```
- R1 code-review of current diff (2026-11-23): 9 findings · 3 open · 2 queued · 1 implemented · 2 fixed · 1 won't fix → reviews/R1-2026-11-23-diff.md
```

The kind is `code-review`, `code-review + spec` or `import`; the counts run findings, open, queued, implemented,
fixed, answered, won't fix, deferred, and end with `dismissed` and `dismissed by architect`.

A review the user is done with is closed: its rollup line is checked off in place and says when and why, and the
review file stays as it is (its findings keep their statuses). Status views leave closed rollup lines out; reopening
the review drops `[x]` and the `closed` part.

```
- [x] R1 code-review of current diff (2026-11-23): 9 findings · 0 open · 7 fixed · 2 won't fix → reviews/R1-2026-11-23-diff.md · closed 2026-12-01: PR merged
```

In `log.md`, a `review` entry records a review run or imported, closed or reopened, and a `delegated` entry records a
batch implemented.

### PR reviews

A review imported from a GitHub PR is also the ledger for answering it: what each thread is, which commit resolved
it, the reply to post and where it was posted. It lives here with the rest of the ticket and syncs like it. devlog
never commits or pushes code. Its findings may carry four more lines: `ref:` right after `where:`, then `commit:`,
`reply:` (or `reply-draft:`) and `posted:`, in that order, between `fix:` (or `problem:`) and `status:`, after the
thread's later rounds when it has any (below):

```
### R3.2 — Retry loop never stops on 4xx
where: src/client/retry.ts:41 · source: import · by: @reviewer
ref: thread PRRT_kwDOAbc123 · comment 1873402211
problem: This retries every non-2xx, including 404s.
commit: 4e1f0c2
reply: Good catch, now stops on 4xx other than 429 in {commit}.
posted: https://github.com/acme/acme-app/pull/42#discussion_r1873455120
status: fixed
```

- **ref:** where the finding came from on GitHub, written at import and never changed: an inline thread is `thread
  <thread node ID> · comment <root comment ID>`; a review body is `review <review ID>`, a conversation comment
  `pr-comment <comment ID>`. It's how a finding is matched to its thread.
- **commit:** the code commit that resolved the finding, as a hash (short or full), or several in the order they
  were given, comma-separated (`commit: 875a5ac, 1f2e3d4`), when a fix needed a later commit ("R3.2 also fixed in
  <hash>" adds one). It's the one exception to keeping code repos' git state out of devlog files: citing the
  resolving commits is part of answering the reviewer, and the PR isn't rebased during review, so the hashes stay
  valid.
- **reply:** the reply to post on the thread, in the user's own words, verbatim (recorded with `reply R3.2: <text>`,
  which approves it). Its line breaks are the user's own (never wrapped); it runs to the next `posted:` or
  `status:` line. `{commit}` in it is replaced by the finding's commits when it's posted (`875a5ac and 1f2e3d4`;
  after a round, only those added since: the ones in no `round N commit:` line); until there is a `commit:`, such a
  reply is held back.
- **reply-draft:** a draft the user asked Claude to write, in place of `reply:` until the user approves it (it then
  becomes `reply:`). Never posted.
- **posted:** empty until the reply is posted, then the URL of the posted comment. Delivery is tracked here, apart
  from the decision: `status:` says what was decided, `posted:` whether the reviewer has been answered. Only
  `scripts/devlog-post.sh` writes it, right after each reply goes out; it posts only replies of decided findings
  (`fixed`, `won't fix`, `answered`, `deferred` or `dismissed`) with an empty `posted:`, and holds back those still
  open, queued or implemented (unverified).

A review bot's findings have its login with `[bot]` in `by:` (`by: @greptile-apps[bot]`). Importing the same PR again
while its review is open, or `/devlog:review refresh`, refreshes it (it also runs when a step-through of the review
starts and before replies are posted): threads and comments the review has no `ref:` for become new findings, and
the threads it has are checked for what changed on GitHub.

**Rounds.** When someone other than you comments on a thread after the last comment its finding holds (the root,
its `reply @who:` lines and your replies), the refresh carries the exchange on, oldest first, after `fix:` (or
`problem:`) and before `commit:`: your posted reply becomes a round record, `round 1: <the reply as posted>`,
`round 1 posted: <its URL>` and `round 1 commit: <the commits it covered>` (a reply you made on GitHub directly is
recorded the same way, without the commit line), each new comment from
someone else is a `reply @who: <its words>` line, verbatim, and fresh empty `reply:` and `posted:` follow. The
finding is reopened, keeping its earlier decision readable: `open: reviewer replied <date> · was <earlier status>`.
A deferred finding's `F` item stays open in `ticket.md`; deciding the finding another way asks about it. Round
records are history and never change; only the current `reply:` is posted.

```
### R3.2 — Retry loop never stops on 4xx
where: src/client/retry.ts:41 · source: import · by: @reviewer
ref: thread PRRT_kwDOAbc123 · comment 1873402211
problem: This retries every non-2xx, including 404s.
round 1: Good catch, now stops on 4xx other than 429 in 4e1f0c2.
round 1 posted: https://github.com/acme/acme-app/pull/42#discussion_r1873455120
round 1 commit: 4e1f0c2
reply @reviewer: 429 from the gateway should back off, not stop. Can you handle that too?
commit: 4e1f0c2
reply:
posted:
status: open: reviewer replied 2026-12-17 · was fixed
```

Adding a commit to a finding whose reply was already posted ("R3.4 also fixed in 1f2e3d4") opens a follow-up
round the same way, without a reviewer comment: the posted reply becomes a round record, the hash is appended to
`commit:`, and the new reply is `Also in {commit}`, which posts as `Also in 1f2e3d4` with the next post.

```
### R3.4 — Timeout not applied to retries
where: src/client/retry.ts:58 · source: import · by: @reviewer
ref: thread PRRT_kwDOAbc456 · comment 1873402388
problem: The per-request timeout is dropped when the request is retried.
round 1: Fixed in 875a5ac.
round 1 posted: https://github.com/acme/acme-app/pull/42#discussion_r1873455301
round 1 commit: 875a5ac
commit: 875a5ac, 1f2e3d4
reply: Also in {commit}
posted:
status: fixed
```

A thread resolved on GitHub by someone other than you marks its finding `fixed: thread resolved on GitHub by @who`
when it's still open, queued or implemented (your standing decision); a decided finding keeps its status.

Findings with one root cause are linked, not merged: the later ones end their `where:` line with ` · same as R3.2`,
naming the group's first finding. Each keeps its own words, `ref:` and reply; the group is stepped through and
decided together. A PR review is stepped through by severity (bugs and blockers, then rule violations, then
suggestions and nits, then any other severity words alphabetically, then findings without a severity), lowest number
first within each.

`commit:`, `reply:`, `reply-draft:`, `posted:` and `same as` may change after writing, like `status:`, and a refresh
or a follow-up round adds rounds; each line appears once it has content (`posted:` may stand empty next to a
`reply:`). Other reviews don't use these lines.

## Deleting entries

Entries are history and stay: closed items stay checked, superseded decisions stay marked, `log.md` and `qa.md` are
append-only. The one exception is a mistake the user names (an entry recorded in error, a question asked with the
wrong ID in it): on the user's explicit word naming it ("delete D7", "delete the qa entry from 16:40", "remove the
last log entry"), that entry is deleted whole. Never on the plugin's own judgement, as a tidy-up, or from a request
that doesn't say which entry; when it's unclear, it asks.

- **Ticket and inbox items**: "drop Q3" deletes the item. A planned item the user deletes this way is deleted too,
  unlike a re-plan's drop, which closes it.
- **`log.md` entries, reviews and review findings** are deleted by the main session. A deleted review takes its
  file and its rollup line; a deleted finding is removed from its review, its Batch block and the rollup counts.
- **`spec/` entries** (a `D` entry, a `V` finding, a qa entry) are deleted by the architect; the main session
  relays the request. spec.md is not an entry: changing it is a design request or an editorial edit. Deleting a `D`
  entry undoes nothing else: spec.md text applied for it stays unless the user says otherwise.
- **References are never left dangling silently or rewritten.** Before deleting an entry, whatever refers to it is
  looked up: in `spec/` (`supersedes:`, `(superseded by Dn)`, `settles:`, `settled: Dn`, `resolves:`, `from:`,
  `Affects:`, `Refs:`, spec.md text), planned items' refs in `ticket.md`, review findings' `spec:` refs, and an `F`
  item naming a finding. If anything does, nothing is deleted yet: the references are reported and the user says
  what to do (delete anyway, leaving them as they are, or how to change them).
- **A deleted ID is never reused.** Deleting a `spec/` entry, a review or a finding is logged as a `note` entry that
  names it, which keeps its ID counted: next IDs are one more than the highest in the file (or `reviews/` and the
  rollup lines) or in a `deleted` line in `log.md`.

```
## 2026-11-25 16:55 — note
deleted qa 2026-11-25 16:40 (spec/qa.md): asked about I4, meant I3
deleted D7 (spec/decisions.md): Cache profiles in Redis
```

Dropping a ticket item and deleting a `log.md` entry are not logged.

## Delegated work

`/devlog:delegate` hands code work to the plugin's implementer agent, or an investigation to its analyst, with a brief
built from `ticket.md` and, when there is one, the spec (the cited sections and current `D` entries, quoted). Briefs
are kept in the scratch directory, not here. Each delegation gets a `delegated` entry in `log.md`:

```
## 2026-11-23 14:05 — delegated
implementer: T16, T17 · brief: ~/.cache/devlog/brief-DL-1-20261123-1405.md
T16 done: added the in-process profile cache in src/cache/profile.ts, with tests
T17 partial: invalidation on import added; per-account keys left undone (spec conflict)
spec conflicts: T17 (spec §Design > Caching; D5)
lint: pass; tests: pass (14)
files: src/cache/profile.ts, src/cache/profile.test.ts, src/import/run.ts
```

An analyst entry has `analyst: <the question> · brief: …`, the answer in a line or two, and `open:` for what it
couldn't determine. An implemented review batch is a `delegated` entry too (see [Reviews](#reviews)).

## Sync

Commits happen when `/devlog:ticket`, `/devlog:park`, `/devlog:checkpoint`, `/devlog:done`, `/devlog:import` or
`/devlog:sync` run,
when `/devlog:design` seeds or merges a document or applies a plan, and when `/devlog:review` runs or imports a review. The plugin's
hooks never sync; ending a session leaves uncommitted edits on disk, and the next sync commits them as `devlog:
leftover changes`. Push and pull happen only when this repo has an `origin` remote and `1.1.1.1` answers a ping;
otherwise the skip is reported in the sync line. The sync line says what happened (e.g. `sync: committed, pushed`,
`sync: up to date with origin`).
