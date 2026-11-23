---
name: design
description: Work on a ticket's design spec (tickets/<KEY>/spec/) through devlog's architect agent. Seed the spec from an existing architecture or design document, ask for proposed spec changes or options on a design question, apply the user's decision, sync the spec with the code (record divergences and vet them), or show the spec's outline. Use when the user runs /devlog:design, or asks to start, change or review a ticket's design or spec, to bring a design document into it, or to sync or reconcile the spec with the code.
argument-hint: "[TICKET-KEY] [path | sync [section or topic] | request]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Agent, SendMessage
---

# Design spec

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches).

Arguments: `$ARGUMENTS`

The architect (`devlog:architect`) owns `tickets/<KEY>/spec/`. It proposes; the user decides. You relay between
them. Never edit `spec/` yourself, not even a typo; send the change to the architect. You write only the ticket's
`log.md`.

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   argument. Otherwise the whole input is the argument and the key is the session's current ticket, or else the
   output of `devlog.sh ticket`. From a plain request ("seed DL-1's spec from ~/docs/arch.md"), take both from the
   wording. No key: ask which ticket and stop.
2. **Paths.** The ticket directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. If it has no `ticket.md`, say
   `<KEY> isn't tracked` and stop. The spec directory is `<ticket dir>/spec`. The scratch directory comes from the
   session context, or else `devlog.sh scratch`. The code repo is the working directory.
3. **Mode**, from the argument:
   - empty: **outline**
   - `sync`, optionally followed by a section or topic (the scope): **sync**. A plain request to sync or reconcile
     the spec with the code is sync too, with any scope it names.
   - a single word that is a path (starts with `/`, `~` or `.`, or names an existing file): **seed** if
     `spec/spec.md` doesn't exist, else **merge**. Expand a leading `~`. If the file can't be read, say so and stop.
   - anything else: **request**
4. Send the mode's task to the architect (see [Reaching the architect](#reaching-the-architect)) and wait for its
   reply.

| Mode | Task to send | Then |
|---|---|---|
| outline | `Outline the spec. Change nothing.` | Show its reply. If there's no spec, say so in one line. |
| seed | `Seed the spec from <absolute path>.` | Log and sync (below), then show its reply and the sync lines. |
| merge | `Propose how to merge <absolute path> into the existing spec. Write nothing.` | Show the proposal and stop; the user decides. |
| request | `Design request from the user, verbatim: <request>. Propose spec changes and/or options. Write nothing.` | Show the proposal and stop; the user decides. |
| sync | `Sync the spec with the code[, limited to: <scope>]. Write nothing.` | Show the report and stop; the user answers per item. |

Show the architect's reply verbatim (its report text), without rewording, summarising, or adding commentary or
options of your own. After it, add only your own lines: the log entry you wrote and the sync lines verbatim.

## When the user decides

This applies whenever the user responds to an architect proposal with a decision, now or later in the session, in
plain words ("go with B", "yes, but keep the cache per account").

It also applies when the user states a design decision on a ticket with a spec without being asked, including a
divergence ("I went with an in-process cache instead of Redis, because …"). The architect records a divergence as
one and vets it.

1. Send it to the same architect: `The user decided, verbatim: <their words>. Apply the agreed edits and record the
   decision.` If you no longer have that architect, spawn a fresh one and include the proposal being decided on.
2. If it replies with a question, relay it; nothing has been written yet.
3. Append to `log.md`, using the time of the decision:
   - decision: `## <YYYY-MM-DD HH:MM> — decision`, then one line per new `D` entry,
     `D4 <title>: <the decision in a few words> (spec/decisions.md)`. For a divergence, write `(divergence,
     spec/decisions.md)` and end with its vet: `; vet: V2, V3 (spec/vetting.md)` or `; vet: nothing found`.
   - merge: a `spec` entry (below) listing the `D` IDs it wrote, if any
   Editorial changes with no `D` entry get a one-line `spec` entry instead.
4. After a merge only, run `devlog.sh sync "<KEY>: spec"`. Nothing else in this skill runs it (sync mode compares
   the spec with the code; it is not a workspace sync): decisions, sync answers and finding updates are committed by
   the next workspace sync (ticket, park, checkpoint, import, review or `/devlog:sync`).
5. Show the architect's reply verbatim (what it wrote and the IDs), then the sync lines verbatim if any.

Mark nothing decided that the user hasn't decided. Don't turn the architect's proposals, options, open points or
findings into ticket items; the user captures explicitly if they want one.

## When the user answers a sync

The user answers the sync report per numbered item, in plain words ("1 accept, reason: one instance for now; 2
reject").

1. Send it to the same architect: `The user answered the sync, verbatim: <their words>. Apply what they accepted,
   vet each accepted divergence, and record the findings.` If you no longer have that architect, spawn a fresh one
   and include the sync report being answered.
2. If it replies with a question, relay it.
3. If it wrote `D` entries, append one `decision` entry as above, with the first line `from sync[: <scope>]`. A sync
   that ends with nothing accepted gets no log entry; neither does the report itself.
4. Show the architect's reply verbatim.

## When the user settles findings

When the user resolves or dismisses findings in plain words ("V2 dismissed, intentional", "V1 resolved by D6"), send
the same architect `The user's word on findings, verbatim: <their words>. Update their status.` Show its reply
verbatim. If it wrote a `D` entry, log a `decision` entry as above; a status change alone gets no log entry.

## Logging a seed or merge

Append to `log.md`: `## <YYYY-MM-DD HH:MM> — spec`, then `source: <path>` (absolute, `~/…` when under the home
directory), `seeded spec/spec.md` or `merged into spec/spec.md`, and the `D` IDs taken from the source. Then run
`devlog.sh sync "<KEY>: spec"`.

## Reaching the architect

One architect per ticket per session, reused:

- If you spawned `devlog:architect` for this ticket earlier in this session and have its agent ID, send the task to
  it with `SendMessage` (load that tool with ToolSearch first if it's deferred): `Now: <YYYY-MM-DD HH:MM>`, then
  `Task: <task>`.
- Otherwise, or if that send is refused (the agent was stopped, or the conversation was cleared), spawn it with the
  Agent tool, `subagent_type: devlog:architect`, and this brief:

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

  It rebuilds what it knows from those files. The result gives its agent ID: that is this ticket's architect for
  the rest of the session. Another ticket gets its own. Don't write the ID anywhere; it's only valid in this session.
- It may run in the background; wait to be notified that it has finished. Never answer in its place or predict its
  reply.
