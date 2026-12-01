---
name: ticket
description: Start or resume tracking a ticket and show where the user left off. Use when the user runs /devlog:ticket, or asks to pick up, resume, or switch to a ticket.
argument-hint: "[TICKET-KEY]"
allowed-tools: Bash(bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh:*), Read, Edit, Write, AskUserQuestion, ToolSearch
---

# Start or resume a ticket

Script: `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` (run it exactly in this form, unquoted, so the allowed-tools
rule matches). Formats and item IDs are defined in each workspace's `README.md`; read one if you haven't this
session.

Requested ticket: `$ARGUMENTS` (empty means the current repo's ticket).

1. Work out the key: the argument, uppercased, or else the output of `devlog.sh ticket`. If neither gives one, say
   the repo has no ticket key (branch or `devlog.ticket`) and ask which ticket; stop there.
2. Run `devlog.sh resume --key <KEY>` from the working directory. This syncs (when possible) and prints the resume
   context, including which workspace the ticket belongs to. Note its sync lines.
3. Run `devlog.sh init-ticket <KEY>`. It prints the ticket's directory and creates the ticket in the right workspace
   if it isn't tracked yet. It records the current branch in the `branch:` header only if the branch is the ticket's
   (and on a tracked ticket only fills in an empty one), so don't edit that line yourself.
4. If step 2 reported the ticket not tracked yet:
   - Run `devlog.sh jira-site <KEY>`. It prints a Jira site (e.g. `acme.atlassian.net`) when the key's workspace has
     one set and lists the key's prefix; otherwise nothing, and you skip the rest of this point. With a site, look
     the issue up:
     - Use a tool from an Atlassian MCP server that fetches a single Jira issue by key (the official remote server
       and community servers name their servers and tools differently; go by what the tool does). If none is
       visible, search for one with ToolSearch (e.g. `jira issue`); MCP tools are often deferred.
     - Call it once for `<KEY>`, asking only for the summary and description if it takes a field list. Where it
       asks for a cloud ID, site or URL, give the site; if it insists on a cloud ID and the same server has a tool
       listing accessible Atlassian resources, take the ID of the resource whose URL matches the site from it.
     - On success, the issue's summary is the title, and its description, cut down to at most three lines of plain
       prose (no headings, list items, checkboxes, tables or links markup; end a trimmed one with `…`), becomes the
       ticket's description: a paragraph after the `status:` line, separated by blank lines, before `## Where I am`.
       Leave the description out when the issue has none.
     - No such tool, a failed call, or an unknown key: carry on as below, and note one short line for step 7,
       `Jira lookup skipped: <no Atlassian MCP tool | the reason in a few words>`. Don't retry, ask the user, or let
       it stop the ticket being created.
   - Without a title from Jira, fill the title in the first line of `ticket.md` from the branch name (e.g.
     `ACME-5722-normalized-profiles` → `Normalized profiles`), or leave it for the user if the branch doesn't match
     the key.
   - Add `- [<KEY>](tickets/<KEY>/ticket.md) — active — <title>` to that workspace's `index.md` (the directory
     above `tickets/`).
5. If it's tracked with status `parked`, set `status: active` in `ticket.md` and in its line in that workspace's
   `index.md`. If its status is `done …`, change nothing yet; see step 8. Otherwise (new, active, or parked and now
   active), run `devlog.sh current ${CLAUDE_SESSION_ID} <KEY>`: it records the key as this session's current ticket,
   which `/devlog:status` reads, and prints nothing.
6. Run `devlog.sh repo-state --key <KEY>` from the working directory. It prints a read-only synopsis of the code
   repo's git state, plus a `warning:` line when the current branch isn't the ticket's recorded branch. Show it; don't
   write it to any file.
7. Read `ticket.md` and show the user, compactly:
   - the ticket title, its workspace (when there is more than one), the sync lines, and the `repo-state` lines
     verbatim (any warning included)
   - on a ticket created just now: its description, if step 4 wrote one, or the `Jira lookup skipped` line
   - the summary paragraph of **Where I am** (up to its first blank line), verbatim; not the detail after it
   - open items grouped by section (IDs and text only; omit empty sections)
   - review rollup lines (under `## Reviews`) verbatim, if any, leaving out closed ones (`- [x] R1 …`)
   This ticket is now the current ticket for the session; captures go to it. (A done ticket: also show its `status:`
   line, and it isn't current unless step 8 reopens it.)
8. **Done ticket** (status `done …`): after showing it, ask with the AskUserQuestion tool (load it with ToolSearch
   first if it's deferred). One question, single choice, no preview fields: question `<KEY> is done (<date>). Reopen
   it?`, header `Reopen`, options **Reopen** (`Set it active and make it the current ticket`) and **Just show it**
   (`Leave it done; it doesn't become the current ticket`).
   - **Reopen**: set `status: active` in `ticket.md` and in its line in that workspace's `index.md`, append a
     `note` entry to `log.md`: `## <YYYY-MM-DD HH:MM> — note`, then `reopened`, and run
     `devlog.sh current ${CLAUDE_SESSION_ID} <KEY>`. Reply `→ <KEY> reopened`; it is now the current ticket.
   - **Just show it**, or the dialog closed: change nothing, and don't run `devlog.sh current`. It is not the current
     ticket; the session's current ticket stays as it was.
   - **Other**, a question: answer it, then show the dialog again. Anything else: read it as plain words.

Don't add commentary, suggest what to do next, or summarise the items beyond listing them.
