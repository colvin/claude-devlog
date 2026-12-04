---
name: review
description: Track code review findings for a ticket as one checklist per review under tickets/<KEY>/reviews/. Run a review (Claude Code's code-review skill, plus a spec check by the ticket's architect when it has a spec, which also dismisses code-review findings a recorded decision clearly settles) or import one (a GitHub PR's review comments, a file, pasted text); step through the findings one at a time and decide each (queue for fix, won't fix, defer to a follow-up, dismiss); implement the queued batch through devlog's implementer agent on the user's word; close a whole review once it's dealt with, so its rollup line leaves the status views. Use when the user runs /devlog:review, asks to review a ticket's changes, import a review or PR comments, go through review findings or implement the review batch, close or reopen a review (R1), or gives a decision on a finding by its ID (R1.3).
argument-hint: "[TICKET-KEY] [run [target] [level] | import <PR | path | text> | next [Rn] | status [Rn] | implement [Rn] | close [Rn] [reason] | reopen Rn | Rn.m <decision>]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(git diff:*), Bash(gh pr view:*), Bash(gh pr diff:*), Bash(gh api --method GET:*), Read, Glob, Grep, Edit, Write, Skill, Agent, SendMessage, AskUserQuestion
---

# Reviews

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats are defined in each workspace's `README.md` (section "Reviews"); read one before your first
write in a session.

Arguments: `$ARGUMENTS`

You keep the checklist; the user decides every finding. Never fix a finding yourself, not even a one-character
change: queued findings wait in the batch until the user says to implement it, and then only the implementer agent
changes code. Findings are not ticket items; only a deferred one becomes a follow-up.

## Key and mode

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   argument. Otherwise the whole input is the argument and the key is the session's current ticket, or else the
   output of `devlog.sh ticket`. From a plain request ("review DL-1's PR 42"), take both from the wording. No key: ask
   which ticket and stop.
2. **Paths.** The ticket directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. If it has no `ticket.md`, say
   `<KEY> isn't tracked` and stop. Reviews are in `<ticket dir>/reviews/`. The scratch directory comes from the
   session context, or else `devlog.sh scratch`. The code repo is the working directory. Use absolute paths for
   workspace files and never `cd` away from the code repo; edit `ticket.md` and review files with Edit and Write.
