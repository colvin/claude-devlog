---
name: review
description: Track code review findings for a ticket as one checklist per review under tickets/<KEY>/reviews/. Run a review (Claude Code's code-review skill, plus a spec check by the ticket's architect when it has a spec, which also dismisses code-review findings a recorded decision clearly settles) or import one (a GitHub PR's review comments, a file, pasted text); step through the findings one at a time and decide each (queue for fix, won't fix, defer to a follow-up, dismiss), or in focus mode pick findings by ID, discuss them and have them fixed at once; implement the queued batch through devlog's implementer agent on the user's word; for a PR review, record the resolving commits and the user's replies verbatim and post them through devlog-post.sh behind a permission prompt, and refresh it from the PR for the reviewer's answers (a new round on a thread reopens its finding; a thread the reviewer resolved marks it fixed); close a whole review once it's dealt with, so its rollup line leaves the status views. Use when the user runs /devlog:review, asks to review a ticket's changes, import a review or PR comments, go through review findings or implement the review batch, refresh a PR review or pick up the reviewer's replies, close or reopen a review (R1), post a PR review's replies, switches review mode (step mode, focus mode), asks to view or list a review's findings (the findings table, /devlog:review grok), picks findings by ID to look at or fix now (R1.3, fix R1.3 now), gives a reply for a finding (reply R1.3: …), or gives a decision on a finding by its ID (R1.3).
argument-hint: "[TICKET-KEY] [run [target] [level] | import <PR | path | text> | refresh [Rn] | next [Rn] | mode step|focus [Rn] | grok [Rn] | list [Rn] | Rn.m … | status [Rn] | implement [Rn] | post [Rn] | close [Rn] [reason] | reopen Rn | Rn.m <decision> | reply Rn.m: <text>]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(git diff:*), Bash(gh pr view:*), Bash(gh pr diff:*), Bash(gh api --method GET:*), Bash(git log:*), Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog-post.sh --dry-run:*), Read, Glob, Grep, Edit, Write, Skill, Agent, SendMessage, AskUserQuestion
---

# Reviews

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats are defined in each workspace's `README.md` (section "Reviews"); read one before your first
write in a session.

Arguments: `$ARGUMENTS`

You keep the checklist; the user decides every finding. Never fix a finding yourself, not even a one-character
change: queued findings wait in the batch until the user says to implement it (or, in focus mode, to fix named
findings now), and then only the implementer agent changes code. Findings are not ticket items; only a deferred one
becomes a follow-up.

## Key and mode

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   argument. Otherwise the whole input is the argument and the key is the session's current ticket, or else the
   output of `devlog.sh ticket`. From a plain request ("review DL-1's PR 42"), take both from the wording. No key: ask
   which ticket and stop.
2. **Paths.** The ticket directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. If it has no `ticket.md`, say
   `<KEY> isn't tracked` and stop. Reviews are in `<ticket dir>/reviews/`. The scratch directory comes from the
   session context, or else `devlog.sh scratch`. The code repo is the working directory. Use absolute paths for
   workspace files and never `cd` away from the code repo; edit `ticket.md` and review files with Edit and Write.
