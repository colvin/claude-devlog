---
name: checkpoint
description: Save where the user is on the current ticket and sync, without putting it down; the ticket stays active. Use when the user runs /devlog:checkpoint or asks to checkpoint or save where they are while carrying on (e.g. before switching machines mid-ticket or trying something risky). If they are stopping or switching away, use park instead.
argument-hint: "[note about where you are]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(git status:*), Bash(git log:*), Bash(git diff:*), Read, Edit
---

# Checkpoint the current ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted).

User's note: `$ARGUMENTS`

Code repo state right now:

!`git status --short | head -n 30`

!`git log --oneline -5`

1. The ticket is the session's current ticket (from the session-start context or `/devlog:ticket`), or else
   `devlog.sh ticket`. If there is none, say so and stop.
2. Find the ticket's directory with `devlog.sh dir --key <KEY>` (its workspace) and rewrite the **Where I am**
   section of `tickets/<KEY>/ticket.md` (keep the HTML comment line). Write it for the user picking this up cold,
   possibly on another machine, in 3–8 lines:
   - what is in flight and how far it has got
   - the current thread of thought: what they are about to do or weighing, and why
   - uncommitted work, from the git state above (this won't exist on the other machine unless pushed)
   - the user's note, kept in their words
   Use what happened in this conversation. Don't invent intent; if the session gives little to go on, keep it short
   and factual.
3. Leave the status alone: don't change `status:` in `ticket.md` or touch `index.md`.
4. Append a `checkpoint` entry to `log.md`: `## <YYYY-MM-DD HH:MM> — checkpoint`, then the git branch and HEAD, and
   one line on what changed since the last entry.
5. Run `devlog.sh sync "<KEY>: checkpoint"` and show its status lines.

Reply with the new **Where I am** text and the sync lines. Nothing else.
