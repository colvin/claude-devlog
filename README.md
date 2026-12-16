# claude-devlog

Personal Claude Code marketplace holding the `devlog` plugin: a development assistant that tracks ticket context
(resume point, todos, questions, follow-ups, ideas) in a separate markdown repo, and syncs it across machines. It
leaves your code repos' git alone: it never changes their git state unless asked, and never writes it into its
files, where it would go stale (except the resolving commit cited in a PR review's findings). Read-only git is shown
in conversation when useful.

**Manual: [`plugins/devlog/MANUAL.md`](plugins/devlog/MANUAL.md)**, covering setup, daily use, commands, capture rules,
configuration, sync, internals and troubleshooting. In a session, `/devlog:help [question]` answers from it.

## Install on a machine

1. Install `jq` if it's missing (`brew install jq`, `apt install jq`); `devlog.sh` needs it.
2. Clone this repo and the devlog data repos (workspaces; e.g. `~/devlog`, `~/devlog-work`).
3. Register the marketplace and enable the plugin in `~/.claude/settings.json`; the snippet is in the manual under
   "Registering the plugin".
4. Register the workspaces: `plugins/devlog/scripts/devlog.sh workspace add <name> <path> [PREFIX...]` (manual:
   "Workspaces"). Optional: `devlog.sh config set DEVLOG_SCRATCH <path>`.
5. Start a session, `/devlog:enable` (persona on for the project), `/devlog:ticket`.

## Layout

```
.claude-plugin/marketplace.json     marketplace "devlog-local"
plugins/devlog/
  MANUAL.md                         user manual (read by /devlog:help)
  .claude-plugin/plugin.json
  output-styles/assistant.md        tracker persona and capture rules
  agents/architect.md               subagent owning each ticket's design spec (devlog:architect); plans tasks from
                                    it; spec check in reviews
  agents/implementer.md             code changes from a brief, with lint and tests; no git writes (devlog:implementer)
  agents/analyst.md                 read-only investigation and analysis (devlog:analyst)
  skills/                           ticket (alias start), import, design, ask, delegate (alias implement), review,
                                    park, checkpoint, done, status, capture, enable, disable, sync, configure, help
  hooks/hooks.json                  SessionStart: resume context from local files (no sync); PreToolUse (Bash):
                                    guard against gh writes to GitHub during /devlog:review runs; PostToolUse
                                    (Bash): review protocol cards (step and focus mode); names the pane module
  hooks/pane.tsx                    status pane beside the chat (hooks module; /devlog-pane toggles it)
  types/index.d.ts                  the pane module's state types
  tests/pane.test.tsx               the pane module's tests (claude plugin test plugins/devlog)
  scripts/devlog.sh                 config, workspace sync, resume, code repo synopsis (bash 3.2+, BSD/GNU, jq)
  scripts/devlog-post.sh            posts a PR review's approved replies (the only GitHub write; permission prompt)
  templates/                        ticket.md skeleton; workspace/ seed for new data repos
```
