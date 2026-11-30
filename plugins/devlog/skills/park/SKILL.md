---
name: park
description: Put the current ticket down. Records where the user is so they can resume later, on any machine. Use when the user runs /devlog:park or says they are stopping, switching away, or putting a ticket down.
argument-hint: "[note about where you are]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit
---

# Park the current ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted).

User's note: `$ARGUMENTS`

1. The ticket is the session's current ticket (from the session-start context or `/devlog:ticket`), or else
   `devlog.sh ticket`. If there is none, say so and stop.
2. Find the ticket's directory with `devlog.sh dir --key <KEY>` (its workspace) and rewrite the **Where I am**
   section of `tickets/<KEY>/ticket.md` (keep the HTML comment line). Write it for the user coming back
   cold, possibly on another machine, in two parts:
   - **Summary**: one paragraph of 1–2 lines, then a blank line. `/devlog:status` and the status pane show only this:
     what was in flight and the next step, in a phrase each.
   - **Detail**: as long as the context needs, no padding. Keep what will be needed later and isn't in the files:
     - what was in flight and how far it got
     - the thread of thought at the moment of stopping: what they were about to do or weighing, and why
     - known gaps, caveats and loose ends that aren't items
     - the user's note, kept in their words
   Start from the current text (it may already be up to date) and use what happened in this conversation. Don't
   invent intent; if the session gives little to go on, keep it short and factual. Don't list or count open items:
   Todo, Questions and Follow-ups hold them (name an item's ID only where it is what's in flight). Never record the
   code repo's branch, commits or uncommitted changes here (they go stale); mention code state only as the user
   described it.
   Open decisions (a choice still to be made: options being weighed, something waiting on the user's or someone
   else's call) are never prose here: each is a Question item. Add one with the next Q ID for any open decision the
   current text or this session holds that isn't already an item (`(ask: <who>)` when someone else decides; ending
   in `_(inferred)_` unless the user put it as a question), and move such prose out of the current text the same
   way. The detail names its ID only where it is what's in flight.
3. Set `status: parked` in `ticket.md` and in the ticket's line in its workspace's `index.md` (the directory above
   `tickets/`).
4. Append a `park` entry to `log.md`: `## <YYYY-MM-DD HH:MM> — park`, then one line on what changed this session.
5. Run `devlog.sh sync "<KEY>: park"` and show its status lines.

Reply with the new **Where I am** text, the sync lines, and one acknowledgement line per Question item
added (`→ Q4 (inferred)`). Nothing else.
