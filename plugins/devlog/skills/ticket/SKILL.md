---
name: ticket
description: Start or resume tracking a ticket and show where the user left off. Use when the user runs /devlog:ticket, or asks to pick up, resume, or switch to a ticket.
argument-hint: "[TICKET-KEY]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Write
---

# Start or resume a ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats and item IDs are defined in each workspace's `README.md`; read one if you haven't this
session.

Requested ticket: `$ARGUMENTS` (empty means the current repo's ticket).

1. Work out the key: the argument, uppercased, or else the output of `devlog.sh ticket`. If neither gives one, say
   the repo has no ticket key (branch or `devlog.ticket`) and ask which ticket; stop there.
2. Run `devlog.sh resume --key <KEY>` from the working directory. This syncs (when possible) and prints the resume
   context, including which workspace the ticket belongs to. Note its sync lines.
3. Run `devlog.sh init-ticket <KEY>`. It prints the ticket's directory and creates the ticket in the right workspace
   if it isn't tracked yet. It records the current branch in the `branch:` header only if the branch is the ticket's
   (and on a tracked ticket only fills in an empty one), so don't edit that line yourself.
4. If step 2 reported the ticket not tracked yet:
   - Fill the title in the first line of `ticket.md` from the branch name (e.g. `EN-5722-normalized-profiles` →
     `Normalized profiles`), or leave it for the user if the branch doesn't match the key.
   - Add `- [<KEY>](tickets/<KEY>/ticket.md) — active — <title>` to that workspace's `index.md` (the directory
     above `tickets/`).
5. If it's tracked with status `parked`, set `status: active` in `ticket.md` and in its line in that workspace's
   `index.md`.
6. Run `devlog.sh repo-state --key <KEY>` from the working directory. It prints a read-only synopsis of the code
   repo's git state, plus a `warning:` line when the current branch isn't the ticket's recorded branch. Show it; don't
   write it to any file.
7. Read `ticket.md` and show the user, compactly:
   - the ticket title, its workspace (when there is more than one), the sync lines, and the `repo-state` lines
     verbatim (any warning included)
   - **Where I am**, verbatim
   - open items grouped by section (IDs and text only; omit empty sections)
   - review rollup lines (under `## Reviews`) verbatim, if any
   This ticket is now the current ticket for the session; captures go to it.

Don't add commentary, suggest what to do next, or summarise the items beyond listing them.
