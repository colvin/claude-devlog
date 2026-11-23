# claude-devlog

Personal Claude Code marketplace holding the `devlog` plugin: a development assistant that tracks ticket context
(resume point, todos, questions, follow-ups, ideas) in a separate markdown repo, and syncs it across machines. It
leaves your code repos' git alone: beyond a read-only synopsis in `/devlog:ticket` and `/devlog:status`, it doesn't
run git there or record or report its state unless asked.

**Manual: [`plugins/devlog/MANUAL.md`](plugins/devlog/MANUAL.md)**, covering setup, daily use, commands, capture rules,
configuration, sync, internals and troubleshooting. In a session, `/devlog:help [question]` answers from it.

## Install on a machine

1. Clone this repo and the devlog data repos (workspaces; e.g. `~/devlog`, `~/devlog-enerflo`).
2. Register the marketplace and enable the plugin in `~/.claude/settings.json`; the snippet is in the manual under
   "Registering the plugin".
3. Register the workspaces: `plugins/devlog/scripts/devlog.sh workspace add <name> <path> [PREFIX...]` (manual:
   "Workspaces"). Optional: `devlog.sh config set DEVLOG_SCRATCH <path>`.
4. Start a session, `/output-style devlog:assistant`, `/devlog:ticket`.

## Layout

```
.claude-plugin/marketplace.json     marketplace "devlog-local"
plugins/devlog/
  MANUAL.md                         user manual (read by /devlog:help)
  .claude-plugin/plugin.json
  output-styles/assistant.md        tracker persona and capture rules
  agents/architect.md               subagent owning each ticket's design spec (devlog:architect); spec check in reviews
  skills/                           ticket (alias start), import, design, ask, review, park, checkpoint, status,
                                    capture, sync, configure, help
  hooks/hooks.json                  SessionStart: resume context from local files (no sync)
  scripts/devlog.sh                 config, workspace sync, resume, code repo synopsis (bash 3.2+, BSD/GNU, no jq)
  templates/                        ticket.md skeleton; workspace/ seed for new data repos
```
