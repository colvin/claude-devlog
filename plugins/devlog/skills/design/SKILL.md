---
name: design
description: Work on a ticket's design spec (tickets/<KEY>/spec/) through devlog's architect agent. Seed the spec from an existing architecture or design document, ask for proposed spec changes or options on a design question, apply the user's decision, sync the spec with the code (record divergences and vet them), mark the spec accepted, turn it into an implementation plan (the ticket's planned Todo items) and keep those items in step with later design changes, delete a mistaken spec entry (a decision, finding or qa entry) on the user's explicit word, or show the spec's outline. Use when the user runs /devlog:design, or asks to start, change or review a ticket's design or spec, to bring a design document into it, to sync or reconcile the spec with the code, to accept the spec, to plan the implementation from it, or to delete a spec entry.
argument-hint: "[TICKET-KEY] [path | sync [section or topic] | accept | plan | delete <entry> | request]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Agent, SendMessage, AskUserQuestion
---

# Design spec

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches).

Arguments: `$ARGUMENTS`

The architect (`devlog:architect`) owns `tickets/<KEY>/spec/`. It proposes; the user decides. You relay between
them. Never edit `spec/` yourself, not even a typo; send the change to the architect. You write the ticket's
`log.md`, and its planned Todo items in `ticket.md`, only as the user accepts them (see [plan](#plan) and
[The re-plan check](#the-re-plan-check)); the architect never writes `ticket.md`. Formats, including planned items,
are in the workspace's `README.md`; read it before your first write in a session.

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
   - `accept`: **accept**. So is the user accepting the spec as a whole in plain words ("the spec is good, accept
     it"); accepting a proposal or a sync item is a decision, not this.
   - `plan`: **plan**. So is a plain request to turn the spec into tasks or plan the implementation from it.
   - `delete` followed by what to delete: **delete**. So is the user's plain word to delete a `D` entry, a `V`
     finding or a qa entry ("delete D7", "delete that qa entry, wrong idea number"); see [Deleting an
     entry](#deleting-an-entry).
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
| accept | `The user accepted the spec. Set its status to accepted.` | See [Accepting the spec](#accepting-the-spec). |
| plan | `Plan: propose the implementation plan from the spec and its decisions. Write nothing.` | See [plan](#plan); check the spec's status first. |
| delete | `The user asked to delete, verbatim: <their words>. Delete it, or report what refers to it and write nothing.` | See [Deleting an entry](#deleting-an-entry). |

Show the architect's reply verbatim (its report text), without rewording, summarising, or adding commentary or
options of your own. After it, add only your own lines: the log entry you wrote and the sync lines verbatim, and the
dialog when a plan or re-plan proposal needs one.

## When the user decides

This applies whenever the user responds to an architect proposal with a decision, now or later in the session, in
plain words ("go with B", "yes, but keep the cache per account").

It also applies when the user states a design decision on a ticket with a spec without being asked, including a
divergence ("I went with an in-process cache instead of Redis, because …"). The architect records a divergence as
one and vets it.

1. Send it to the same architect: `The user decided, verbatim: <their words>. Apply the agreed edits, record the
   decision, then do the re-plan check.` If you no longer have that architect, spawn a fresh one and include the
   proposal being decided on.
2. If it replies with a question, relay it; nothing has been written yet.
3. Append to `log.md`, using the time of the decision:
   - decision: `## <YYYY-MM-DD HH:MM> — decision`, then one line per new `D` entry,
     `D4 <title>: <the decision in a few words> (spec/decisions.md)`. For a divergence, write `(divergence,
     spec/decisions.md)` and end with its vet: `; vet: V2, V3 (spec/vetting.md)` or `; vet: nothing found`.
   - merge: a `spec` entry (below) listing the `D` IDs it wrote, if any
   Editorial changes with no `D` entry get a one-line `spec` entry instead.
4. After a merge only, run `devlog.sh sync "<KEY>: spec"`. Besides that, only seeding and an accepted plan in plan
   mode run it (sync mode compares the spec with the code; it is not a workspace sync): decisions, acceptance, sync
   answers, re-plans and finding updates are committed by the next workspace sync (ticket, park, checkpoint, import,
   review or `/devlog:sync`).
5. Show the architect's reply verbatim (what it wrote and the IDs), then the sync lines verbatim if any.
6. The reply ends with the architect's re-plan check when the ticket has planned items: follow [The re-plan
   check](#the-re-plan-check).

Mark nothing decided that the user hasn't decided. Don't turn the architect's proposals, options, open points or
findings into ticket items; the user captures explicitly if they want one. The one exception is a plan or re-plan
proposal, and only once the user accepts it in its dialog.

## When the user answers a sync

The user answers the sync report per numbered item, in plain words ("1 accept, reason: one instance for now; 2
reject").

1. Send it to the same architect: `The user answered the sync, verbatim: <their words>. Apply what they accepted,
   vet each accepted divergence, record the findings, then do the re-plan check.` If you no longer have that
   architect, spawn a fresh one and include the sync report being answered.
2. If it replies with a question, relay it.
3. If it wrote `D` entries, append one `decision` entry as above, with the first line `from sync[: <scope>]`. A sync
   that ends with nothing accepted gets no log entry; neither does the report itself.
4. Show the architect's reply verbatim, then follow [The re-plan check](#the-re-plan-check) if it ends with one.

## When the user settles findings

When the user resolves or dismisses findings in plain words ("V2 dismissed, intentional", "V1 resolved by D6"), send
the same architect `The user's word on findings, verbatim: <their words>. Update their status.` Show its reply
verbatim. If it wrote a `D` entry, log a `decision` entry as above and follow [The re-plan
check](#the-re-plan-check); a status change alone gets no log entry.

## Deleting an entry

Only on the user's explicit word naming the entry; never on your own, and never to tidy up. A request to remove
spec.md text is a request, not this. No `spec/`: say `<KEY> has no spec yet` and stop.

1. Send the delete task (above) to the same architect, or a fresh one. If it asks which entry, relay that; nothing
   has been written.
2. If its reply is `Not deleted (nothing written): …` (something refers to the entry), show it verbatim and stop.
   The user's answer ("delete anyway", or how to change the references) goes to the same architect: `The user's
   answer on the delete, verbatim: <their words>.` Then continue from step 3 with its reply.
3. When it replies `Deleted: …`, append to `log.md` one entry, using the time of the request: `## <YYYY-MM-DD HH:MM>
   — note`, then one line per deleted entry, `deleted D7 (spec/decisions.md): <its title>`, `deleted V2
   (spec/vetting.md): <its title>`, `deleted qa 2026-11-25 16:40 (spec/qa.md): <the user's reason, else the
   question cut to a few words>`. This keeps the deleted IDs from being reused. Leave earlier `log.md` entries that
   name it as they are, unless the user says to delete them too.
4. Show the architect's reply verbatim. No sync (the next workspace sync commits it), no re-plan check, unless the
   user's answer also changed spec.md or decided something: then that part is a decision as in [When the user
   decides](#when-the-user-decides).

## Accepting the spec

spec.md's `status:` line is `draft` or `accepted YYYY-MM-DD`; a spec without one is a draft. Only the user accepts
it: with `/devlog:design accept`, in plain words, or through the dialog in [plan](#plan). No spec: say `<KEY> has no
spec yet` and stop.

1. Send the architect `The user accepted the spec. Set its status to accepted.` If it replies that the spec was
   already accepted, show that and stop; nothing is logged.
2. Append to `log.md`: `## <YYYY-MM-DD HH:MM> — decision`, then `spec accepted (spec/spec.md status: accepted
   <date>)`. No `D` entry and no sync.
3. Show its reply verbatim.

Later design changes leave the status as it is; they get the re-plan check instead.

## plan

1. No `spec/spec.md`: say `<KEY> has no spec yet` and stop.
2. **Draft spec.** Read spec.md's `status:` line. If it isn't `accepted …`, say `<KEY>'s spec is a draft.` and ask
   with the AskUserQuestion tool (load it with ToolSearch first if it's deferred): question `Mark the spec accepted
   and plan from it?`, header `Spec`, options **Accept and plan** (`Mark spec.md accepted today, then propose the
   plan`) and **Cancel** (`Leave it a draft; plan nothing`). Accept and plan: do [Accepting the
   spec](#accepting-the-spec) steps 1 and 2, then go on. Cancel, or the dialog closed: stop. Other: a question,
   answer it and ask again; anything else, read it as plain words.
3. Send the architect the plan task and wait. Its reply is a `Plan (nothing written):` proposal, or, when the ticket
   already has planned items, a `Re-plan (nothing written): whole spec` proposal of changes to them.
4. **Presentation**: show the reply verbatim as normal reply text, never inside the dialog. A one-line `Re-plan …: no
   planned item affected` is shown alone: stop there.
5. **Dialog**, right after, with AskUserQuestion. One question, single choice, no preview fields: question `Add these
   <n> tasks to <KEY>'s Todo?` (a re-plan: `Apply these <n> changes to <KEY>'s Todo?`), header `Plan`, options
   **Accept all** (`Append tasks 1–<n> as T<a>–T<b>`, with the next free T IDs; a re-plan: `Apply changes 1–<n>`) and
   **Cancel** (`Change nothing`). The tool's own free-text choice (Other) is where the user edits in plain words.
6. **The answer**:
   - **Accept all**: apply it (below).
   - **Cancel**, or the dialog closed: write nothing, log nothing, say `→ nothing planned`.
   - **Other**, a question: answer it (from the proposal, the spec and the code; a question about the design goes to
     the architect as a question), then show the dialog again, not the proposal.
   - **Other**, edits ("drop 3, merge 4 and 5, add a task for X, reword 2: …"): when they are mechanical (drop,
     merge, reorder, reword, a task the user words), apply them to the proposal yourself; when they need design
     judgement (split a task by design, "add whatever X needs", plan another section), send the architect `Plan
     revision, the user's words verbatim: <their words>. Write nothing.` Then present the revised list (numbered
     tasks and refs only, no preamble) and show the dialog again.
   - Unclear: ask, and write nothing until it's clear.

**Applying a plan.** Re-read `ticket.md`. Append each task to the end of `## Todo`, in order, with the next free T
IDs: `- [ ] T16 Add in-process profile cache (spec §Design > Caching; D5)`, the task's text and its refs exactly as
proposed (as edited), with `needs <k>` turned into the T ID task `<k>` got (`needs T16`). No `_(inferred)_`. The
`Already in the code`, `Differs from the spec` and `Not planned` lines become nothing. Then:

1. Append to `log.md`: `## <YYYY-MM-DD HH:MM> — plan`, then `from spec/spec.md (accepted <date>): T16–T21`, then
   one line per new item as written (`T16 Add in-process profile cache (spec §Design > Caching; D5)`).
2. Run `devlog.sh sync "<KEY>: plan"`.
3. Show one line, `→ T16–T21 planned`, then the sync lines verbatim.

A re-plan accepted in plan mode is applied as in [The re-plan check](#the-re-plan-check), logged as a `plan` entry
(first line `whole spec`) and synced the same way.

## The re-plan check

Every design change is recorded first, exactly as above. When the ticket has planned items, the architect's reply
then ends with a re-plan check: the task changes the design change calls for (refine, replace, drop, add), so the
planned items keep matching the design. It runs after decisions (including divergences, editorial edits and applied
merges), accepted sync answers, and findings words that decide a design change; the review skill's divergence route
comes through "When the user decides", so it gets it too. Never skip it, and never apply its changes without the
user's accept.

- `Re-plan after …: no planned item affected.` is the whole of it: show that line (as part of the reply) and nothing
  more. No re-plan block at all (the ticket has no planned items): nothing to do.
- Otherwise the reply's `Re-plan (nothing written):` block is the presentation, shown verbatim as reply text. Then
  the dialog, with AskUserQuestion as in [plan](#plan): question `Apply these <n> changes to <KEY>'s planned items?`,
  header `Re-plan`, options **Accept** (`Apply changes 1–<n> to Todo`) and **Skip** (`Leave the items as they are`).
  Other: questions and edits as in plan step 6, with the revision sent as `Plan revision, …` too. Skip, or the dialog
  closed: change nothing, log nothing, say `→ planned items unchanged`.

**Applying re-plan changes.** Re-read `ticket.md`. Each change names an item by T ID; `<ref>` below is the `D` ID the
change came from (or, with none, the spec section: `spec §Design > Caching`):

| Change | In `## Todo` |
|---|---|
| refine Tn | Rewrite Tn's text and refs in place to the proposed ones; same ID, still open. |
| replace Tn | Add the new task right after Tn with the next free T ID (Tm), and close Tn: `- [x] Tn <its text and refs> → superseded by Tm (<ref>)`. |
| drop Tn | Close Tn: `- [x] Tn <its text and refs> → dropped (<ref>)`. Never delete it. |
| add | A new open item with the next free T ID, after the item its `after …` names, else at the end of `## Todo`. |

- A done item is never reopened, reworded or closed again; rework of done work is an `add` with `was Tn` in its refs.
  If an item a change names was closed or changed since the proposal, leave it, skip that change and say so in one
  line.
- Unplanned items (no refs) are never touched.
- Log the changes in one line, `plan: refine T17 · replace T16 → T21 · drop T18 · add T22 (was T14), T23`: append it
  to the entry you logged for the design change (`decision`, or `spec` for editorial edits and merges) while that is
  still the last entry in `log.md`, else (and for a re-plan from plan mode) as a `plan` entry of its own.
- Show one line: `→ T17 refined · T16 → T21 · T18 dropped · T22, T23 added`.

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
