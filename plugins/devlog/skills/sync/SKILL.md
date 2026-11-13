---
name: sync
description: Commit devlog changes, and pull and push when the devlog repo has an origin remote and the network is up. Use when the user runs /devlog:sync.
disable-model-invocation: true
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*)
---

Run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh sync` (exactly this form, unquoted) and show its output line.
