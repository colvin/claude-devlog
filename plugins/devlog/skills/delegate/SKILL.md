---
name: delegate
description: Hand code work or an investigation to a devlog subagent. The implementer (devlog:implementer) makes code changes and runs lint and tests; the analyst (devlog:analyst) answers why, where, options or impact questions read-only. The brief is built from the ticket's files, quoting the spec sections and decisions that planned items cite, and saved in scratch. The skill then relays the agent's report, logs a delegated entry, checks off the items it verifiably finished, and passes spec conflicts to the user; the user's answer to the agent's question or spec conflict, or a follow-up question on the same investigation, goes back to that same agent. Use when the user runs /devlog:delegate, asks for code to be written or changed ("implement T16 and T17", "fix the retry loop", "add the migration"), or asks for an investigation or analysis ("find out why the import is slow", "compare the options for X", "what would changing Y affect"). Not for quick questions about the code, which are answered directly, or for design and spec work, which goes to devlog:design.
argument-hint: "[TICKET-KEY] [implement | analyze] <request | Tn …>"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(git diff:*), Read, Glob, Grep, Write, Edit, Agent, SendMessage
---

# Delegate

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches).

Arguments: `$ARGUMENTS`

You build the brief, hand the work to one subagent, and relay its result. Never change code in this session
yourself, not even to finish or fix what the agent left. Formats are in the workspace's `README.md`; read it before
your first write in a session.

## Ticket, agent and task

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   argument. Otherwise the whole input is the argument and the key is the session's current ticket, or else the
   output of `devlog.sh ticket`. From a plain request ("implement DL-1's T4"), take both from the wording.
2. **Paths.** The ticket directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. The scratch directory comes from
   the session context, or else `devlog.sh scratch`. The code repo is the working directory.
3. **Tracked?** If the user named the key and it has no `ticket.md`, say `<KEY> isn't tracked` and stop. With no
   key, or a key from the branch or session that isn't tracked, go on without a ticket: no ticket context in the
   brief, no item closing, nothing logged. Say so in one line: `No tracked ticket: no ticket context, nothing
   logged.` A request naming `T` IDs can't go on without a ticket: say so and stop.
4. **Agent.** A next word of `implement` means the implementer, `analyze` (or `analyse`) the analyst; the rest is the
   request. Otherwise infer it from the request: changing code (implement, fix, add, change, write, refactor,
   update) → implementer; investigating (investigate, explain, find out, why, where, compare, assess, what would …
   affect) → analyst. `T` IDs alone, with no verb → implementer. If it's still unclear, or asks for both, ask
   `Implement or analyze?` in one line and stop.
5. **Items.** Each `Tn` named (a range `T16–T18` names each one) must be an open item under `## Todo` in
   `ticket.md`; if one isn't (missing, or already checked off), say `T<n> isn't an open Todo item` and stop. Keep
   them in Todo order, except that an item comes after any named item it `needs`. For the analyst, named items are
   context for the question.

## The brief

Build it from the files, read now: `ticket.md`, and the spec files when there is design context. Never write it from
memory of the conversation or of earlier reads; the user edits these files by hand. Quote item lines and spec text
exactly, never paraphrased.

```
# Brief: <KEY> · <implement | analyze> · <YYYY-MM-DD HH:MM>

