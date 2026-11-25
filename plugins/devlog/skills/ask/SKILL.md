---
name: ask
description: Ask devlog's architect agent a question about a ticket's design. It answers from the ticket's spec (tickets/<KEY>/spec/), its recorded decisions and the code, and logs the question and answer in the spec's qa.md. Use when the user runs /devlog:ask, or asks what a ticket's spec or design says or decided about something.
argument-hint: "[TICKET-KEY] <question>"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Agent, SendMessage
---

# Ask the architect

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches).

Arguments: `$ARGUMENTS`

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   question. Otherwise the whole input is the question and the key is the session's current ticket, or else the
   output of `devlog.sh ticket`. From a plain request ("what does DL-1's spec say about retries?"), take both from
   the wording. No key: ask which ticket and stop. No question: ask for it and stop.
2. **Paths.** The ticket directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. If it has no `ticket.md`, say
   `<KEY> isn't tracked` and stop. If it has no `spec/` directory, say `<KEY> has no spec yet` and stop. The scratch
   directory comes from the session context, or else `devlog.sh scratch`. The code repo is the working directory.
3. **Ask.** Send the architect `Question from the user, verbatim: <question>` (see Reaching the architect) and wait
   for its reply. It answers and appends the entry to `spec/qa.md` itself.
4. **Show** its answer verbatim (its report text): the answer, its `Refs:` line, and `open` if the spec doesn't
   settle it. Don't reword or summarise it, and add no commentary or answer of your own.

Don't turn an `open` answer or its options into ticket items or log entries; the user captures explicitly if they
want one. If the user then decides an open point, or keeps an unrecorded divergence the answer points out ("keep what
the code does, because …"), that's a decision: follow "When the user decides" in the `devlog:design` skill. The ask
itself never records a divergence.

If the user says to delete the entry the question wrote (asked by mistake, a wrong ID in it: "delete that qa
entry"), or another spec entry, follow "Deleting an entry" in the `devlog:design` skill. Never delete one otherwise.

## Reaching the architect

One architect per ticket per session, reused, shared with `/devlog:design`:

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
