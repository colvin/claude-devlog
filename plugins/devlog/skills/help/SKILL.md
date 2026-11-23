---
name: help
description: Answer questions about the devlog plugin — what it does, its /devlog commands, capture rules, file locations, configuration, syncing across machines, how it works, troubleshooting. Use when the user runs /devlog:help or asks how devlog (or ticket tracking, parking, capture, the devlog repo) works.
argument-hint: "[question]"
allowed-tools: Read, Grep, Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh config:*)
---

# devlog help

Question: `$ARGUMENTS`

1. Read `${CLAUDE_PLUGIN_ROOT}/MANUAL.md`. It is the source of truth; answer from it.
2. If the question is about this machine's actual setup (where things are, what's configured, whether the plugin is
   registered), also run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh config` (exactly this form) and use its output.
3. If the manual doesn't cover an internal detail, read the relevant file under `${CLAUDE_PLUGIN_ROOT}`
   (`scripts/devlog.sh`, `skills/*/SKILL.md`, `agents/*.md`, `output-styles/assistant.md`, `hooks/hooks.json`) and
   answer from that, saying it came from the implementation rather than the manual.
4. If neither covers it, say so. Don't guess about behaviour.

**No question given:** give a short orientation: one sentence on what devlog is, the quick start steps, the command
table, and the manual's path (`${CLAUDE_PLUGIN_ROOT}/MANUAL.md`).

**With a question:** answer it directly and briefly, quoting commands and paths exactly. Point to the manual section
by name when there's more to read.
