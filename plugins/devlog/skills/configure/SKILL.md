---
name: configure
description: Show or change where devlog keeps its data repo and scratch directory, and explain how to relocate the plugin repo. Use when the user runs /devlog:configure.
argument-hint: "[DEVLOG_DIR|DEVLOG_SCRATCH|plugin] [new path]"
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Bash(ls:*), Read
---

# Configure devlog locations

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted). The settings and their
precedence are described in `${CLAUDE_PLUGIN_ROOT}/MANUAL.md` under "Configuration"; read that section first.

Arguments: `$ARGUMENTS`

## Always first

Run `devlog.sh config` and show its output. With no arguments, stop there, adding one line on how to change a
setting (`/devlog:configure DEVLOG_DIR <path>`).

## Changing DEVLOG_DIR or DEVLOG_SCRATCH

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
6. Permissions: `~/.claude/settings.json` may list the old path in `permissions.additionalDirectories` and in
   `Read(...)`/`Edit(...)` allow rules. Show the exact replacement lines. Don't edit that file yourself; the user
   applies permission changes.

## Relocating the plugin repo (`plugin`)

The plugin's location is the `devlog-local` marketplace path in `~/.claude/settings.json`, not a devlog setting.
Explain the steps and let the user run them, since moving it breaks this session's plugin until restart:

1. `mv <current marketplace root> <new path>` (the current root is the "Marketplace" line of `devlog.sh config`).
2. In `~/.claude/settings.json`, set `extraKnownMarketplaces.devlog-local.source.path` to the new absolute path.
3. Restart Claude Code.

Reply tersely: what changed, the final `devlog.sh config` output, and any lines the user still has to apply.
