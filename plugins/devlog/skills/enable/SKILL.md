---
name: enable
description: Turn on the devlog assistant persona for this project by setting outputStyle to devlog:assistant in the project's .claude/settings.local.json, as /output-style would. Use when the user runs /devlog:enable.
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*)
model: haiku
effort: low
---

!`bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh output-style enable`

Reply with the lines above exactly as given: they are final. Add nothing before or after them.
