# claude-devlog

Personal Claude Code marketplace holding the `devlog` plugin: a development assistant that tracks ticket context
(resume point, todos, questions, follow-ups, ideas) in a separate markdown repo, and syncs it across machines.

**Manual: [`plugins/devlog/MANUAL.md`](plugins/devlog/MANUAL.md)**, covering setup, daily use, commands, capture rules,
configuration, sync, internals and troubleshooting. In a session, `/devlog:help [question]` answers from it.

## Install on a machine

1. Clone this repo and the devlog data repo (default location `~/devlog`).
2. Register the marketplace and enable the plugin in `~/.claude/settings.json`; the snippet is in the manual under
   "Registering the plugin".
3. Optional: set non-default locations with `plugins/devlog/scripts/devlog.sh config set DEVLOG_DIR <path>` (and
   `DEVLOG_SCRATCH`).
4. Start a session, `/output-style devlog:assistant`, `/devlog:ticket`.

## Layout

```
.claude-plugin/marketplace.json     marketplace "devlog-local"
plugins/devlog/
  MANUAL.md                         user manual (read by /devlog:help)
  .claude-plugin/plugin.json
  output-styles/assistant.md        tracker persona and capture rules
  skills/                           ticket, park, status, capture, sync, configure, help
  hooks/hooks.json                  SessionStart / SessionEnd
  scripts/devlog.sh                 config, git and sync plumbing (bash 3.2+, BSD/GNU, no jq)
  templates/ticket.md               new-ticket skeleton
```
