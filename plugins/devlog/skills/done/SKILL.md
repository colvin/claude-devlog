---
name: done
description: Finish a whole ticket on the user's explicit word. Lists its open items and asks once, then marks it done in ticket.md and index.md, logs a done entry and syncs. Use when the user runs /devlog:done, or says in plain words that a ticket is finished and asks to close it.
argument-hint: "[TICKET-KEY] [note]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, AskUserQuestion
---

# Finish a ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats and item IDs are defined in each workspace's `README.md`; read one if you haven't this
session.

Arguments: `$ARGUMENTS`

This is the user's word that the whole ticket is finished. Never run it on your own judgement, however done the
ticket looks.

1. **Key.** If the first word is shaped `LETTERS-NUMBER` (any case), it's the key, uppercased, and the rest is the
   user's note. Otherwise the whole input is the note and the key is the session's current ticket, or else the output
   of `devlog.sh ticket`. No key: say there's no current ticket and ask which one; stop there.
2. **Paths.** The workspace is `devlog.sh dir --key <KEY>`; the ticket directory is `<workspace>/tickets/<KEY>`. If it
   has no `ticket.md`, say `<KEY> isn't tracked` and stop. If `ticket.md`'s `status:` is already `done …`, say
   `<KEY> is already done (<date>)` and stop.
3. **Open items.** Read `ticket.md` and collect the open items under **Todo**, **Questions** and **Follow-ups** (IDs
   and text). Ideas don't count. If there are none, go to step 5 without asking.
4. **Dialog.** Show the open items as reply text, grouped by section (IDs and text only), never inside the dialog.
   Then ask once with the AskUserQuestion tool (load it with ToolSearch first if it's deferred). One question, single
   choice, no preview fields: question `Close <KEY> with <n> open items?`, header `Done`, options:
   - **Close anyway** (`Mark it done; open items stay in ticket.md as they are`)
   - **Move follow-ups to inbox** (`Move F<a>, F<b> to the inbox as N<x>–N<y>, then mark it done`), only when there
     are open follow-ups, with the next free `N` IDs of the ticket's workspace inbox (`<workspace>/inbox.md`; one
     more than the highest `N` there, closed items included)
   - **Cancel** (`Leave the ticket as it is`)

   The answer:
   - **Close anyway**: go on.
   - **Move follow-ups to inbox**: append each open follow-up to `<workspace>/inbox.md`, in order, as
     `- [ ] N<x> <its text> (from <KEY> F<a>)`, keeping any `_(inferred)_` mark at the end. Close each in
     `ticket.md` in place: `- [x] F<a> <its text> → moved to inbox N<x>`. Then go on. Never write to another
     workspace's inbox.
   - **Cancel**, or the dialog closed: change nothing, say `→ <KEY> left open`, and stop.
   - **Other**, a question: answer it, then show the dialog again, not the list. Anything else: read it as plain
     words (e.g. "move F2 only" moves just those); unclear: ask, and change nothing until it's clear.
5. **Close.** With today's date as `<YYYY-MM-DD>`:
   - Set `status: done <YYYY-MM-DD>` in `ticket.md`, and the same status in the ticket's line in `<workspace>/index.md`
     (`- [<KEY>](tickets/<KEY>/ticket.md) — done <YYYY-MM-DD> — <title>`).
   - In **Where I am**, keep the existing text and add a closing line at its end: `Done <YYYY-MM-DD>: <the user's
     note, in their words>`, or `Done <YYYY-MM-DD>.` with no note. Keep the HTML comment line.
   - Append a `done` entry to `log.md`: `## <YYYY-MM-DD HH:MM> — done`, then one line each, only those that apply:
     the user's note; `open: <IDs left open>`; `moved: F<a> → N<x>, F<b> → N<y>`.
   - Run `devlog.sh current ${CLAUDE_SESSION_ID} none <KEY>`. If `<KEY>` is this session's current ticket, it
     records that the session has none, for `/devlog:status`; otherwise it changes nothing. It prints nothing.
6. Run `devlog.sh sync "<KEY>: done"` and show its status lines.

Reply with `<KEY> done <YYYY-MM-DD>.`, a `moved:` line if follow-ups moved, the sync lines, and then: `<KEY> is no
longer the current ticket; captures go to the inbox until another ticket is current (/devlog:ticket <KEY> reopens
it).` From here on in the session it is not the current ticket. Nothing else.
