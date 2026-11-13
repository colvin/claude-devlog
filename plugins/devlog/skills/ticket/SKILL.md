---
name: ticket
description: Start or resume tracking a ticket and show where the user left off. Use when the user runs /devlog:ticket, or asks to pick up, resume, or switch to a ticket.
argument-hint: "[TICKET-KEY]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Write
---

# Start or resume a ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats and item IDs are defined in the devlog directory's `README.md`; read it if you haven't this
session.

Requested ticket: `$ARGUMENTS` (empty means the current branch's ticket).

1. Work out the key: the argument, uppercased, or else the output of `devlog.sh ticket`. If neither gives one, say
   the branch has no ticket key and ask which ticket; stop there.
2. Run `devlog.sh resume --key <KEY>` from the working directory. This syncs (when possible) and prints the resume
   context. Note its sync line.
3. If it reports the ticket is not tracked yet:
   - Run `devlog.sh init-ticket <KEY>`.
   - Fill the title in the first line of `ticket.md` from the branch name (e.g. `EN-5722-normalized-profiles` →
     `Normalized profiles`), or leave it for the user if the branch doesn't match the key.
   - Add `- [<KEY>](tickets/<KEY>/ticket.md) — active — <title>` to `index.md`.
4. If it's tracked with status `parked`, set `status: active` in `ticket.md` and in its `index.md` line.
5. Read `ticket.md` and show the user, compactly:
   - the ticket title and sync line
   - **Where I am**, verbatim
   - open items grouped by section (IDs and text only; omit empty sections)
   - review rollup lines, if any
   This ticket is now the current ticket for the session; captures go to it.

Don't add commentary, suggest what to do next, or summarise the items beyond listing them.
