---
name: status
description: Show tracked ticket state without changing anything. With no argument, the current ticket; with a key, that ticket; with "all", every tracked ticket. Use when the user runs /devlog:status or asks what's open, where they are, or what they're tracking.
argument-hint: "[TICKET-KEY | all]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Grep, Glob
---

# Status

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted). Read-only: change no
files.

Argument: `$ARGUMENTS`

Start with `devlog.sh resume --nosync` (add `--key <KEY>` when a key is given). It changes nothing and prints the devlog
and scratch directories and the current ticket; use those paths for the rest of the session.

- **No argument**: the session's current ticket, or `devlog.sh ticket`. Show its status, **Where I am**, open items by
  section (omit empty sections), review rollups, and the inbox count if non-zero.
- **A key**: the same for that ticket. It does not become the current ticket (that's `/devlog:ticket`).
- **`all`**: one line per ticket in `index.md`: key, status, title, and open counts (`T3 Q1 F2 I1`), counted from each
  `ticket.md`. Then open inbox items.

Items only, no commentary or suggestions.
