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

Start with `devlog.sh resume --nosync` (add `--key <KEY>` when a key is given). It changes nothing and prints the
workspaces, the scratch directory, the inbox path and the current ticket (with its workspace); use those paths for the
rest of the session.

Then run `devlog.sh repo-state` once for the working directory, with `--key <KEY>` when showing the current ticket
(no argument). It prints a read-only synopsis of the code repo's git state, plus a `warning:` line if the current
branch isn't the ticket's. Show its lines verbatim at the top; don't write them to any file.

- **No argument**: the session's current ticket, or `devlog.sh ticket`. Show its status, **Where I am**, open items by
  section (omit empty sections), review rollup lines (under `## Reviews`) verbatim, and the open item count of the inbox
  shown in the context, if non-zero.
- **A key**: the same for that ticket. It does not become the current ticket (that's `/devlog:ticket`).
- **`all`**: for each workspace, a heading with its name, then one line per ticket in its `index.md`: key, status,
  title, and open counts (`T3 Q1 F2 I1`), counted from each `ticket.md`; then that workspace's open inbox items.
  With a single workspace, omit the heading. The `repo-state` lines appear once, for the current repo, not per
  ticket.

Items only, no commentary or suggestions.
