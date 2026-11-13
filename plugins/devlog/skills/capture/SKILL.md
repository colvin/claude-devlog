---
name: capture
description: Record a todo, question, follow-up or idea on the current ticket (or the inbox). Use when the user runs /devlog:capture. In the devlog assistant output style, captures from conversation are handled without this skill.
argument-hint: "<todo|q|fu|idea> <text>"
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit
---

# Capture an item

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted). Formats and item IDs
are defined in the devlog directory's `README.md`; read it if you haven't this session.

Input: `$ARGUMENTS`

1. Type from the first word: `todo`/`t` → Todo (T), `q`/`question` → Questions (Q), `fu`/`followup`/`follow-up` →
   Follow-ups (F), `idea`/`i` → Ideas (I). If the first word isn't a type, infer it from the text; if that's
   ambiguous, use Todo.
2. Target: the session's current ticket, or `devlog.sh ticket`; if there is none, `inbox.md` with an `N` ID.
3. Next ID: one more than the highest existing ID of that prefix in the file, including closed items.
4. Append the item at the end of its section. For a question naming a person ("ask Dana…"), add `(ask: Dana)`.
5. Reply with one line: `→ <ID>` (or `→ inbox <ID>`).
