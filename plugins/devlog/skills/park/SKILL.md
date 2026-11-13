---
name: park
description: Put the current ticket down. Records where the user is so they can resume later, on any machine. Use when the user runs /devlog:park or says they are stopping, switching away, or putting a ticket down.
argument-hint: "[note about where you are]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(git status:*), Bash(git log:*), Bash(git diff:*), Read, Edit
---

# Park the current ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted).

User's note: `$ARGUMENTS`

Code repo state right now:

!`git status --short | head -n 30`

!`git log --oneline -5`

1. The ticket is the session's current ticket (from the session-start context or `/devlog:ticket`), or else
   `devlog.sh ticket`. If there is none, say so and stop.
2. Find the ticket's directory with `devlog.sh dir --key <KEY>` (its workspace) and rewrite the **Where I am**
   section of `tickets/<KEY>/ticket.md` (keep the HTML comment line). Write it for the user coming back
   cold, possibly on another machine, in 3–8 lines:
   - what was in flight and how far it got
   - the thread of thought at the moment of stopping: what they were about to do or weighing, and why
   - uncommitted work, from the git state above (this won't exist on the other machine unless pushed)
   - the user's note, kept in their words
   Use what happened in this conversation. Don't invent intent; if the session gives little to go on, keep it short
   and factual.
3. Set `status: parked` in `ticket.md` and in the ticket's line in its workspace's `index.md` (the directory above
   `tickets/`).
4. Append a `park` entry to `log.md`: `## <YYYY-MM-DD HH:MM> — park`, then the git branch and HEAD, and one line on
   what changed this session.
5. Run `devlog.sh sync "<KEY>: park"` and show its status lines.

Reply with the new **Where I am** text and the sync lines. Nothing else.
