---
name: capture
description: Record a todo, question, follow-up or idea on the current ticket, a named ticket, or the inbox. Use when the user runs /devlog:capture. In the devlog assistant output style, captures from conversation are handled without this skill.
argument-hint: "[TICKET-KEY] <todo|q|fu|idea> <text>"
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit
---

# Capture an item

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted). Formats and item IDs
are defined in each workspace's `README.md`; read one if you haven't this session.

Input: `$ARGUMENTS`

1. If the first word looks like a ticket key (`LETTERS-NUMBER`, any case), that ticket is the target; drop it and
   read the rest. Its directory is `devlog.sh dir --key <KEY>`/`tickets/<KEY>`. If the ticket isn't tracked yet (no
   `ticket.md` there), say so and stop.
2. Type from the (next) first word: `todo`/`t` → Todo (T), `q`/`question` → Questions (Q), `fu`/`followup`/`follow-up` →
   Follow-ups (F), `idea`/`i` → Ideas (I). If the first word isn't a type, infer it from the text; if that's
   ambiguous, use Todo.
3. Target, unless step 1 named one: the session's current ticket, or `devlog.sh ticket` (directory from
   `devlog.sh dir --key <KEY>`); if there is none, the inbox of the code repo's workspace,
   `devlog.sh dir --path .`/`inbox.md`, with an `N` ID.
4. Next ID: one more than the highest existing ID of that prefix in the file, including closed items.
5. Append the item at the end of its section. For a question naming a person ("ask Dana…"), add `(ask: Dana)`.
6. Reply with one line: `→ <ID>`, `→ <KEY> <ID>` for a named ticket, or `→ inbox <ID>`.
