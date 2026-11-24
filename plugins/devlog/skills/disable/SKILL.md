---
name: disable
description: Turn off the devlog assistant persona for this project by removing outputStyle from the project's .claude/settings.local.json; warns when the shared project or user settings still set one. Use when the user runs /devlog:disable.
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*)
model: haiku
effort: low
---

!`bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh output-style disable`

Reply with the lines above exactly as given: they are final. Add nothing before or after them.
