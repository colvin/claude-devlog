---
name: implement
description: Alias for /devlog:delegate implement (hand code work to the implementer agent). Use when the user runs /devlog:implement.
argument-hint: "[TICKET-KEY] <request | Tn …>"
disable-model-invocation: true
allowed-tools: Skill
---

Invoke the `devlog:delegate` skill with the Skill tool and follow its instructions exactly. Build its args from
`$ARGUMENTS` in the order delegate parses them (`[KEY] [implement | analyze] <rest>`):

- If the first word is shaped `LETTERS-NUMBER` (any case), pass `<that word> implement <the rest>`.
- Otherwise pass `implement $ARGUMENTS`.
