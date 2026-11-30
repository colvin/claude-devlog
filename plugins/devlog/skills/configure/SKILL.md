---
name: configure
description: Show or change devlog's workspaces (separate data repos routed by ticket prefix, each with an optional Jira site), its scratch directory, and explain how to relocate the plugin repo. Use when the user runs /devlog:configure.
argument-hint: "[workspace add|remove|move|default|prefixes|jira ... | DEVLOG_DIR|DEVLOG_SCRATCH <path> | plugin]"
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(ls:*), Bash(git -C:*), Read
---

# Configure devlog locations

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted). The settings and their
precedence are described in `${CLAUDE_PLUGIN_ROOT}/MANUAL.md` under "Configuration"; read that section first.

Arguments: `$ARGUMENTS`

## Always first

Run `devlog.sh config` and show its output. With no arguments, stop there, adding one line on how to change
things (`/devlog:configure workspace add <name> <path> [PREFIX...]`, `/devlog:configure DEVLOG_SCRATCH <path>`).

## Workspaces

Script subcommands: `devlog.sh workspace [list | add NAME PATH [PREFIX...] | remove NAME | default NAME |
prefixes NAME [PREFIX...] | jira NAME [SITE] | for KEY]`. Names are lowercase; paths absolute or `~/`.

- **add**: if PATH doesn't exist, the script creates and seeds a new repo there; if it's an existing devlog repo, it's
  registered as is. The first workspace added becomes the default. Converting from a single `DEVLOG_DIR`: add that
  directory as the first workspace so nothing moves.
- **prefixes / default**: just run them; report the new routing (`devlog.sh workspace for <KEY>` checks a key).
- **jira** (`workspace jira NAME SITE`, no SITE to clear): records the workspace's Jira site (e.g.
  `acme.atlassian.net`); `/devlog:ticket` then looks up new tickets whose prefix that workspace lists, when an
  Atlassian MCP tool is available. Just run it; `devlog.sh jira-site <KEY>` checks a key. Mention that the lookup
  needs an Atlassian MCP server added to Claude Code, which devlog doesn't set up.
- **move** (`workspace move NAME PATH`): same flow as moving `DEVLOG_DIR` below, but record with
  `devlog.sh workspace add NAME <new path>` (re-adding replaces the path; prefixes are kept).
- **remove**: the script only unregisters it. This is also how the user drops a workspace for good (e.g. leaving a
  job): show the directory and its `git -C <dir> remote -v`, then ask whether to delete the directory too. Delete only
  on an explicit yes, and only that directory. Its tickets' prefixes then route to the default workspace, so mention
  removing them from use. Point out that any remote copy is the user's to delete.
- After any workspace change, a code repo's `devlog.workspace` git config (which routes its inbox) may name a removed
  or renamed workspace; check the current repo with `git -C . config --get devlog.workspace` and mention it.

## Changing DEVLOG_DIR (single repo, no workspaces) or DEVLOG_SCRATCH

1. The new path must be absolute or start with `~/`. Expand it for display.
2. Look at the old and new locations (`ls -la`), then decide with the user:
   - **Old exists, new doesn't**: ask whether to move the old directory to the new path, or only point the setting
     at the new path (e.g. they already have a clone elsewhere). Don't move anything without a yes.
   - **Both exist**: don't move or merge. Ask whether to just point at the new one.
   - **Old doesn't exist**: just record the setting.
   For `DEVLOG_SCRATCH`, the old directory is disposable: offer to delete it instead of moving it.
3. If moving: `mkdir -p` the new parent, then `mv <old> <new>` in a single Bash call, after the user agreed. For the data
   repo, confirm afterwards that `<new>/.git` exists.
4. Record it: `devlog.sh config set <KEY> <path as the user gave it>`. If the output notes an environment variable
   takes precedence, tell the user the variable must be removed or changed where it is set (shell profile, or the
   `env` block of `~/.claude/settings.json`) before the new setting has any effect.
5. Run `devlog.sh config` again and show the result.
6. Permissions: `~/.claude/settings.json` may list the old path (or lack a new workspace's path) in `permissions.additionalDirectories` and in
   `Read(...)`/`Edit(...)` allow rules. Show the exact replacement lines. Don't edit that file yourself; the user
   applies permission changes.

## Relocating the plugin repo (`plugin`)

The plugin's location is the `devlog-local` marketplace path in `~/.claude/settings.json`, not a devlog setting.
Explain the steps and let the user run them, since moving it breaks this session's plugin until restart:

1. `mv <current marketplace root> <new path>` (the current root is the "Marketplace" line of `devlog.sh config`).
2. In `~/.claude/settings.json`, set `extraKnownMarketplaces.devlog-local.source.path` to the new absolute path.
3. Restart Claude Code.

Reply tersely: what changed, the final `devlog.sh config` output, and any lines the user still has to apply.
