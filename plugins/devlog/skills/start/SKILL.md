---
name: start
description: Alias for /devlog:ticket (start or resume tracking a ticket). Use when the user runs /devlog:start.
argument-hint: "[TICKET-KEY]"
disable-model-invocation: true
allowed-tools: Skill
---

Invoke the `devlog:ticket` skill with the Skill tool, passing args `$ARGUMENTS`, and follow its instructions exactly.
