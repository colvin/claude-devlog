---
name: help
description: Answer questions about the devlog plugin — what it does, its /devlog commands, capture rules, importing an existing status doc, the design spec and the architect agent (design, ask, sync, divergences, vetting, accepting the spec, the implementation plan and planned items, re-planning), delegating code work and investigations to the implementer and analyst agents (briefs, design context, spec conflicts), reviews (run or import, stepping through findings, batched fixes, answering and posting replies to a PR review, closing a review), the read-only code-repo synopsis and branch warning, file locations, workspaces and ticket prefixes, configuration, manual syncing across machines, how it works, troubleshooting. Use when the user runs /devlog:help or asks how devlog (or ticket tracking, parking, capture, specs, reviews, the devlog repo) works.
argument-hint: "[question]"
allowed-tools: Read, Grep, Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh config:*)
---

# devlog help

Question: `$ARGUMENTS`

1. Read `${CLAUDE_PLUGIN_ROOT}/MANUAL.md`. It is the source of truth; answer from it.
2. If the question is about this machine's actual setup (where things are, what's configured, whether the plugin is
   registered), also run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh config` (exactly this form) and use its output.
3. If the manual doesn't cover an internal detail, read the relevant file under `${CLAUDE_PLUGIN_ROOT}`
   (`scripts/devlog.sh`, `skills/*/SKILL.md`, `agents/*.md`, `output-styles/assistant.md`, `hooks/hooks.json`,
   `templates/workspace/README.md` for file formats) and answer from that, saying it came from the implementation
   rather than the manual.
4. If neither covers it, say so. Don't guess about behaviour.

**No question given:** give a short orientation that fits well within one screen:

1. One sentence on what devlog is.
2. The quick start in one line: persona on (`/devlog:enable`; `/devlog:disable` turns it off), `/devlog:ticket` on a
   ticket branch, work and capture as you go, `/devlog:park` when you stop.
3. The commands, grouped under these headings, one line per command: the command with its argument form, then a few
   words on what it does. Copy the argument forms exactly from the manual's **Commands** table each time; don't
   take them from this file or from memory. Don't reproduce the table itself or its "Changes files" column.
   - **Tracking:** ticket (with `/devlog:start` as its alias on the same line), status, capture, park, checkpoint,
     done, import. Then one line: `/devlog-pane` shows or hides the status pane beside the chat, kept current as
     you work.
   - **Design:** design, ask. Then one line: the architect agent owns the ticket's `spec/`; it proposes, you decide;
     the spec is a plan, not a rule, so divergences you keep are recorded as decisions and vetted for knock-on
     effects. Then one line: `plan` turns the accepted spec into Todo tasks you accept in a dialog, and every later
     design change proposes matching task changes.
   - **Work:** delegate (`/devlog:implement` is short for `delegate implement`), with a few words: the implementer
     changes code (lint and tests, no git changes), the analyst investigates read-only; the brief quotes the spec the
     items cite, and spec conflicts come to you.
   - **Reviews:** review. Then one line on the flow: `run` (code-review, plus a spec check) or `import` (PR, file,
     pasted text) → step through findings, each with a recommendation, decided in plain words → queued ones
     form a batch → `implement` has the implementer agent fix them (it never changes git state) → `close R1` once
     you're done with a review takes it off the status views. Then one line: `mode focus` switches a review from
     stepping to picking findings by ID, discussing them and fixing as you go ("fix R3.4 now"); `mode step` back.
   - **Setup and sync:** enable, disable, sync, configure, help. Then one line: syncing is manual; commands sync, hooks never do, so
     sync (or park or checkpoint) before switching machines.
4. One line pointing to manual sections by name for more: A typical day, Capturing items, The design spec, Delegating work, Reviews,
   Working across machines, Workspaces, Code repos are yours, Troubleshooting. Then the manual's path
   (`${CLAUDE_PLUGIN_ROOT}/MANUAL.md`).

**With a question:** answer it directly and briefly, quoting commands and paths exactly. Point to the manual section
by name when there's more to read.
