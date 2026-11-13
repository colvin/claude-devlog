# claude-devlog

Personal Claude Code marketplace holding the `devlog` plugin: a development assistant that tracks ticket context
(resume point, todos, questions, follow-ups, ideas) in a separate markdown repo, by default `~/devlog`
(override with `DEVLOG_DIR`).

## Install (per machine)

1. Clone this repo and the devlog data repo (`~/devlog`).
2. In `~/.claude/settings.json`:

   ```json
   "extraKnownMarketplaces": {
     "devlog-local": { "source": { "source": "directory", "path": "/absolute/path/to/claude-devlog" } }
   },
   "enabledPlugins": { "devlog@devlog-local": true },
   "permissions": {
     "additionalDirectories": ["~/devlog"],
     "allow": ["Read(~/devlog/**)", "Edit(~/devlog/**)"]
   }
   ```

   The directory marketplace loads in place: edits here apply at the next session start or after `/reload-plugins`.
3. Select the persona per session with `/output-style devlog:assistant`.

## Pieces

| Piece | Path | Role |
|---|---|---|
| Output style | `plugins/devlog/output-styles/assistant.md` | Tracker persona: capture rules (explicit + light inference), no steering, delegate code |
| `/devlog:ticket [KEY]` | `skills/ticket` | Start or resume a ticket; shows Where I am and open items |
| `/devlog:park [note]` | `skills/park` | Write Where I am, mark parked, log, sync |
| `/devlog:status [KEY\|all]` | `skills/status` | Read-only view |
| `/devlog:capture <type> <text>` | `skills/capture` | Explicit capture outside the assistant style |
| `/devlog:sync` | `skills/sync` | Commit, and pull/push when possible |
| Hooks | `hooks/hooks.json` | SessionStart: sync + resume context. SessionEnd: git snapshot, commit, push |
| Script | `scripts/devlog.sh` | All git/sync/file plumbing; bash 3.2+, BSD and GNU userland, no jq |

Hooks are a convenience: `/devlog:ticket` and `/devlog:park` do the same sync work, so everything works where
`disableAllHooks` is set.

## Sync rules

Commits are always local. Pull (fetch + rebase) and push happen only when the devlog repo has an `origin` remote and
`ping 1.1.1.1` answers within 2 s. A conflicting rebase is aborted and reported; `log.md` and `inbox.md` use git's
`union` merge so concurrent appends from two machines don't conflict.
