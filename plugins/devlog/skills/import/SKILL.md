---
name: import
description: Create a ticket's devlog record from an existing document that tracks its status (a progress doc, notes file, plan with checkboxes), or add such a document's open items to a ticket already tracked. Use when the user runs /devlog:import or asks to import or bring an existing doc or notes into devlog for a ticket.
argument-hint: "[TICKET-KEY] <path>"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Write
---

# Import a status document into a ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats and item IDs are defined in each workspace's `README.md`.

Arguments: `$ARGUMENTS`

The source document is read-only: never edit, move or delete it. Its content goes only into the ticket's own
workspace, never the inbox or another workspace.

Architecture and design documents (a spec, a design doc, an ADR) aren't status documents: they go into the ticket's
spec with `/devlog:design [KEY] <path>`. If that's what the document is, say so and stop. If it mixes both, import
the status parts and mention `/devlog:design` for the design content.

1. Key and path. If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is
   the path; otherwise it's all the path and the key is the output of `devlog.sh ticket`. From a plain request
   ("import ~/notes/progress.md into ACME-6000"), take both from the wording. No key: ask which ticket. No path: ask for
   it. Either way, stop there. Expand a leading `~`; if the file can't be read, say so and stop.
2. Run `devlog.sh resume --key <KEY>`. It syncs (when possible) and says whether the ticket is tracked and which
   workspace it's in. Note its sync lines. Read that workspace's `README.md` (`devlog.sh dir --key <KEY>`) before
   writing anything.
3. Read the document and sort its content:
   - **Where I am**: a 1–2 line summary paragraph (the current state and the next thing in progress), a blank line,
     then the detail the document gives on them, from the document only. Don't invent intent, and don't repeat the
     items sorted below.
   - Open tasks → Todo. Open questions → Questions, with `(ask: <person>)` when the document names one. Deferred or
     later work → Follow-ups. Speculative notes → Ideas. One line each, in the document's words where possible.
   - Completed work: no items; it is summarised in the log entry (step 7).
   - Anything you can't classify confidently (unclear status, background, reference material) is left out and listed
     at the end. Don't guess.
4. Not tracked yet:
   - Run `devlog.sh init-ticket <KEY>`. It creates the ticket in the right workspace and prints its directory.
   - Title, in the first line of `ticket.md`: from the document's own title (its top heading, without the key or
     words like "progress" or "notes") if it has one; else from the branch name, as `/devlog:ticket` does
     (`ACME-5722-normalized-profiles` → `Normalized profiles`), or blank if the branch doesn't match the key.
   - Add `- [<KEY>](tickets/<KEY>/ticket.md) — active — <title>` to that workspace's `index.md` (the directory above
     `tickets/`).
   - Write **Where I am** below its HTML comment line, and the items into their sections, numbered from 1.
5. Already tracked: overwrite nothing.
   - Append each item at the end of its section with the next free ID (one more than the highest of that prefix,
     closed items included). Skip any already in the ticket; list them at the end as already present.
   - If its status is `parked`, set `status: active` in `ticket.md` and in its `index.md` line.
6. Add a `source: <path>` line to the `ticket.md` header, directly below the `branch: … · started: …` line: the
   absolute path, written `~/…` when under the home directory. If there's a `source:` line for another document,
   add this one below it.
7. Append to `log.md`: `## <YYYY-MM-DD HH:MM> — import` (the time of the import), then `source: <path>`, the IDs
   added, and a few lines summarising the work the document records as done.
8. Already tracked only: show the proposed **Where I am** under the current one and ask whether to replace it. Wait
   for the answer. Replace it (keeping the HTML comment line) only on a yes.
9. Run `devlog.sh sync "<KEY>: import"`.
10. Read `ticket.md` and show the user, compactly:
    - the ticket title, its workspace (when there is more than one), and the sync lines from step 9
    - the summary paragraph of **Where I am** (up to its first blank line), verbatim; not the detail after it
    - open items grouped by section (IDs and text only; omit empty sections)
    - review rollup lines, if any
    - **Not carried over**: each piece left out, a few words each, and why (unclear, already present). Omit if none.
    This ticket is now the current ticket for the session; captures go to it.

Don't add commentary, suggest what to do next, or summarise the items beyond listing them.
