---
name: status
description: Show tracked ticket state without changing anything. With no argument, the current ticket; with a key, that ticket; with "all", every tracked ticket. Use when the user runs /devlog:status or asks what's open, where they are, or what they're tracking.
argument-hint: "[TICKET-KEY | all]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*)
model: haiku
effort: low
---

!`bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh status --session=${CLAUDE_SESSION_ID} $ARGUMENTS`

Reply with the status above exactly as given: it is final. Add nothing before or after it.

Context for later in the session, not to show: !`bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh status --paths --session=${CLAUDE_SESSION_ID}`