Task (the user's words): <the request, verbatim>
Items:
- T16 Add in-process profile cache (spec §Design > Caching; D5)
- T17 Invalidate the cache on profile import (spec §Design > Invalidation; D3; needs T16)
Ticket: <KEY> — <title>
Where I am: <from ## Where I am, 1–3 lines>
Code repo: <working directory>
Scratch dir: <scratch dir>
Constraints from the user: <their words>

## Design context
<see below>
```

- `Task` is what the user asked, verbatim (for bare `T` IDs, the IDs). `Items` lists each named item's line from
  `ticket.md` without the checkbox; omit it when none were named.
- `Constraints from the user`: implementer only, and only when the user gave some ("don't touch the API", "keep it
  in one file"); omit the line otherwise.
- Without a ticket: only `Task`, `Code repo`, `Scratch dir` and any constraints.
- `## Design context` only when the ticket has a `spec/` directory (below).

Save it with Write as `<scratch>/brief-<KEY>-<YYYYMMDD-HHMM>.md` (without a ticket, `brief-<YYYYMMDD-HHMM>.md`; if
the name is taken, add `-2`, `-3`, …).

### Design context

When `<ticket dir>/spec/` exists, start with `Spec dir: <ticket dir>/spec (read only) · status: <spec.md's status
line value, or draft when it has none>`. Then, for the refs in the named items' trailing parentheses, each once, in
the order they first appear, a label line and the quoted text below it in a fenced block (so its own headings don't
mix with the brief's):

- **`spec §A > B`**: find the heading `A` in spec.md, then `B` under it (heading text, ignoring case). Quote from
  that heading through the line before the next heading of the same or a higher level, subsections included, under
  the label `spec §A > B:`. Not found: write `spec §A > B: not in spec.md`, and tell the user that line too.
- **`Dn`**: quote its whole entry from decisions.md (its `## Dn` heading through the line before the next `##`
  heading) under the label `Dn:`. If its heading says `(superseded by Dm)`, follow the chain to the entry that isn't
  superseded and quote that one instead, under `Dm (current; supersedes Dn):`. Not found: `Dn: not in
  decisions.md`, and tell the user.
- **`needs Tn`**: a `Needs:` line per needed item: its line from `ticket.md`, with `open:` or `done:` in front.
- **`was Tn`**: a `Reworks:` line: the done item's line.

With a spec but no refs (a free-text request, or unplanned items), the `Spec dir:` line is followed by: `No spec
refs for this task: consult spec.md (the design as intended) and decisions.md (the current decisions) for what it
touches.`

## Spawn

Spawn one agent with the Agent tool, in the user's working tree (no isolation): `subagent_type: devlog:implementer`
or `devlog:analyst`, description `<KEY> implement T16, T17` (or `<KEY> analyze <a few words>`), prompt the brief's
full content, then a last line `Brief saved at <path>.` Agents mustn't depend on the file. Several items go to the
one implementer, in the brief's order.

It may run in the background: wait to be notified that it has finished. Never answer in its place, predict its
result, or start on the result before it arrives.

## Result

1. **Show** the agent's report verbatim (its report text, unchanged), with no rewording, summary or commentary of
   your own. Your own lines come after it, and only these: the spec-conflict line (step 4) for an implementer
   report that has a `Spec conflicts:` block, and the acknowledgements (step 3). Don't add your reading of the
   result, conflicts you spot yourself, or what the user might do next.
2. **Log**, only with a tracked ticket: append to `log.md`, using the time the agent finished.

   ```
   ## 2026-11-23 14:05 — delegated
   implementer: T16, T17 · brief: <brief path>
   T16 done: <its one line>
   T17 partial: <its one line>
   spec conflicts: T17 (spec §Design > Caching; D5)
   lint: pass; tests: pass (14)
   files: src/cache/profile.ts, src/import/run.ts
   ```

   For a free-text task, `implementer: <the task in a few words>` and one `task <outcome>: <its line>` line. Omit
   `spec conflicts:` when there were none. For the analyst:

   ```
   ## 2026-11-23 14:05 — delegated
   analyst: <the question in a few words> · brief: <brief path>
   <the answer in one or two lines>
   open: <what it couldn't determine, in a few words>
   ```

   omitting `open:` when nothing was left open. A resumed round (see [Follow-ups](#follow-ups)) appends its own
   entry, marked on the first line: `implementer, resumed: T17 · brief: <the same brief path>` or `analyst, resumed:
   <the follow-up in a few words> · brief: <the same brief path>`.
3. **Closing items** (implementer, named items only), following the output style's rule for closing on your own
   judgement. The report is evidence, not proof.
   - **done**: before checking the item off, check the actual result: read the changed files where the item's work
     is (read-only `git diff -- <those files>` when you need to see what changed), and confirm the change is there
     and does what the item says, as its quoted spec text describes. Lint or test failures it caused mean it isn't
     clearly done. Clearly done: check it off, keeping its text and refs exactly, and acknowledge with why: `→ T16 ✓
     (cache in src/cache/profile.ts:12; tests pass)`. Not sure: leave it open and ask the user to confirm.
   - **partial**: it stays open. Only when part of its work is now in the code, append ` · partial <YYYY-MM-DD>:
     <what's left, a few words>` after its text and refs.
   - **failed** or **skipped**: it stays open, unchanged; the log has the reason.
   - A free-text task closes an open item only if one plainly matches it and is clearly done, checked the same way.
     The analyst's answers close nothing.
4. **Spec conflicts** in the report are the user's to settle; never resolve one yourself, pick an option, or make
   one an item. After the report, one line: `Spec conflicts are yours to settle: keep the code's way (recorded as a
   divergence through /devlog:design) or follow the spec (the same implementer continues with that instruction).`
   When the user answers:
   - **Keep the code's way** (or another design they state): a decision on the spec. Follow "When the user decides"
     in the `devlog:design` skill, which has the architect record the divergence, vet it and run the re-plan check.
     Then send the implementer the outcome so it can finish the part it left undone (see
     [Follow-ups](#follow-ups)).
   - **Follow the spec**: send the user's answer to the same implementer (see [Follow-ups](#follow-ups)).
5. **No sync.** The log entry and item changes go up with the next workspace sync.

## Follow-ups

A follow-up on the same task goes back to the agent that did it, so it keeps its context. Keep each agent's ID (from
the Agent result) for the rest of the session, in the conversation only: never write it to a file, the brief or the
log. It's only valid in this session, the same as the architect's.

- **Implementer.** After a report with a task `skipped` or `partial`, a `Spec conflicts:` block, or a question under
  `Notes:`, the user's answer on that task resumes the same implementer. Send it with `SendMessage` (load that tool
  with ToolSearch first if it's deferred):
  - **Follow the spec, or an answer** ("follow the spec, add the lookup", "use option b", an answer to its
    question): the user's words verbatim, then the line `Continue the task with this answer. Same rules and report
    format.`
  - **Keep the code's way** on a spec conflict: only after the divergence is recorded (Result step 4), the outcome,
    e.g. `The user kept <X>; recorded as D7: <decision line>. Continue under that.`
- **Analyst.** A follow-up question on the same investigation, right after its report ("dig into the second point",
  "what about X?"), goes to the same analyst the same way: the user's words verbatim, then `Continue the
  investigation with this follow-up. Same rules and report format.` No new brief.
- **Then** wait to be notified that it has finished, and handle its report exactly like a first one
  ([Result](#result)): show it, log it (marked `resumed`), close items after checking, relay spec conflicts.
- **Fallback.** If the send is refused or there's no ID (a new session, `/clear`, or compaction lost it), spawn a
  fresh agent as in [Spawn](#spawn). Its prompt is the saved brief, re-read from the file, then a section
  `## Earlier attempt` with the previous report verbatim, then `## The user's answer` with their words (or the
  recorded outcome), then `Brief saved at <path>.` Say so in one line: `The earlier <implementer | analyst> is gone;
  started a fresh one with the brief and its last report.` Log it as a normal `delegated` entry with the same brief
  path.
- **New tasks.** Other items, a different request or a new topic is a new delegation: a fresh agent and a new brief.
  Only follow-ups on the same task resume.