3. **Mode**, from the first word of the argument: `run`, `import`, `refresh`, `next`, `status`, `implement`, `post`,
   `close`, `grok`, `list` (`list` is [grok](#grok)); `mode step|focus` is a **review mode switch** (see [Review
   modes](#review-modes-step-and-focus)); `reopen` followed by a review ID (`R1`, no finding number) is **reopen** in
   [close](#close); `reply R1.3: <text>` is a **reply** (see [Replies](#replies)); a finding ID (`R1.3`) followed by
   a decision is a **decision**; `fix R1.3 now` or `implement R1.3 and R1.7` is **fix now** (see [focus](#focus));
   finding IDs alone (`R1.3`, `show R1.3 R1.7`) are a **pick** (see [focus](#focus)); empty is **next**. Plain words
   map the same way ("go through the review" → next, "focus mode" or "switch to step mode" → mode switch, "what's
   still open?", "show me R6's findings" or "list the review" → grok, "let's look at R1.3" → pick, "implement the
   batch" → implement, "post the replies" → post, "did the reviewer answer?" or "sync the PR" → refresh, "R1 is done,
   close it" → close, "R1.3 won't fix, intentional" → decision).

**The current review** is the one the user names (`R2`), else the highest-numbered review not closed that still has
open or queued findings, else the highest-numbered one not closed. A closed review is current only when named. No
reviews yet: say `<KEY> has no reviews` and stop (except in run and import); all of them closed: say `<KEY> has no
open reviews` and stop (except in run, import and status).

## The review file

`reviews/R<n>-<YYYY-MM-DD>-<slug>.md`. `<n>` is one more than the highest `R` number among the files in `reviews/`,
the rollup lines in `ticket.md` and `deleted R…` lines in `log.md`; never reused. `<slug>`: `diff` for the current
diff, `pr-<number>`, the branch or file name in lowercase with runs of other characters turned into `-` (at most 40
characters), or `pasted`. You write these files yourself (never a subagent).

```
# R1 — code-review of current diff
ticket: DL-1 · date: 2026-11-23 14:05 · source: code-review (medium) + architect (spec)
target: current diff
mode: step

## Batch
<!-- Queued findings wait here until the user says to implement them. -->
queued: R1.2, R1.4 · files: src/cache.ts, src/quote.ts · size: small (two local changes)
interactions: R1.2 and R1.4 both change loadProfile(); do them together

## Findings

### R1.1 — Retry loop never stops on 4xx
where: src/client/retry.ts:41 · severity: important · source: code-review
problem: Every non-2xx response is retried, including 400 and 404, so a bad request spins until the 5-minute
timeout. A quote for a deleted account hangs.
fix: Stop on 4xx other than 429.
status: open

### R1.3 — Quote total rounded per line, not per quote
where: src/quote/total.ts:22 · severity: minor · source: code-review
problem: Each line is rounded to cents before summing, so a quote's total can differ by a cent from rounding the
sum.
status: dismissed by architect: settled by D4 — D4 rounds each line to cents so quote totals match the invoices

### R1.5 — Profiles cached in Redis, spec says in-process
where: src/cache/profile.ts:12 · source: architect · spec: diverges (spec §Design > Caching; D5)
problem: The change adds a Redis client for profiles; D5 records the in-process cache as the intended design.
status: open
```

- Header: `source:` is `code-review (<level, or default>)`, plus ` + architect (spec)` when the spec was checked, or
  `import (<PR #42 by @reviewer | path | pasted text>)`. `target:` is what was reviewed, in a few words. `mode:` is
  the review mode, `step` or `focus` (see [Review modes](#review-modes-step-and-focus)): a review from `run` starts
  with `mode: step`, an imported one with `mode: focus`; a review without the line is in step mode. It changes only
  when the user switches modes.
- **Batch**: `queued:` lists queued IDs (`queued: none` when empty), the files they touch and a rough size: `small`,
  `medium` or `large`, with a few words on why. `interactions:` (only when there are some) names queued findings
  that touch the same function or lines, depend on each other's order, conflict, or where one fix subsumes another.
  After an implement, a line `last implemented: <YYYY-MM-DD HH:MM>: <IDs>; lint <result>; tests <result>`. Work the
  size and interactions out by reading the code at each location; keep the block current on every change.
- **Findings**: `### R<n>.<m> — <short title>`, numbered from 1 in the order the source gave them. `where:` is
  `path:line` relative to the code repo (`path` alone, or `PR` for a general comment, or `unknown`), then any of
  `severity: <the source's word>`, `source: code-review | architect | import`, `by: @<reviewer>`, `spec: <diverges
  | unrecorded decision> (<refs>)`. `problem:` is the source's own words (code-review: summary, then the failure
  scenario), not reworded or shortened; wrap long lines. `fix:` only when the source suggests one. The title is the
  source's short summary if it gave one, else its claim cut to a few words.
- **PR ledger lines**, only in a review imported from a GitHub PR, which is also the ledger for answering it: `ref:`
  right after `where:`, then, between `fix:` (or `problem:`) and `status:`, the thread's later exchange (round
  records and `reply @who:` lines, oldest first), then `commit:`, `reply:` (or `reply-draft:`) and `posted:`, in
  that order. Each appears once it has content (`posted:` may stand empty next to a `reply:`):
  - `ref:` where the finding came from, written at import and never changed: `thread <thread node ID> · comment
    <root comment ID>` for an inline thread, `review <review ID>` for a review body, `pr-comment <comment ID>` for a
    conversation comment.
  - `commit:` the hash (short or full) of the code commit that resolved it, or several, in the order they were
    given, comma-separated (`commit: 875a5ac, 1f2e3d4`: a fix that missed something gets a later commit, since the
    PR isn't rebased during review). This is the one exception to keeping code repos' git state out of devlog files
    (citing the resolving commits is part of answering PR feedback; the PR isn't rebased during review, so the
    hashes stay valid). Nowhere else (but the round records below), not in `status:` notes or other reviews.
  - `reply:` the reply to post, the user's own words verbatim: never reworded, never wrapped; its line breaks are
    the user's, and it runs to the next `posted:` or `status:` line. Writing it is approving it: only `reply:` is
    ever posted. `{commit}` in it stands for the finding's commits, filled in when it's posted (see
    [Replies](#replies)).
  - `reply-draft:` a draft reply the user asked you to write, in place of `reply:` until they approve it (then it
    becomes `reply:`, as approved). Never posted. Same layout as `reply:`.
  - `posted:` empty until the reply is posted, then the posted comment's URL. Delivery is tracked here, apart from
    `status:` (what was decided). Only `devlog-post.sh` writes a URL here.
  - **Rounds**, written by a [refresh](#refresh), when someone other than the user comments on the thread after the
    last comment the finding holds, and by a **follow-up round**, when the user adds a commit to a finding whose
    reply was already posted (see [Decisions](#decisions)): the thread's exchange goes on after `fix:` (or
    `problem:`), oldest first. The user's posted reply becomes a **round record**, `round <N>: <the reply as posted:
    its text with {commit} filled in as it was posted>` (running to its next line, verbatim, line breaks kept),
    `round <N> posted: <its URL>` and, when the finding had a `commit:`, `round <N> commit: <that commit: list, as
    it was>`, numbered from 1 per finding; a reply the user made on GitHub directly is a round record the same way,
    with its URL (and no `round <N> commit:`). The `round <N> commit:` line records which commits that round's reply
    covered, so a later reply's `{commit}` cites only the ones added since. Each new comment by someone else is a
    `reply @who: <its text>` line, verbatim. When a posted reply became a round record, fresh `reply:` and
    `posted:` follow (empty after a refresh; `reply: Also in {commit}` after a follow-up round). Round records are
    history: they're never changed, and `devlog-post.sh` posts only the current `reply:`.

  ```
  ### R3.2 — Retry loop never stops on 4xx
  where: src/client/retry.ts:41 · source: import · by: @reviewer
  ref: thread PRRT_kwDOAbc123 · comment 1873402211
  problem: This retries every non-2xx, including 404s.
  commit: 4e1f0c2
  reply: Good catch, now stops on 4xx other than 429 in {commit}.
  posted:
  status: fixed
  ```

  The same finding after it was posted and the reviewer answered, as a refresh leaves it:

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

  A finding whose fix missed something, after the user added a second commit to its posted reply ("R3.4 also fixed
  in 1f2e3d4"), a follow-up round whose reply posts as "Also in 1f2e3d4":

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

  devlog never commits or pushes code; these lines only record.

  **Groups**: PR findings with one root cause (the same issue raised in several threads, e.g. a teammate and a review
  bot on the same lines) are linked, not merged: each later one gets ` · same as R3.2` at the end of its `where:`
  line, naming the group's first finding. Each keeps its own `problem:`, `ref:` and reply; they are stepped through
  and decided together (see [next](#next)).
- `status:` is one line, and the only line that changes after writing (besides the header's `mode:`, the Batch
  block, and a PR review's `commit:`, `reply:`, `reply-draft:`, `posted:`, `same as` and the rounds a refresh or a
  follow-up round adds):

| Status | Meaning |
|---|---|
| `open` | undecided; `open: skipped by batch <time>: <reason>` after a batch skipped it; `open: reviewer replied <date>[ · was <earlier status>]` after a [refresh](#refresh) found a new round on its thread |
| `queued` / `queued: <instructions>` | in the batch; a failed attempt appends ` · attempt <time> failed: <reason>` |
| `implemented (unverified) <time>: <note> · lint <result> · tests <result>` | the batch agent changed it; not checked by the user |
| `fixed` / `fixed: <note>` | the user said so; `fixed: thread resolved on GitHub by @who` when a [refresh](#refresh) found the thread resolved by someone other than the user |
| `answered` / `answered: <note>` | a PR finding answered with a reply only, no code change (a question, an explanation) |
| `won't fix: <reason>` | real, but staying as it is |
| `deferred → F4` / `deferred → F4: <reason>` | promoted to follow-up F4 in `ticket.md` |
| `dismissed: <reason>` | not a real issue |
| `dismissed by architect: settled by D4 — <reason>` | a current decision explicitly settles it ([run](#run) step 5); not stepped through, and the user can reopen it |

A reason the user didn't give is written `no reason given`, except on won't fix and defer when the finding has a
recorded reply (see [Decisions](#decisions)). `dismissed by architect` and a refresh's `open:
reviewer replied` and `fixed: thread resolved on GitHub` are the only statuses set neither on the user's word nor
from a batch report; the architect's is always written as the architect's, never as `dismissed:`. Marking a finding
fixed when the reviewer resolves its thread is the user's standing decision (2026-12-16), the one case of `fixed`
without their word for that finding.

**Rollup line** in `ticket.md` under `## Reviews`, one per review, rewritten on every change to the review:

```
- R1 code-review of current diff (2026-11-23): 9 findings · 3 open · 2 queued · 1 implemented · 2 fixed · 1 won't fix → reviews/R1-2026-11-23-diff.md
```

Kind is `code-review` (with the spec checked too: `code-review + spec`) or `import`. Counts in this order: findings,
open, queued, implemented, fixed, answered, won't fix, deferred, dismissed, dismissed by architect (`2 dismissed by
architect`); omit zero counts except `open`.

A **closed** review's rollup line is checked off in place and ends with when and why (see [close](#close)):

```
- [x] R1 code-review of current diff (2026-11-23): 9 findings · 0 open · 7 fixed · 2 won't fix → reviews/R1-2026-11-23-diff.md · closed 2026-12-01: PR merged
```

`/devlog:status`, the status pane and `/devlog:ticket` leave closed rollup lines out; the review file stays as it
is. A closed review's rollup line is still rewritten on any change to it, keeping `[x]` and its `closed` part.

## run

`run [target] [level]`, in either order. The level is a word among `low medium high xhigh max`; anything else is
the target (a PR number or URL, a branch, a path, a range), passed through as given. `--max-findings <n|all>` is
passed through. Drop `--fix` and `--comment` (and `--post`) and say in one line that `/devlog:review` doesn't fix or
post; queue and implement instead. `ultra` isn't supported here (its results arrive later, in the cloud): say so and
suggest importing its output once it's in. Use `max` only when the user typed it.

1. **Spec check first, when `<ticket dir>/spec/` exists**, so it runs alongside the review:
   - Write the change to `<scratch>/review-<KEY>-R<n>.diff` with read-only commands: no target, `git diff
     @{upstream}...HEAD` then `git diff HEAD` appended (no upstream: `git diff main...HEAD`, or `master`, then `git
     diff HEAD`); a PR, `gh pr diff <number>`; a branch, `git diff main...<branch>` (or `master`); a range, `git
     diff <range>`. Run each command on its own (`>` then `>>`), not grouped or chained. A path target needs no
     diff.
   - Send the architect (see [Reaching the architect](#reaching-the-architect)) `Review: check the change in <diff
     path> (target: <target>) against the spec. Write nothing.` For a path target: `Review: check <path> against the
     spec. Write nothing.` Don't wait for it yet.
2. **Run code-review**: invoke the `code-review` skill with the Skill tool, args `<level> <target>
   [--max-findings …]` (whichever are given; empty is fine). Let it run to the end; don't steer or cut it short.
3. **Capture** its findings, whichever way it reported them:
   - a `ReportFindings` tool call: one finding per entry of its `findings` array (`file`, `line`, `summary`,
     `short_summary`, `failure_scenario`, `severity`; a `summary` ending in `Fix: …` gives the `fix:` line)
   - a JSON array of finding objects (usually in a ```json fence) with those same keys: the same
   - text lines like `path:123 — [severity —] problem[. Fix: …]`: one finding per line
   - `[]`, `(none)` or an explicit "no findings": zero findings
   - anything else: each distinct issue it states is a finding; if its location can't be read, `where: unknown`.

   Never drop, merge, re-rank or add findings, and never judge them while capturing. If code-review reports it
   couldn't read the change ("nothing was reviewed"), show that line, write nothing, and stop (still wait for and
   discard the architect's reply).
4. **Spec findings.** Wait for the architect's reply. Each numbered item becomes a finding after the code-review
   ones, with `source: architect` and `spec: <its kind> (<its refs>)`. `Nothing against the spec` adds none. The
   architect writes nothing for a review: no divergence, vetting or qa entry. If it says it wrote something, tell the
   user.
5. **Vet against the decisions**, when the spec was checked, code-review gave at least one finding, and
   `<ticket dir>/spec/decisions.md` has a `D` entry. Code-review findings are numbered first (`R<n>.1` up), so their
   IDs are known now. Write them to `<scratch>/review-<KEY>-R<n>-findings.md`, each as its heading and its `where:`,
   `problem:` and `fix:` lines exactly as they'll go in the review file (not the spec findings). Send the architect
   `Review vetting: check the code-review findings in <path> against the current decisions. Write nothing.` and wait
   for its reply.
   - Each item it lists (`R1.3 · settled by D4: <reason>`) sets that finding's status to `dismissed by architect:
     settled by D4 — <reason>`, its words as given. Every other finding is `open`. `Nothing settled by a decision`
     dismisses none.
   - An item naming no finding from the file, or no `D` entry, is applied to nothing; list it in step 7 as `Not
     applied: <the item>`.
   - Never dismiss a finding yourself here, add to the architect's list or drop from it: it judges, you record. The
     findings it dismisses stay in the file, counted, and the user can reopen any of them.
6. **Write** the review file (`mode: step`, or `mode: focus` for an import; Batch `queued: none`), add the rollup
   line under `## Reviews` in `ticket.md`, append to `log.md` `## <YYYY-MM-DD HH:MM> — review`, then `R<n>
   code-review (<level>) of <target>: <N> findings (<k> from the spec check; <d> dismissed by architect: <IDs>) →
   reviews/<file>` (omit a zero part, and the parentheses when both are), and run `devlog.sh sync "<KEY>: review
   R<n>"`.
7. **Show**: the rollup line, one line per finding (`R1.2 · important · src/x.ts:41 · <title>`, with ` · dismissed by
   architect (D4)` added on those), then, when any were, one line `Dismissed by architect: <d> (R1.3 by D4, R1.6 by
   D2) — not stepped through; "reopen R1.3" to decide one yourself.`, any `Not applied:` lines, the sync lines, then
   the first open finding as in [next](#next). An import, in focus mode, presents no finding: end with `R<n> is in
   focus mode: pick findings by ID, or "step mode" to step through them.` and end the turn.

## import

`import <source>`. The source is read-only: never edit, move or delete it, and never write anything to GitHub.

- **A PR**: a number, `#42`, or a GitHub pull request URL. Run `devlog.sh pr-import <KEY> <PR>`: it reads the PR
  with read-only `gh` (GraphQL queries and GETs, never a mutation) and writes the candidates to a file in scratch,
  printing its header (the PR, `refresh:`, counts) and its path. Read the whole file. It has already left out
  resolved threads, threads whose last comment is the user's (already answered; listed under `## Not imported` as
  `last comment yours`), the user's own review bodies and comments, review bodies without text, and, on a refresh,
  everything the open review already has a `ref:` for (its threads that changed are listed apart; see
  [refresh](#refresh)). Outdated threads are flagged `(outdated)` in their `where:`,
  and authors GitHub marks as bots carry `· bot` and a `[bot]` login. From the candidates:
  - **Each thread** (`### thread …`) is one finding. `where:` its location as given (`(outdated)` kept), then
    `source: import · by: @<root comment's author as given>` (a bot keeps `[bot]`: `@greptile-apps[bot]`); `ref:`
    the text after `### `, exactly; `problem:` the root comment in its own words, then the thread's later comments
    folded in as `reply @who: …` (a comment marked pending is the user's unsent draft: leave it out).
  - **A review body** (`### review …`) that asks for a change or asks a question is a finding with `where: PR` and
    `ref: review <id>`. Skip bodies that only approve or point to the inline comments ("LGTM", "see comments", "a
    few nits inline").
  - **A conversation comment** (`### pr-comment …`) that raises an issue or asks a question is a finding with
    `where: PR` and `ref: pr-comment <id>`. Skip acknowledgements ("thanks", "done") and bots that raise no issue
    (CI, changeset, deploy and other bots).
  - **Review bots** (Greptile and the like) are told apart by login: a `· bot` author whose threads review the code.
    Their threads are findings like anyone's. Their summary comment or review body (Greptile's carries `<!--
    greptile_summary -->`) mostly repeats their inline threads: take from it only the issues that none of that
    bot's threads covers (same file and same issue), counting the threads under `## Not imported` too; each with the
    summary's `ref:`. Skip the rest of it (overview, confidence scores, file tables).
  - **Groups**: findings that raise the same issue with one root cause (the same bug flagged by a teammate and a
    review bot, one mistake repeated at several lines) are linked with ` · same as R<n>.<m>` at the end of the later
    ones' `where:` lines, naming the lowest-numbered of them; never merged, each keeps its own words and `ref:`.
    Link only what is clearly one issue; when unsure, leave them apart. On a refresh, a new finding may link to an
    existing one.
  - `severity:` only when the comment labels itself (`nit:`, `blocking:`, a review bot's own label such as `logic:`
    or `style:`), in its word. `fix:` when the comment suggests one (a suggestion block counts).
  - `## Not imported` is reference only, never findings. Never reply, resolve, approve or post.

  **Refresh**: when the header says `refresh: R<n> (…)`, the PR already has an open review, and `import` refreshes
  it instead of starting a new one, exactly as [refresh](#refresh) does from its step 2. A closed review is never
  refreshed: importing its PR again starts a new review.
- **A file** (starts with `/`, `~` or `.`, or names an existing file): saved `/code-review` output is captured as in
  run step 3; anything else (a reviewer's notes, a doc), each distinct issue is a finding, in its own words.
- **Otherwise**, the rest of the argument (or the text the user pasted with the request) is pasted text, read like
  a file.

Then as run steps 6 and 7, with `mode: focus`, `source: import (…)`, kind `import` in the rollup line (`- R2
import of PR #42 (2026-11-24): …`), and the log line `R<n> import of <source>: <N> findings → reviews/<file>`. For
a PR, `source:` starts `import (PR #<number>` (`import (PR #42 by @reviewer)`): that is how a later import of the
same PR finds the review to refresh. No spec check on import, and no vetting against the decisions: every imported
finding starts `open`. For a PR, after the findings, one line `Already answered (last comment yours): <k>` with
each thread's `path:line` and reviewer, when there are any. Anything you couldn't tell was a finding or not: list
it after the findings as **Not captured**, a few words each.

## refresh

`refresh [Rn]` brings a PR review up to date with its PR: new threads and comments become new findings, a new round
on a thread the review has reopens its finding, and a thread someone other than the user resolved marks its finding
fixed. The review is the one named, else the current review. It runs on the user's word, and on its own at two
points only: when a [next](#next) run starts on a PR review, and before [post](#post)'s dry run. Never between
findings, after a decision, or after an import (which has just read the PR).

1. **Read the PR**: the review must be imported from a PR (its header's `source:` starts `import (PR #`), else say
   `R<n> isn't a PR review; nothing to refresh` and stop (when it ran on its own: say nothing and go on). A closed
   review the user named: `R<n> is closed; a closed review isn't refreshed` and stop. Run `devlog.sh pr-import
   <KEY> R<n>` from the PR's code repo: it reads the PR in the review's header (read-only) and writes the
   candidates file; read the whole file. If it fails (gh missing, offline, not the PR's repo), show its message;
   on the user's `refresh`, stop; before `next`, say `R<n> not refreshed: <reason>` and go on with the file as it
   is; before `post`, stop (nothing is posted unchecked).
2. **New findings**: the candidates under `## Threads (new)`, `## Review bodies (new)` and `## Conversation comments
   (new)`, judged and written as in [import](#import), are appended at the end of `## Findings`, numbered on from
   its highest (`R<n>.<m+1>`, …), status `open`. A new finding may link to an existing one (`same as`).
3. **Changed threads**: each entry under `## Threads already in R<n> (changed)` names its finding in its heading.
   Apply it to that finding exactly as listed, and change nothing else in it:
   - `status:` the line to write, as given. `reviewer replied <date>: reopen` gives `open: reviewer replied <date>`,
     with ` · was <earlier status>` so the earlier decision stays readable (a deferred finding keeps `· was deferred
     → F4`). `resolved on GitHub by @who: mark fixed` gives `fixed: thread resolved on GitHub by @who` (only for a
     finding still open, queued or implemented; a decided one keeps its status, `status stays`). A queued finding
     that changes leaves the batch: update the Batch block.
   - `take:` what to add, in order, right after the finding's last exchange line (its last `reply @who:` line or
     round record, else its `fix:`, else its `problem:` text), before `commit:`: first, when it says so, the
     current `reply:` and `posted:` turned into `round <N>: <the reply text, with {commit} filled in as it was
     posted (see [Replies](#replies))>` and `round <N> posted: <the posted: URL>`, then, when the finding has a
     `commit:`, `round <N> commit: <its commit: list>` (the reply and posted lines removed from where they were;
     `commit:` stays); then each block as listed:
     a `----- round <N> · your reply on GitHub · … · <URL> -----` block as `round <N>: <its text>` and `round <N>
     posted: <URL>`, a `----- @who <date> -----` block as `reply @who: <its text>`. Every comment verbatim, line
     breaks kept, never reworded or shortened. Then, when it says so, a fresh empty `reply:` and `posted:` before
     `status:`. An unposted `reply:` or `reply-draft:` stays as it is, after the new lines.
   - The F item of a deferred finding that reopens stays as it is in `ticket.md`, open; never edit or drop it here.
   - Comments on threads the user never answered and that nobody else added to aren't listed: nothing to do.
4. **Nothing new** (no new findings and no changed threads): say `R<n>: nothing new on PR #<number>` with the
   header's counts, and write nothing. Otherwise rewrite the rollup line, append to `log.md` `## <YYYY-MM-DD HH:MM> —
   review`, then `R<n> refresh from PR #<number>: <k> new findings (<first ID>–<last ID>); reopened (reviewer
   replied) <IDs>; fixed (thread resolved) <IDs>` (omit empty parts), and run `devlog.sh sync "<KEY>: review R<n>
   refresh"`.
5. **Show** the rollup line, one line per new finding, then one line per changed finding (`R3.2 · reopened: @alice
   replied 2026-12-17 · was deferred → F4 (still open)`, `R3.4 · fixed: thread resolved on GitHub by @alice`), the
   sync lines and, as for an import, the already-answered and Not captured lines. Before `next` or `post`, keep it
   to these lines, then go on.

## Review modes: step and focus

Each review is worked in one of two modes, saved in its header's `mode:` line so it holds across sessions and
machines. A review from `run` starts in step mode; an imported one (a PR, a file, pasted text) starts in focus
mode, since a PR review is answered finding by finding, with commits and replies. Either can be switched.

- **step**: [next](#next) steps through the open findings one after another: after each decision, the next one is
  presented at once. Fixes are queued and implemented as a batch ([implement](#implement)).
- **focus**: nothing advances on its own. The user picks findings by ID, one or several, and each gets the full
  presentation followed by an open-ended discussion; after a decision, acknowledge it and stop. Findings can be sent
  to the implementer as soon as they're settled ("fix R3.4 now"), and queue and `implement` still work. See
  [focus](#focus).

**Switching**: `mode step|focus [Rn]`, "step mode", "focus mode", "switch to focus", for the current review (or the
one named). Write `mode: <step|focus>` in its header (replace the line, or add it after `target:` when the review has
none) with Edit, and acknowledge in one line, `→ R3 focus mode` (already in that mode: `R3 is already in focus
mode`). No log entry, no sync. A switch takes effect from the next finding: decisions already made stay, the batch
stays queued, and a finding presented and still undecided keeps waiting for its decision, after which the new mode
applies (in focus, acknowledge and stop; in step, run `review-next`). Switching to step with no finding waiting:
run `review-next` and present the next open finding as in [next](#next). Switching to focus: after the
acknowledgement, show the review's findings table as in [grok](#grok) and end the turn.

`review-next` and its protocol card belong to step mode, `review-show` and its card to focus mode: on a review in the
other mode, each prints a `mode:` line saying so and no finding. Then tell the user the review's mode in one line
(with how to switch) and stop; never switch modes yourself.

## next

**In focus mode** (`review-next` prints `mode: focus: …`): don't step. Say `R<n> is in focus mode: pick findings by
ID, or "step mode" to step through them.` and show the findings table as in [grok](#grok).

Step through the open findings of the current review (or the one named), in `review-next`'s order: present one, end
the turn, apply the user's answer, then the next. The order is lowest-numbered first, except in a review imported
from a PR, which goes by severity: bugs and blockers, then rule violations, then suggestions and nits, then any other
severity words alphabetically (case-insensitive), then findings without a severity, lowest number first within each
(`review-next` works it out from `severity:` and says so on an `order:` line). Findings `dismissed by architect` aren't
open, so they're never stepped through unless the user reopens one. There is no dialog: never call AskUserQuestion for
a finding.

**When the run starts on a PR review** (its header's `source:` starts `import (PR #`; the review `review-next` would
pick, or the one named), [refresh](#refresh) it first, once, then start stepping. Not when the run follows an
import or a refresh, and never between findings: a decision followed by the next finding doesn't refresh.

**For every finding**, run `devlog.sh review-next <KEY>` (add `Rn` when the user named a review, and
`--skip=<IDs>` with the findings skipped so far in this pass, comma-separated) and follow the protocol card that
comes with it, however earlier replies went. It prints the review file's path, the `header:` line (ID, severity,
source, `where:`, position `3 of 9; 4 open`), the finding as written and the `batch line:`; devlog's PostToolUse hook
adds the finding's protocol card to the context. When it prints `no open findings`, say so and show its batch line
and rollup line.

- **A group** (findings linked by `same as`): `review-next` prints the group's open findings together, each with its
  header, and a `group:` line. Present them as one: the first one's header and Comment block, then each other's
  header line and Comment block, one synopsis and context that cover what each thread says (in its own words where
  they differ), one recommendation.
  The user's decision applies to every finding in the group (each gets the same status); replies stay per finding.
  A `linked:` line means the finding's group was decided earlier: say how, and recommend the same unless it differs.
- **Reopened** (a `reopened:` line: a refresh found a new round on its thread): the context says what the reviewer
  said since the last round and how the finding was decided before (the `was` part). One that was deferred says
  `deferred to F<n>, still open` (or that the F item is no longer open, as the line says). Deferring it again keeps
  that F item (`deferred → F<n>`, no new one). Any other decision on it is recorded, then ask in plain words what to
  do with F<n> (keep it, check it off, or drop it) and end the turn; never edit or drop the F item unasked. The user
  may answer the reviewer with a new reply (`reply R3.2: …`), which is the next round.
- **Skips**: a skipped finding stays `open` (nothing is written); keep the run's skipped IDs in the conversation
  only. When `review-next` prints `no open findings left but the skipped ones: …`, the first pass is over: say
  `Skipped: <IDs>, offered again`, and start a second pass over just those, running `review-next` without the first
  pass's skips (and with the second pass's own skips). When the second pass ends the same way, the run ends: say
  `Still open (skipped twice): <IDs>` with the batch line.

**Your thinking is not shown to the user; only reply text is.** The presentation must be a visible text block in your
reply, written out in full. A presentation worked out in thinking, or summed up there, is never seen, and a turn that
ends without it leaves the user with nothing to decide on.

**1. Presentation**, as normal reply text, and the last thing in the turn: after it, no tool call and no dialog; the
turn ends and the user answers in plain words. Before writing it, read the code at the location and its callers
(and, for a spec finding, the spec section and decision it cites), so the context and the recommendation rest on the
code, not on the finding's wording alone. In this order:

```
R1.3 · important · code-review · src/import/run.ts:48 (3 of 9; 4 open)

Comment:
> <the finding's problem: text, exactly as stored>
> reply @who: <a later comment in the thread, as stored>
> fix: <the finding's fix: text, exactly as stored>
> round 1: <the user's reply as posted, as stored>
> round 1 posted: <its URL>
> reply @who: <the reviewer's answer, as stored>

<synopsis>

<context>

Recommendation: queue: clamp the index to the list length. <why, briefly>

Batch R1: 2 queued (R1.2, R1.4) · 2 files · small · R1.2 and R1.4 both touch loadProfile()
```

The output style's terse rule doesn't apply to the presentation. It has to carry enough detail for the user to
decide without opening the code or remembering the finding: a presentation of one or two sentences is not
sufficient, however clear the finding seems to you.

- **Header** and **batch line** (last): as `review-next` printed them.
- **Comment**: the finding as written, so the user reads the source's own words before your synopsis of them; in
  every review, not only one imported from a PR. `Comment:`, then the `problem:` text (without the `problem:`
  label) quoted exactly as `review-next` printed it, every stored line as a `> ` line: word for word, including the
  folded `reply @who: …` lines of a PR thread, each on its own line. Then, when the finding has a `fix:`, its text
  the same way as a `> fix: …` line (and any lines it runs on to). Then, in a PR finding with rounds, the rest of
  the exchange the same way, in file order: each round record (`> round 1: …` and `> round 1 posted: <URL>`) and
  each later `> reply @who: …` line, so the user reads the whole exchange in order (not `round <N> commit:`,
  `commit:`, the current `reply:` or `posted:`, or `status:`). Never trimmed, shortened, reworded or summed up, however long it is; the "under a screen" guidance below applies to the rest of the presentation, not to it.
- **Synopsis**: one short paragraph saying what the problem is, in plain words, true to the source's claim. If you
  think the claim is wrong, say so in the recommendation; don't soften the synopsis.
- **Context**: enough for the problem to make sense to someone who remembers nothing about it: what the code does
  there and why it matters (the failure scenario, who calls it, the spec reference for a spec finding, a queued
  finding it interacts with). Include everything relevant, concisely. Never lean on earlier output ("as above", a bare
  ID): restate what's needed. A few numbered code lines, read from the file, only when they really help. Keep the
  rest of the presentation readable in well under a screen; the user finds repeated screenfuls tiring.
- **Recommendation**: a suggested resolution and a justification. Usually a concrete fix (`queue: <fix>`, the fix as
  instructions for the batch agent, which may differ from the source's `fix:`), but `won't fix: <reason>`, `defer` or
  `dismiss: <reason>` when that's the honest call. On a spec finding it may be to keep the code and record the
  divergence (`keep the code: <reason>`). On a PR finding that asks a question or needs only an explanation, it may
  be `answer only` (no code change; the user writes the reply). Never suggest reply text unless the user asks for a
  draft. This is the one place you give an opinion on a finding, because the user asked for one here; nowhere else.

**2. Applying the answer**, from the user's next message, about the finding just presented:

- **Accept** ("accept", "yes", "ok", "go with that"): apply the recommendation exactly, as in
  [Decisions](#decisions): `queued: <the recommended fix>`, `won't fix: <the recommended reason>`, defer, or
  `dismissed: <the recommended reason>`. Keeping the code on a spec finding takes the divergence route in Decisions,
  with the recommendation's reason.
- **Dismiss** ("dismiss", "not real", with or without a reason): `dismissed: <reason>`, else `dismissed: no reason
  given`.
- **Skip** ("skip", "later", "come back to it"): record nothing; add it (with its group) to this pass's skips, and
  go on to the next finding.
- **Anything else** that decides it (queue with other instructions, won't fix with a reason, defer, fixed, answer
  only, a divergence): read as a decision under [Decisions](#decisions). A reply (`reply R1.3: …`) given with it is
  recorded too, as in [Replies](#replies); a reply alone doesn't decide the finding.
- A question about this finding: answer it and end the turn; don't present it again. A decision on another finding
  by ID: record it, acknowledge it, and end the turn; this finding still waits. "Stop" (or the like), or the user
  turning to something else: stop stepping and record nothing for this finding. Unclear: ask, and record nothing
  until it's clear.

After recording, acknowledge in one line as in Decisions, then run `review-next` again and give the next open finding
its full presentation, until none are left or the user stops. If the user switched the review to focus mode while
the finding waited, don't: acknowledge and end the turn.

## focus

In focus mode the user drives: you present what they pick, discuss it as long as they want, record what they decide,
and never move on by yourself. There is no dialog: never call AskUserQuestion for a finding.

- **list** (`list [Rn]`, "what's open?"), in either mode: the findings table, as in [grok](#grok). End the turn.
- **Pick** (`R3.4`, `show R3.4 R3.7`, "let's look at R3.4 and R3.7"): run `devlog.sh review-show <KEY> <IDs>` (IDs
  of one review, comma- or space-separated) and follow the focus-mode protocol card that comes with it. It prints
  each picked finding with its `header:` line and the finding as written, whatever its status (an open one with the
  other open findings of its `same as` group and a `group:` line, as `review-next` does; `reopened:` and `linked:`
  lines too), then `shown:` and the batch line. Present each one in full exactly as in [next](#next)'s Presentation
  (header, Comment, synopsis, context, recommendation; the batch line once, last), one after another; for a finding
  already decided, the context says how (its `status:`), and the recommendation may be to leave it so. Groups and
  reopened findings are presented as in next. The presentation ends the turn. A pick in step mode: `review-show`
  says so; tell the user `R<n> is in step mode; "focus mode" to pick findings by ID.` and stop.
- **Discussion**: after the presentation the conversation is open: answer questions, read more code, weigh
  alternatives, sketch what a fix would look like (as words, never as an edit), for as many turns as the user
  wants. Don't present the finding again, don't press for a decision, and don't move to another finding.
- **Decisions** are as in [Decisions](#decisions), by ID or about the finding (or group) under discussion, and
  several may come in one message ("R3.4 queue, R3.7 won't fix: intentional, R3.9 dismiss"): record each, then one
  acknowledgement line per decision, and end the turn. Never run `review-next` or present another finding unasked;
  the user picks what comes next.
- **Fix now** ("fix R3.4 now", "implement R3.4 and R3.7", "go ahead and fix it" about the finding under discussion),
  in focus mode: just those findings go to the implementer at once, as in [Fix now](#fix-now). In step mode, fixing
  goes through the batch: record the findings as queued (with the instructions as below), acknowledge, and add
  `Fixing at once is a focus-mode action ("focus mode" to switch); "implement" runs the batch.`
- **Queue** and **implement** work as in step mode; in focus mode, [implement](#implement) goes to the review's
  implementer (see [Fix now](#fix-now)).

## Decisions

The user decides a finding in plain words after `next` presented it ("accept", "dismiss", "queue it", "won't fix,
it's intentional"), or by ID at any time ("R1.3 won't fix, intentional", "queue R1.4: use the existing helper",
`/devlog:review R1.4 queue`). A decision by ID outside stepping is recorded directly, with no presentation. Without an
ID, the decision is about the finding you showed last. For each:

- **queue** (with optional instructions, kept in the user's words): `queued[: <instructions>]`.
- **won't fix** (reason): `won't fix: <reason>`; with no reason given, the reply's (below), else `won't fix: no
  reason given`.
- **defer** (optional reason): append `- [ ] F<n> R1.3: <title> (<where>)` to `## Follow-ups` in `ticket.md` with
  the next F ID, and set `deferred → F<n>`, or `deferred → F<n>: <reason>` with a reason; with no reason given, the
  reply's (below), else plain `deferred → F<n>`. A finding reopened by a refresh that was deferred (`· was deferred
  → F<n>`) and whose F item is still open keeps it: set `deferred → F<n>` again (with the reason as above), adding
  no item.
- **A recorded reply is the reason** for won't fix and defer when the user gives none: a finding with a `reply:`
  that has text (not a `reply-draft:`, round record or empty `reply:`) takes it as the reason, its lines joined into
  one with single spaces (blank lines dropped), otherwise verbatim (`{commit}` kept as written). A reply given in
  the same message as the decision is recorded first, so it counts. In a group, each finding takes its own reply.
  When a reply is recorded after such a decision (see [Replies](#replies)), the reason follows it: `won't fix: no
  reason given` becomes `won't fix: <the reply>`, a plain `deferred → F<n>` becomes `deferred → F<n>: <the
  reply>`, and a reason taken from the earlier reply (the same text, joined) is replaced by the new one. A reason the
  user gave is never replaced.
- **dismiss** (reason): `dismissed: <reason>`.
- **fixed**, only on the user's explicit word for named findings ("R1.2 fixed", "R1.2 and R1.4 are fixed", "all
  implemented in R1 fixed"): `fixed[: <note>]`, or by a [refresh](#refresh) finding the thread resolved by someone
  other than the user (no commit is asked for then). A subagent's report never marks anything fixed. In a PR review, also
  record the resolving commits as `commit:` (in no other review: there the hash isn't written anywhere):
  - **With a hash** ("R3.2 fixed in 4e1f0c2"): check it with `git log -1 --format='%h %s' <hash>` (read-only). A
    commit: write `commit: <hash as the user gave it>`. Not a commit in this repo: record `fixed`, say `<hash> isn't
    a commit here` and ask for the right one; no `commit:` until it's clear. When the finding already has a
    `commit:` with other hashes, record `fixed`, then ask and end the turn: `R3.2 already has commit 875a5ac. Add
    1f2e3d4 to it, or replace it?` (naming all of its hashes). On "add", add it as below; on "replace", `commit:
    <the new hash>` alone (a replace never opens a follow-up round). A hash already in `commit:`: nothing changes.
  - **Also fixed** ("R3.2 also fixed in 1f2e3d4", "1f2e3d4 also fixes R3.2"): a commit that adds to the fix,
    checked the same way. Record `fixed` and append it to `commit:`, after the hashes already there, comma-separated
    (`commit: 875a5ac, 1f2e3d4`); with no `commit:` yet, write it as above. A hash already in `commit:`: nothing
    changes; say so. Without a hash ("R3.2 also fixed"), offer candidates as below (leaving out the hashes already
    listed) and add the one the user picks.
  - **Follow-up round**: when a hash is added to a finding whose current `posted:` has a URL (its reply already went
    out), the thread gets a new round: the current `reply:` and `posted:` become a round record, as a
    [refresh](#refresh) writes them (`round <N>: <the reply as posted>`, `round <N> posted: <URL>`, `round <N>
    commit: <the commit: list from before the hash was added>`, after the finding's last exchange line and before
    `commit:`), the hash is appended to `commit:`, and `reply: Also in {commit}` and an empty `posted:` follow,
    recorded and approved as the user's own default wording (in it, as in any reply after a round, `{commit}` cites
    only the commits added since: see [Replies](#replies)). The next `post` sends it. Echo it with the
    [receipt](#replies) after the acknowledgement line. A finding whose reply isn't posted yet keeps it: it will
    cite every commit.
  - **Without one** ("R3.2 fixed"), when the finding has no `commit:` yet: look up candidates with `git log
    --format='%h %ad %s' --date=short -n 5 -- <the finding's files>` (its `where:` paths; the group's, for a group),
    newest first. Record `fixed`, then ask in plain words and end the turn: one candidate, `R3.2: resolved by
    4e1f0c2 (2026-12-15, <subject>)? Yes, another hash, or none.`; several, list them numbered and ask which one
    (or another hash, or none). `where: PR`, or no candidates: ask for the hash. Write `commit:` only from the
    user's answer; "none" leaves it out. Never pick a commit yourself.
  - The commit is the same for every finding in a group decided together; each finding is added to (and gets its
    follow-up round) on its own.
  - **Default reply**: when `commit:` is written from the user's word (a hash given with "fixed in", or the right one
    given in its place; a candidate picked or confirmed, or another hash given, in answer to the question above), a
    finding with no reply yet (no `reply:` line, or the empty `reply:` a refresh leaves after a round record) also
    gets `reply: Fixed in {commit}` (a hash added by "also fixed" too; a follow-up round gets `Also in {commit}`
    instead, above), recorded as in [Replies](#replies) (an empty `posted:` added if there's none)
    and approved like any reply: it's the user's own default wording. A finding with a `reply:` that has text, or
    with a `reply-draft:`, keeps it as it is. In a group, each finding without a reply gets it. Echo it with the
    [receipt](#replies) after the acknowledgement line, one per finding that got it.
- **answer only** ("answer only", "just answer it", "R3.4 answered"), for a PR finding that needs a reply and no code
  change: `answered[: <note>]`. If it has no `reply:` yet, add to the acknowledgement `(no reply yet: reply R3.4:
  <your words>)`.
- **link** ("R3.5 same as R3.2") / **unlink** ("unlink R3.5"), in a PR review: add ` · same as R3.2` to the end of
  R3.5's `where:` line (naming the group's lowest-numbered finding), or remove it. Statuses don't change.
- **reopen** / **unqueue**: back to `open`. Reopening a finding `dismissed by architect` puts it in the step-through
  like any open one. Any other decision on it by ID (dismiss, won't fix, queue, …) simply replaces the architect's
  status with the user's.
- **delete**, only on the user's explicit word naming it ("delete R1.4, it was pasted twice", "delete R2"): remove
  the finding (its heading through the line before the next) or the whole review (its file and its rollup line),
  never on your own or to tidy up. If an `F` item names the finding, or a deleted review's findings, report it and
  ask before deleting; never edit or drop it unasked. Then append a `note` entry to `log.md`, `deleted R1.4
  (reviews/<file>): <title>` or `deleted R2 (reviews/<file>): <its heading>`, so the IDs stay counted. Acknowledge
  `→ R1.4 deleted`.
- On a spec finding, keeping the code as it is ("R1.5: keep Redis, two instances need a shared cache", or accepting
  a recommendation to keep the code) is a divergence decision: follow "When the user decides" in the `devlog:design`
  skill, then set `won't fix: divergence recorded as D<n>`. That includes its re-plan check: when the ticket has
  planned items, finish the re-plan dialog (and apply what the user accepts) before presenting the next finding.

A decision on a finding of a group decided together (presented as one by `next`) is written to every finding in the
group, each with the same status (but a reason taken from a reply, which is each finding's own).

Then update the Batch block (when the batch changed) and the rollup line. Acknowledge with one line, `→ R1.3 won't fix`,
`→ R1.4 queued`, `→ R1.3 deferred → F4`, `→ R3.2, R3.5 fixed · commit 4e1f0c2`, `→ R3.4 fixed · commits 875a5ac, 1f2e3d4
· follow-up round 2` (a reason taken from the reply shown with it: `→ R3.4 won't fix: <reason> (from the reply)`). If
the decision was about the finding `next` just showed, run `review-next` and present the next open finding as in
[next](#next), with its full presentation (after the commit question, when one was asked: once it's answered). In focus
mode nothing follows the acknowledgement: end the turn (see [focus](#focus)). Several decisions in one message are each
recorded, with one acknowledgement line each. Decisions get no log entry (a delete gets its `note`) and no sync. If a
word doesn't clearly say which decision or which finding, ask; record nothing until it's clear.

## Replies

Only in a PR review. A reply is the user's words, never yours: you record it, you never write, reword, shorten,
correct, translate or wrap it.

- **`reply R3.2: <text>`** (any case; a group's IDs or several IDs, `reply R3.2, R3.5: <text>`, give each the same
  text): write `reply: <text>` in the finding, exactly as the user typed it after the colon, every character and line
  break kept (a line after the first that starts with `posted:` or `status:` would end it: if the text has one, say
  so and ask how to change it), plus an empty `posted:` line if there's none. That form is the approval: nothing
  else is needed before it's posted. It replaces an earlier `reply:` or `reply-draft:` (the fresh empty `reply:` a
  refresh left after a round record, too). A finding whose `posted:` already has a URL keeps its reply: say `R3.2's
  reply is already posted: <URL>` (a next round starts only when the reviewer answers and a refresh reopens it).
  Round records are never changed or replaced. On a finding decided won't fix or defer without a reason of the
  user's, the reply becomes the status's reason (see [Decisions](#decisions)).
- **Receipt**: echo it back verbatim, `→ R3.2 reply recorded:` then the text exactly as written, in a quote block
  (each line prefixed `> `), and the note `{commit} → <what it would post as now, e.g. "875a5ac and 1f2e3d4", or
  "no commit: yet; held back until there is one">` when it has `{commit}`. When the reply became the status's
  reason, one more line, the new status (`→ R3.2 won't fix: <reason>`). Nothing else (no comment on the wording).
- **`{commit}`** in a reply stands for the finding's commits; it's filled in only when the reply is posted, so the
  user can write the reply before the commit exists. It's the hashes as written in `commit:`, plain (GitHub links
  them), in order and joined as prose: `875a5ac`, `875a5ac and 1f2e3d4`, `a, b and c`. After a round, only the
  commits added since count: those in `commit:` but in none of the finding's `round <N> commit:` lines (all of
  them when that leaves none, or when no round has such a line).
- **Drafts**, only when the user asks for one ("draft a reply for R3.2"): write `reply-draft: <your draft>` in place
  of `reply:` and show it in a quote block, ending `Approve it, edit it, or write your own (reply R3.2: …).` On
  approval ("approve", "use it", "ok"), turn the line into `reply:` with the text exactly as shown; an edit the user
  gives is applied as they say and shown again for approval. A `reply-draft:` is never posted.
- Never take a reply from anything else the user says: not from discussing a finding, not from text they're
  workshopping with you, not from a decision's reason. Only `reply Rn.m: …`, approving a draft, or the defaults
  `Fixed in {commit}` when the user gives a finding's commit and `Also in {commit}` when a follow-up round opens
  (see [Decisions](#decisions)) write `reply:`.
  When it's unclear whether something is meant as the reply, ask.
- Replies get no log entry and no sync.

## post

`post [Rn]`, only on the user's word ("post the replies"); never on your own. The review is the one named, else the
current review; it must be imported from a PR (its header's `source:` starts `import (PR #`), else say `R<n> isn't a
PR review; nothing to post` and stop. Run from the code repo of the PR.

0. **Refresh first**: [refresh](#refresh) the review, so a reply isn't posted over comments the user hasn't seen. A
   finding it reopens (`open: reviewer replied …`) is held back by the script until the user has stepped through it
   and decided it again. If the refresh fails, stop.
1. **Dry run**: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog-post.sh --dry-run <KEY> R<n>` (add
   `--resolve-bot-threads` when the user asked to resolve the review bots' threads). It checks that local HEAD is
   the PR's head on GitHub and that every commit listed in a posting finding's `commit:` is in HEAD's history,
   then lists each reply it would post,
   with its full text and target, and what it holds back. It posts the replies of decided findings (fixed, won't
   fix, answered, deferred, dismissed) and holds back open, reopened, queued and implemented (unverified) ones,
   saying why. Show its output verbatim.
   - A failed check (`push first`, `pull first`, a commit not in HEAD): say so and stop. Never push, pull or fetch
     for the user; they do it, then ask again.
   - Nothing to post: say so and stop. When the refresh reopened findings, add `Reopened: <IDs> — "next" to go
     through them.`
   - Otherwise end the turn with `Post these <k> replies? The real run asks for your permission.`
2. **Real run**, when the user says yes: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog-post.sh <KEY> R<n>` with the
   same flags, exactly as the dry run (minus `--dry-run`). It isn't in this skill's allowed tools, so the user is
   asked to permit it; a refusal posts nothing: say so and stop. The script reads the review file itself (never pass
   it IDs or text), posts, and writes each reply's URL to its `posted:` line as it goes. Show its output verbatim.
3. Append to `log.md` `## <YYYY-MM-DD HH:MM> — review`, then `R<n> replies posted on PR #<number>: <IDs>` (with `;
   not posted: <IDs> (<reason>)` when any failed or it stopped), and run `devlog.sh sync "<KEY>: review R<n>
   replies posted"`.

Never post to GitHub any other way: no `gh pr comment`, `gh pr review`, `gh api` writes or GraphQL mutations (devlog's
guard hook refuses them anyway), and never edit `posted:` yourself.

## implement

Only when the user says so (`implement`, "implement the batch", "fix the queued ones"); never on your own, and never
by fixing anything in this session. The batch is the current review's queued findings (or the review named). Empty:
say `Batch R<n> is empty` and stop.

1. **Brief.** Build it from the files, read now (the review file, `ticket.md`, the spec files):

   ```
   # Brief: <KEY> · review R<n> batch · <YYYY-MM-DD HH:MM>

   Fix these review findings in the code repo at <working directory>, for ticket <KEY> (<title>).
   Ticket context: <Where I am, 1-3 lines>.
   Scratch dir: <scratch dir>

   R1.2 — <title>
   where: <where>
   problem: <problem>
   spec: <the finding's spec: line, if any>
   suggested fix (from the review): <fix, if any>
   user's instructions (these win over the suggested fix): <instructions, if any>

   <… each queued finding …>
   Interactions noted: <the Batch block's interactions line, if any>

   Fix exactly these findings. If a finding is wrong, already fixed, or needs a decision you can't make, leave it
   unchanged: mark it skipped and say why. A finding you could fix only in part is failed, saying what's done and
   what's left.

   ## Design context
   <only when the ticket has spec/>

   Report in this format (it replaces your default):
   R1.2: done | failed | skipped — <one line: what changed and in which files, or why not>
   …
   Spec conflicts: <only if any, one item per conflict, as in your instructions>
   Lint: `<command>` — pass | fail: <what failed> | not run: <why>
   Tests: `<command>` — pass (<count>) | fail: <failing tests, one per line> | not run: <why>
   Files changed: <paths>
   ```

   **Design context**, when `<ticket dir>/spec/` exists: build it as the `devlog:delegate` skill's "Design context"
   section says (read `${CLAUDE_PLUGIN_ROOT}/skills/delegate/SKILL.md`), with the refs in the queued findings'
   `spec:` lines in place of item refs: quote each cited spec section and current `D` entry verbatim under the
   `Spec dir:` line. With a spec but no cited refs, the `Spec dir:` line and the line saying to consult it. Omit the
   empty fields of a finding. Save the brief with Write as `<scratch>/brief-<KEY>-R<n>-<YYYYMMDD-HHMM>.md`.

2. **Spawn** the implementer with the Agent tool, `subagent_type: devlog:implementer`, in the user's working tree (no
   isolation), description `<KEY> review R<n> batch`, prompt the brief's full content, then a last line `Brief saved
   at <path>.` Its own instructions cover git (read-only), dependencies, config, tests, scratch and verification, so
   the brief doesn't repeat them. Wait to be notified that it has finished; never predict its result. In focus mode,
   the brief goes to the review's implementer instead, when there is one (see [Fix now](#fix-now)), and the agent
   spawned here becomes it.
3. Record each finding from its line in the report: **done** → `implemented (unverified) <time>: <its one line> ·
   lint <result> · tests <result>`; **failed** → stays `queued`, with ` · attempt <time> failed: <reason>`;
   **skipped** → `open: skipped by batch <time>: <reason>`. A finding the report doesn't mention: as failed, reason
   `not reported`. (If the agent used its default outcome words anyway, `partial` counts as failed.) Rewrite the
   Batch block (what's still queued, plus the `last implemented:` line) and the rollup line.
4. Append to `log.md` `## <YYYY-MM-DD HH:MM> — delegated`, then `review R<n> batch: implemented (unverified) <IDs>;
   failed <IDs>; skipped <IDs>` (omit empty parts), `spec conflicts: <IDs> (<refs>)` if any, `lint: <result>; tests:
   <result>`, the files changed, and `brief: <brief path>`. No sync.
5. **Show** the agent's report lines verbatim, then the rollup line. If it reported spec conflicts, add the one line
   from the `devlog:delegate` skill's Result step 4 (`Spec conflicts are yours to settle: …`) and handle the user's
   answer as it says: keeping the code's way is a divergence decision through "When the user decides" in the
   `devlog:design` skill, and its outcome then goes to the same implementer (step 6); following the spec goes to the
   same implementer as the user's answer. Never resolve a conflict yourself. Nothing else.
6. **Follow-ups.** When the report has failed or skipped findings with a question, or spec conflicts, and the user
   answers in this session, resume the same implementer as the `devlog:delegate` skill's "Follow-ups" section says:
   keep its agent ID in the conversation only, never in a file; send with `SendMessage` the user's words verbatim,
   then `Continue the task with this answer. Same rules and report format.` (for a kept divergence, the outcome line
   that section gives). Its report keeps this review's format; handle it as in steps 3–5, with the log entry's first line
   `review R<n> batch, resumed: …`. If the send is refused or the agent is gone, spawn a fresh implementer as in step
   2 with the saved brief re-read from its file, a section `## Earlier attempt` with the previous report, and the
   user's answer, and say in one line that it started fresh.

### Fix now

In focus mode, on the user's word naming the findings ("fix R3.4 now", "implement R3.4 and R3.7", "go ahead and
fix it" about the finding or group under discussion): just those go to the implementer at once, without waiting for
the rest of the batch. Never fix anything in this session yourself.

1. **Findings**: the ones named (a group decided together goes whole), whatever their status. Other queued
   findings stay in the batch and aren't sent.
2. **Instructions**: for each, the conclusions the discussion reached on how to fix it (what to change, the approach
   the user settled on, what to leave alone), written as instructions in the user's terms; these are the user's
   instructions in the brief. Add nothing the user didn't agree to. Where the discussion settled nothing about the
   how, the recommendation the user accepted, else the source's `fix:`. When it isn't clear what the user wants
   changed, ask and end the turn; send nothing until it's clear. Set each finding `queued: <instructions>` and update
   the Batch block, so a failed attempt stays queued with them.
3. **Brief**: as in [implement](#implement) step 1, with only these findings, header `# Brief: <KEY> · review R<n>
   fix now · <YYYY-MM-DD HH:MM>`, the instructions under `user's instructions`, and the interactions that concern
   them. Save it the same way.
4. **The review's implementer**: in focus mode, one implementer per review per session does every fix now and
   implement of that review, so it keeps the context of its earlier fixes (keep its agent ID in the conversation
   only, never in a file). The first time, spawn it as in implement step 2, description `<KEY> review R<n> fix`.
   After that, send it the brief with `SendMessage` (load that tool with ToolSearch first if it's deferred): the line
   `Next task in the same review: a new brief, same rules; build on your earlier changes.`, then the brief's full
   content and `Brief saved at <path>.` If the send is refused or the agent is gone, spawn a fresh one with the
   brief and say in one line that it started fresh; it is the review's implementer from then on. Wait to be
   notified that it has finished; never predict its result.
5. **Record** the report as a batch result, exactly as implement steps 3 to 6: statuses, the Batch block (with its
   `last implemented:` line), the rollup line, a `delegated` log entry whose first line is `review R<n> fix now:
   implemented (unverified) <IDs>; failed <IDs>; skipped <IDs>`, the report shown verbatim with the rollup line,
   spec conflicts and follow-ups to the same implementer. Then end the turn: nothing advances in focus mode.

## close

`close [Rn] [reason]`, only on the user's word ("close R1", "R1 is done, the PR merged"); never on your own or to
tidy up. The review is the one named, else the current review. Closing dismisses the review as a whole from the
status views; it decides nothing about its findings.

1. **Already closed**: say `R<n> is already closed` and stop.
2. **Findings still open or queued**: ask with the AskUserQuestion tool (load it with ToolSearch first if it's
   deferred). One question, single choice, no preview fields: question `Close R<n> with <k> open and <q> queued
   findings?` (omit a zero part), header `Close`, options **Close** (`They stay as they are in the review file`) and
   **Cancel** (`Keep R<n> open`). Cancel, or a closed dialog: record nothing. Findings `implemented (unverified)`
   don't hold a close back.
3. **Close**: in `ticket.md`, turn the rollup line into `- [x] R<n> …` and append ` · closed <YYYY-MM-DD>: <reason>`
   (` · closed <YYYY-MM-DD>` without a reason; never make one up). Findings' statuses and the review file are left
   as they are. Append to `log.md` `## <YYYY-MM-DD HH:MM> — review`, then `R<n> closed: <reason>` (`R<n> closed`
   without one), with `, <k> open and <q> queued findings left as they are` when there were any. No sync.
4. Acknowledge in one line: `→ R<n> closed`.

**Reopen** (`reopen R1`, "reopen review R1", only on the user's word): the reverse. Drop `[x] ` and the ` · closed …`
part from the rollup line, append to `log.md` `## <YYYY-MM-DD HH:MM> — review`, then `R<n> reopened`, no sync, and
acknowledge `→ R<n> reopened`. `reopen R1.3` reopens a finding (see [Decisions](#decisions)), not the review.

A decision on a finding of a closed review, named by ID, is recorded as usual; the review stays closed. So does
`next Rn` or `implement Rn` on a closed review the user names.

## grok

The findings table, in either mode: `grok [Rn]`, `list [Rn]`, and any request to view, list or show a review's
findings ("what's still open?", "show me R6's findings"), unless the user asks for another format (then give that
one, and the table again next time). Read-only. Run `devlog.sh review-table <KEY> [Rn]` (the current review, or the
one named). It prints `review:`, `kind:` and `mode:` lines, then the table, then the open count, the `order:` line,
the batch line and the rollup. The table is plain text: a header row, space-justified columns, one finding per line,
every finding whatever its status, sorted by severity (the step-through's tiers, in every review) then ID number. A
PR review (header `source:` starts `import (PR #`) has the columns ID, SEVERITY, STATUS, REPLY (`none`, `draft`,
`recorded`, `held`: a reply with `{commit}` and no `commit:` yet, `posted`), COMMIT (the first `commit:` hash, with
` +N` when it lists N more, e.g. `875a5ac +1`; or blank) and
SYNOPSIS (the finding's title); any other review (run, a file, pasted text) the same without REPLY and COMMIT.

Show the table from its header row to its last row in a fenced code block, exactly as printed (never realigned,
reworded, trimmed, filtered or re-sorted: the script aligns it), then the open count and the batch line below the
block. Nothing else; it stays neutral (no recommendations). End the turn.

## status

Read-only. `status`: every rollup line under `## Reviews` not closed, then one line `Closed: R1, R3` when any are,
then the current review's batch line. `status Rn` (closed or not): that review's rollup line, its mode (step or
focus), its counts by source and by severity, and its Batch block.

## Reaching the architect

One architect per ticket per session, reused, shared with `/devlog:design` and `/devlog:ask`:

- If you spawned `devlog:architect` for this ticket earlier in this session and have its agent ID, send the task to
  it with `SendMessage` (load that tool with ToolSearch first if it's deferred): `Now: <YYYY-MM-DD HH:MM>`, then
  `Task: <task>`.
- Otherwise, or if that send is refused, spawn it with the Agent tool, `subagent_type: devlog:architect`, and this
  brief:

  ```
  Ticket: <KEY>
  Ticket file: <ticket dir>/ticket.md
  Log: <ticket dir>/log.md
  Spec dir: <ticket dir>/spec
  Code repo (read-only): <working directory>
  Scratch dir: <scratch dir>
  Now: <YYYY-MM-DD HH:MM>
  Task: <task>
  ```

  Its agent ID is this ticket's architect for the rest of the session. Don't write the ID anywhere.
- It may run in the background; wait to be notified that it has finished. Never answer in its place or predict its
  reply.