3. **Mode**, from the first word of the argument: `run`, `import`, `next`, `status`, `implement`, `close`; `reopen`
   followed by a review ID (`R1`, no finding number) is **reopen** in [close](#close); a finding ID (`R1.3`)
   followed by a decision is a **decision**; empty is **next**. Plain words map the same way ("go through the
   review" → next, "implement the batch" → implement, "R1 is done, close it" → close, "R1.3 won't fix,
   intentional" → decision).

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
  `import (<PR #42 by @reviewer | path | pasted text>)`. `target:` is what was reviewed, in a few words.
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
- `status:` is one line, and the only line that changes after writing (besides the Batch block):

| Status | Meaning |
|---|---|
| `open` | undecided; `open: skipped by batch <time>: <reason>` after a batch skipped it |
| `queued` / `queued: <instructions>` | in the batch; a failed attempt appends ` · attempt <time> failed: <reason>` |
| `implemented (unverified) <time>: <note> · lint <result> · tests <result>` | the batch agent changed it; not checked by the user |
| `fixed` / `fixed: <note>` | the user said so |
| `won't fix: <reason>` | real, but staying as it is |
| `deferred → F4` | promoted to follow-up F4 in `ticket.md` |
| `dismissed: <reason>` | not a real issue |
| `dismissed by architect: settled by D4 — <reason>` | a current decision explicitly settles it ([run](#run) step 5); not stepped through, and the user can reopen it |

A reason the user didn't give is written `no reason given`. `dismissed by architect` is the only status set
neither on the user's word nor from a batch report; it is always written as the architect's, never as `dismissed:`.

**Rollup line** in `ticket.md` under `## Reviews`, one per review, rewritten on every change to the review:

```
- R1 code-review of current diff (2026-11-23): 9 findings · 3 open · 2 queued · 1 implemented · 2 fixed · 1 won't fix → reviews/R1-2026-11-23-diff.md
```

Kind is `code-review` (with the spec checked too: `code-review + spec`) or `import`. Counts in this order: findings,
open, queued, implemented, fixed, won't fix, deferred, dismissed, dismissed by architect (`2 dismissed by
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
6. **Write** the review file (Batch `queued: none`), add the rollup line under `## Reviews` in `ticket.md`, append to
   `log.md` `## <YYYY-MM-DD HH:MM> — review`, then `R<n> code-review (<level>) of <target>: <N> findings (<k> from
   the spec check; <d> dismissed by architect: <IDs>) → reviews/<file>` (omit a zero part, and the parentheses when
   both are), and run `devlog.sh sync "<KEY>: review R<n>"`.
7. **Show**: the rollup line, one line per finding (`R1.2 · important · src/x.ts:41 · <title>`, with ` · dismissed by
   architect (D4)` added on those), then, when any were, one line `Dismissed by architect: <d> (R1.3 by D4, R1.6 by
   D2) — not stepped through; "reopen R1.3" to decide one yourself.`, any `Not applied:` lines, the sync lines, then
   the first open finding as in [next](#next).

## import

`import <source>`. The source is read-only: never edit, move or delete it, and never write anything to GitHub.

- **A PR**: a number, `#42`, or a GitHub pull request URL. Read it with read-only `gh` only: `gh pr view <n> --json
  number,title,url,author,reviews,comments`, and inline comments with `gh api --method GET
  repos/{owner}/{repo}/pulls/<n>/comments --paginate` (always this exact form). Each inline thread is one finding
  (`where:` its path and `line`, or `original_line` with `(outdated)` added); replies in the thread are folded into
  its `problem:` as `reply @who: …`. A review body or PR comment raising an issue is a finding with `where: PR`. Skip
  approvals with no text, pure acknowledgements ("thanks", "done"), and bot comments that raise no issue. `by:` the
  reviewer; `severity:` only if the comment labels itself (`nit:`, `blocking:`). Never reply, resolve, approve or
  post.
- **A file** (starts with `/`, `~` or `.`, or names an existing file): saved `/code-review` output is captured as in
  run step 3; anything else (a reviewer's notes, a doc), each distinct issue is a finding, in its own words.
- **Otherwise**, the rest of the argument (or the text the user pasted with the request) is pasted text, read like
  a file.

Then as run steps 6 and 7, with `source: import (…)`, kind `import` in the rollup line (`- R2 import of PR #42
(2026-11-24): …`), and the log line `R<n> import of <source>: <N> findings → reviews/<file>`. No spec check on
import, and no vetting against the decisions: every imported finding starts `open`. Anything you couldn't tell was a
finding or not: list it after the findings as **Not captured**, a few words each.

## next

Step through the open findings of the current review (or the one named), lowest-numbered first: present one, ask
with a dialog, apply the answer, then the next. Findings `dismissed by architect` aren't open, so they're never
stepped through unless the user reopens one.

**For every finding**, run `devlog.sh review-next <KEY>` (add `Rn` when the user named a review) and follow the
protocol card that comes with it, however earlier replies went. It prints the review file's path, the `header:` line
(ID, severity, source, `where:`, position `3 of 9; 4 open`), the finding as written and the `batch line:`; devlog's
PostToolUse hook adds the finding's protocol card to the context. When it prints `no open findings`, say so and show
its batch line and rollup line. devlog's PreToolUse hook refuses an `R<n>.<m>` dialog when no reply text presenting
that finding was written since the last `review-next`: write the presentation, then ask again.

Claude Code's general AskUserQuestion guidance doesn't apply here: the presentation stays on screen as reply text, so
the dialog holds only the short question, and the dialog is always shown, even though there's a recommendation. In
each reply, write the presentation first, then call AskUserQuestion; never the tool first, never one without the
other.

**1. Presentation**, as normal reply text, never inside the dialog. Before writing it, read the code at the location
and its callers (and, for a spec finding, the spec section and decision it cites), so the context and the
recommendation rest on the code, not on the finding's wording alone. In this order:

```
R1.3 · important · code-review · src/import/run.ts:48 (3 of 9; 4 open)

<synopsis>

<context>

Recommendation: queue: clamp the index to the list length. <why, briefly>

Batch R1: 2 queued (R1.2, R1.4) · 2 files · small · R1.2 and R1.4 both touch loadProfile()
```

- **Header** and **batch line** (last): as `review-next` printed them.
- **Synopsis**: one short paragraph saying what the problem is, in plain words, true to the source's claim. If you
  think the claim is wrong, say so in the recommendation; don't soften the synopsis.
- **Context**: just enough for the problem to make sense to someone who remembers nothing about it: what the code
  does there and why it matters (the failure scenario, who calls it, the spec reference for a spec finding, a queued
  finding it interacts with). Include everything relevant, concisely. Never lean on earlier output ("as above", a bare
  ID): restate what's needed. A few numbered code lines, read from the file, only when they really help. Keep the
  whole presentation readable in well under a screen; the user finds repeated screenfuls tiring.
- **Recommendation**: a suggested resolution and a brief justification. Usually a concrete fix (`queue: <fix>`, the
  fix as instructions for the batch agent, which may differ from the source's `fix:`), but `won't fix: <reason>`,
  `defer` or `dismiss: <reason>` when that's the honest call. On a spec finding it may be to keep the code and record
  the divergence (`keep the code: <reason>`). This is the one place you give an opinion on a finding, because the user
  asked for one here; nowhere else.

**2. Dialog**, in the same reply right after the presentation, with the AskUserQuestion tool (load it with
ToolSearch first if it's deferred). One question, single choice, no preview fields:

- question: short, not repeating the presentation: `R1.3: how do you want to resolve it?`; header `R1.3`
- option **Accept**, its description naming the recommendation in a few words (`Queue: clamp the index`, `Won't fix:
  intentional`, `Keep the code: record divergence`)
- option **Dismiss**, description `Not a real issue (reason optional, in notes)`

The tool's own free-text choice (Other) is where the user gives anything else.

**3. Applying the answer**:

- **Accept**: apply the recommendation exactly, as in [Decisions](#decisions): `queued: <the recommended fix>`,
  `won't fix: <the recommended reason>`, defer, or `dismissed: <the recommended reason>`. Keeping the code on a spec
  finding takes the divergence route in Decisions, with the recommendation's reason.
- **Dismiss**: `dismissed: <reason>` if the user gave one in notes, else `dismissed: no reason given`.
- **Other**: the user's words, read as a decision under [Decisions](#decisions) (queue with other instructions, won't
  fix with a reason, defer, a divergence). A question about this finding: answer it, then show this finding's
  dialog again without the presentation (the only dialog without one). A decision on another finding by ID: record
  it, then show this finding's dialog again. "Stop" (or the like): stop stepping and record nothing for this finding.
  Unclear: ask, and record nothing until it's clear.
- The user cancels or closes the dialog itself: stop stepping and record nothing for this finding.

After recording, acknowledge in one line as in Decisions, then run `review-next` again and give the next open finding
its full presentation and dialog, until none are left or the user stops.

## Decisions

The user decides a finding through the dialog `next` shows (Accept, Dismiss, or plain words in Other), in plain
words in the conversation after it was shown ("queue it", "won't fix, it's intentional"), or by ID at any time ("R1.3
won't fix, intentional", "queue R1.4: use the existing helper", `/devlog:review R1.4 queue`). A decision by ID outside
stepping is recorded directly, with no presentation or dialog. Without an ID, the decision is about the finding you
showed last. For each:

- **queue** (with optional instructions, kept in the user's words): `queued[: <instructions>]`.
- **won't fix** (reason): `won't fix: <reason>`.
- **defer**: append `- [ ] F<n> R1.3: <title> (<where>)` to `## Follow-ups` in `ticket.md` with the next F ID, and
  set `deferred → F<n>`.
- **dismiss** (reason): `dismissed: <reason>`.
- **fixed**, only on the user's explicit word for named findings ("R1.2 fixed", "R1.2 and R1.4 are fixed", "all
  implemented in R1 fixed"): `fixed[: <note>]`. A subagent's report never marks anything fixed.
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

Then update the Batch block (when the batch changed) and the rollup line. Acknowledge with one line, `→ R1.3 won't
fix`, `→ R1.4 queued`, `→ R1.3 deferred → F4`. If the decision was about the finding `next` just showed, run
`review-next` and present the next open finding as in [next](#next), with its full presentation and dialog. Decisions get no log entry (a delete gets its `note`) and no
sync. If a word doesn't clearly say which decision or which finding, ask; record nothing until it's clear.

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
   the brief doesn't repeat them. Wait to be notified that it has finished; never predict its result.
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

## status

Read-only. `status`: every rollup line under `## Reviews` not closed, then one line `Closed: R1, R3` when any are,
then the current review's batch line. `status Rn` (closed or not): that review's rollup line, its counts by source
and by severity, and its Batch block.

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
