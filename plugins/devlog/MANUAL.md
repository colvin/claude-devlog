# devlog manual

devlog keeps track of where you are on each ticket so you can put one down and pick it up later, on this machine or
another, with nothing lost. It records a resume point, todos, open questions, follow-ups and rough ideas, plus a dated
journal. It assists; it doesn't steer. It never suggests what to do next or nags about open items (the exceptions:
when you step through review findings, each comes with a recommended resolution; and the design architect proposes
the tasks of an implementation plan, and changes to them after a design change, for you to accept or not).

Ask about any of this in a session with `/devlog:help <question>`.

## Contents

1. [Where things live](#where-things-live)
2. [Quick start](#quick-start)
3. [A typical day](#a-typical-day)
4. [Commands](#commands)
5. [Capturing items](#capturing-items)
6. [The ticket files](#the-ticket-files)
7. [The design spec](#the-design-spec)
8. [Delegating work](#delegating-work)
9. [Reviews](#reviews)
10. [Working across machines](#working-across-machines)
11. [Workspaces](#workspaces)
12. [Configuration](#configuration)
13. [How it works](#how-it-works)
14. [Troubleshooting](#troubleshooting)

## Where things live

| What | Default location | Set by |
|---|---|---|
| Data repos (workspaces): tickets, logs, inbox | `~/devlog` | `WORKSPACE_<name>` entries, or `DEVLOG_DIR` for a single repo |
| Scratch: temporary files, safe to delete | `~/.cache/devlog` (`$XDG_CACHE_HOME/devlog`) | `DEVLOG_SCRATCH` |
| Config file | `~/.config/devlog/config` (`$XDG_CONFIG_HOME/devlog/config`) | `DEVLOG_CONFIG` env var |
| Plugin repo (this marketplace) | `~/src/claude-devlog` | the `devlog-local` marketplace path in `~/.claude/settings.json` |
| The plugin itself | `<plugin repo>/plugins/devlog` | |

`/devlog:configure` (or `devlog.sh config`) shows the effective values and where each came from. All of these are
per machine; the config file is not synced.

## Quick start

1. Make sure the plugin is enabled (see [Configuration](#registering-the-plugin)) and `jq` is installed, then start a
   new session.
2. Turn on the assistant persona: `/devlog:enable` (once per project; `/devlog:disable` turns it off). Without it the
   skills still work, but captures from conversation don't happen and Claude behaves like a normal coding assistant.
   To have it on by default in every project, add `"outputStyle": "devlog:assistant"` to your user-level
   `~/.claude/settings.json` yourself; the plugin doesn't set it. `/devlog:disable` can't turn off a user-level
   setting: it only clears the project's own, and warns that the user-level one still applies.
3. On a ticket branch (e.g. `ACME-5722-normalized-profiles`), run `/devlog:ticket`. The first time, it creates the
   ticket; after that, it shows where you left off.
4. Work. Mention todos, questions and ideas as you go (see [Capturing items](#capturing-items)).
5. When you stop, run `/devlog:park` with an optional note.

For a ticket's design spec see [The design spec](#the-design-spec) (`/devlog:design`, `/devlog:ask`); for code
reviews, [Reviews](#reviews) (`/devlog:review`).

## A typical day

**Starting.** Open a session in the repo. If hooks are enabled there, the resume point for the branch's ticket is
loaded automatically from the local files (the hook doesn't sync); either way, `/devlog:ticket` syncs and shows it
with the open items. In a repo whose branches don't carry ticket keys, set a default once (see [Tickets without ticket
branches](#tickets-without-ticket-branches)), or pass the key: `/devlog:ticket ACME-5731`.

**Working.** Talk normally. When you say "I still need to add the migration", the assistant records it and ends its
reply with `→ T4 (inferred)`. Prefixes make it explicit: `q: are intervals ever 15-min?` → `→ Q2`. Close items in
plain words: "the column type is done" → `→ T1 ✓`; "Q2: always hourly" closes it with the answer.

**Asking for work.** "Implement T16" or "find out how quotes load profiles" (or `/devlog:delegate …`) goes to the
implementer or the analyst agent, with a brief built from the ticket and the spec sections the work cites. You get
its report, and a log entry records it. Before marking an item done on the strength of it, the assistant verifies
the result in the files (see [Delegating work](#delegating-work)).

**Design.** `/devlog:design how should we cache profiles?` (or the same in plain words) goes to the ticket's
architect, which lays out options; you decide, and it records the decision in the spec. `/devlog:ask` answers from
the spec.

**Reviewing.** `/devlog:review run` reviews the change with Claude Code's code-review (plus a spec check when the
ticket has a spec) and turns the findings into a checklist. Step through them one at a time, each with a recommended
resolution you accept, dismiss or override (queue, won't fix, defer); queued ones are fixed together when you say
`implement`.

**Switching machines or trying something risky.** `/devlog:checkpoint` saves the resume point, logs it and syncs,
but leaves the ticket active.

**Switching tickets.** `/devlog:park` the current one, check out the other branch, `/devlog:ticket`.

**Side work on another ticket.** Put the key in front of a capture and it goes to that ticket without switching:
`DL-1 todo: handle spaces in plugin paths` → `→ DL-1 T9`. `/devlog:status DL-1` shows it from anywhere.

**Stopping.** `/devlog:park "was about to decide entity vs service validation"`. The assistant rewrites the resume
point from the conversation, marks the ticket parked, logs it, and syncs. Ending the session doesn't sync; anything
not synced yet stays on disk and goes up with the next sync.

**Next day, other machine.** Start a session and run `/devlog:ticket`: it pulls the devlog repo (when it has a remote
and the network is up) and shows the resume point you wrote. Code changes travel only if you pushed them; devlog
leaves the code repo's git to you (see [Code repos are yours](#code-repos-are-yours)).

## Commands

| Command | Does | Changes files |
|---|---|---|
| `/devlog:ticket [KEY]` | Start or resume a ticket (default: the branch's). On a new ticket in a workspace with a Jira site, fills in the title and a short description from Jira when an Atlassian MCP tool is available (see [Jira lookup](#jira-lookup)). Shows title, the resume point's summary, open items, rollups of the reviews not closed, and a one-line read-only synopsis of the code repo's git state, with a warning when you're not on the ticket's branch. Makes it the session's current ticket, recorded in scratch under the session ID (`session-<id>.ticket`) so `/devlog:status` shows it. On a done ticket, shows it and asks whether to reopen it; if not, it doesn't become current. | Creates the ticket on first use; sets `active`; fills in an empty `branch:`; reopening logs a `note` entry |
| `/devlog:start [KEY]` | Alias for `/devlog:ticket` | As `/devlog:ticket` |
| `/devlog:import [KEY] <path>` | Create a ticket from an existing document tracking it (progress notes, a plan with checkboxes), or add the document's open items to a tracked ticket. The document itself is never changed. | Creates or appends to the ticket; logs an `import` entry; syncs |
| `/devlog:design [KEY] [path \| sync [scope] \| accept \| plan \| delete <entry> \| request]` | Work on the ticket's design spec through the architect: seed it from an existing design document, get proposed changes or options for a request, record your decision, compare the spec with the code (`sync`, optionally limited to a section or topic) and record the divergences you keep, mark the spec accepted (`accept`), turn it into implementation tasks in Todo (`plan`), delete a mistaken `D`, `V` or qa entry on your word (`delete`), or (no argument) show its outline, status, latest decisions, open questions, open findings and planned item counts. After every design change, proposes matching changes to the planned tasks. See [The design spec](#the-design-spec). | The architect writes `spec/` only after you decide (or when seeding); planned Todo items are written only when you accept them in the dialog; logs `spec` / `decision` / `plan` entries (a delete, a `note`); syncs after seeding, merging or planning |
| `/devlog:ask [KEY] <question>` | Ask the architect about the ticket's design; it answers from the spec, the decisions and the code | Appends to `spec/qa.md` |
| `/devlog:review [KEY] [run [target] [level] \| import <source> \| refresh [Rn] \| next \| mode step\|focus [Rn] \| grok [Rn] \| list [Rn] \| Rn.m … \| status [Rn] \| implement \| post [Rn] \| close [Rn] [reason] \| reopen Rn \| Rn.m <decision> \| reply Rn.m: <text>]` | Track a code review as a checklist: run code-review (and the architect's spec check) or import a PR's comments, a file or pasted text; step through the findings and decide each (step mode), or pick them by ID, discuss them and have them fixed at once (focus mode, `mode focus`); implement the queued batch through the implementer agent; for a PR review, record the resolving commits and your replies (verbatim), post the replies (`post`, behind a permission prompt) and pick up the reviewer's answers (`refresh`: a new round reopens the finding, a thread the reviewer resolved marks it fixed); close a review you're done with, so its rollup line leaves the status views. No argument: step through the open findings, each with a recommended resolution, decided in plain words. See [Reviews](#reviews). | Writes `reviews/R<n>-….md` and the rollup line in `ticket.md` (checked off on close); defer adds an `F` item; logs `review` / `delegated` entries; syncs after run, import, a refresh that changed something, and post. The batch agent edits code, never git state; only `devlog-post.sh` writes to GitHub |
| `/devlog:delegate [KEY] [implement \| analyze] <request \| Tn …>` | Hand code work to the implementer agent or an investigation to the analyst, with a brief built from the ticket files (named Todo items, Where I am, and the spec sections and decisions the items cite, quoted). Shows the agent's report, checks off items it verifiably finished, and passes spec conflicts to you. See [Delegating work](#delegating-work). | Saves the brief in scratch; logs a `delegated` entry; checks off done items (a partial one gets a note); no sync. The implementer edits code, never git state; the analyst changes nothing |
| `/devlog:implement [KEY] <request \| Tn …>` | Alias for `/devlog:delegate implement` | As `/devlog:delegate` |
| `/devlog:park [note]` | Rewrites **Where I am** (see [The resume point](#the-resume-point)), marks the ticket `parked`, logs a park entry, syncs | Yes |
| `/devlog:checkpoint [note]` | Like park, but the ticket stays `active`; logs a checkpoint entry | Yes |
| `/devlog:done [KEY] [note]` | Finish a whole ticket, on your word only. Lists its open items and asks once (close anyway, move open follow-ups to the inbox, or cancel); then marks it `done <date>`, adds a closing line and your note to **Where I am**, logs a `done` entry and syncs. It stops being the session's current ticket. See [Finishing a ticket](#finishing-a-ticket). | Yes |
| `/devlog:status [KEY \| all]` | Read-only view of one ticket (the summary paragraph of Where I am, open items by section (Todo, Questions, Ideas, then Follow-ups last), rollups of the reviews not closed, open inbox count, and, when the ticket has `spec/`, a Design section: `spec: <draft \| accepted DATE> · <latest D ID or no decisions> · planned <n> open, <m> done` (the planned part only when there are planned items), then up to five lines for the open qa entries, the spec's Open points and the open vetting findings, in that order, and `+N more`), or one line per ticket with open counts (with `· design N open` when it has open design lines; done tickets collapsed into one `Done: KEY, KEY` line per workspace) plus each workspace's open inbox items, under the same code repo synopsis as `/devlog:ticket` (once, for the current repo). `devlog.sh status` renders the view before the skill runs, and a small model relays it, so it costs no tool calls; with no argument it shows the session's current ticket as `/devlog:ticket` (or `/devlog:done`) recorded it in scratch under the session ID, else the repo's (branch or `devlog.ticket`). Session files are tiny; ones older than 30 days are pruned whenever one is written | No |
| `/devlog-pane` | Show or hide the status pane beside the chat; a hide is remembered for new sessions. See [Status pane](#status-pane). | No |
| `/devlog:enable` | Turn on the assistant persona for this project: sets `"outputStyle": "devlog:assistant"` in its `.claude/settings.local.json`, where `/output-style` saves it (a plugin can't run `/output-style` itself, so this edits the setting directly). Takes effect from your next message, or after `/clear` if it doesn't. | Creates or edits `.claude/settings.local.json`, keeping its other keys |
| `/devlog:disable` | Turn the persona off for this project: removes `outputStyle` from `.claude/settings.local.json`, and warns when `.claude/settings.json` or `~/.claude/settings.json` still sets one, which then shows through. Takes effect as for enable. | Edits `.claude/settings.local.json` |
| `/devlog:capture [KEY] <type> <text>` | Explicit capture; types `todo`/`t`, `q`, `fu`, `idea`/`i`; optional ticket key first. For sessions without the persona. | Yes |
| `/devlog:sync` | Commit, then pull and push if possible | Commits |
| `/devlog:configure [KEY PATH]` | Show or change locations; can move existing data | Config file; optionally moves directories |
| `/devlog:help [question]` | Answers from this manual | No |

The script behind them, `<plugin>/scripts/devlog.sh`, also runs on its own from a terminal; `devlog.sh` with no
arguments prints its usage.

### Status pane

A pane beside the chat shows the `/devlog:status` view for the session's current ticket (the same `devlog.sh status`
text, under the code repo synopsis for the project directory the session started in) and keeps it current, at no
cost in tokens or tool calls. It refreshes at session start, after tool calls that could write and after skills
(throttled to about once a second, so a burst of calls runs the script once), after a `/devlog:*` command, when a
turn ends, when it is drawn with a view older than 5 seconds, and when you show it. It only reads.

- `/devlog-pane` hides or shows it. A hide (or closing the pane with its close mark) is remembered, so new sessions
  don't open it until you run `/devlog-pane` again.
- Its header is the code repo synopsis (repository, branch, state, path; see
  [Code repos are yours](#code-repos-are-yours)); a path too long for the pane has its higher-level directories cut to
  one letter each, from the top down, until it fits.
- Follow-ups are left out; `/devlog:status` still lists them.
- The Design section's lines show as items, labelled `Q` (an open question, with its time), `Open point` or the
  finding's `V` ID; its heading count includes the lines past the cap (`+N more`).
- Opened unasked at session start, it is placed only on a terminal of 144 columns or more (110 once you've opened it
  yourself); `/devlog-pane` places it at any width.

The toggle is `/devlog-pane`, not `/devlog:pane`: commands a plugin registers from its hooks module can't carry the
plugin prefix.

## Capturing items

Captures only happen with the assistant persona on (`/devlog:enable`). Every capture is acknowledged
on one line at the end of the reply, so you always see what was recorded.

**Explicit**: always recorded.

| You write | Becomes |
|---|---|
| `todo: …` | Todo `T` |
| `q: …` or `question: …` | Question `Q` (`ask: Dana` added when you name someone) |
| `fu: …` or `follow-up: …` | Follow-up `F` |
| `idea: …` | Idea `I` |
| "note that…", "add a question…" | Whatever type fits |

**Inferred**: recorded from your own plain statements when the type is unambiguous, and marked `_(inferred)_`.

| You say | Becomes |
|---|---|
| "I still need to…", "I have to remember to…" | Todo |
| "I should ask Dana whether…" | Question, `(ask: Dana)` |
| "we should probably… later", "after this ticket…" | Follow-up |
| "I wonder if…", "might be worth…" (musing, not asking Claude) | Idea |
| "I already did X", "X is fixed" (matches an open item) | Checks it off; nothing new added |

Never inferred as new items: questions you ask Claude (it answers them), hypotheticals, anything in code or tool
output, subagent reports, Claude's own suggestions. When unsure, it records nothing and doesn't ask; say it explicitly
instead.

**Closing items**: the assistant also checks off an item (ticket or inbox) itself when it's clearly done: your words
or the session's events settle it (the work was built and committed, the question was answered). A subagent's report
counts once the assistant has checked the actual files or commits. It says why: `→ T6 ✓ (documented in MANUAL
"Registering the plugin")`. When it's unsure, it asks you to confirm. A whole ticket is done only when you say so, with `/devlog:done` (see
[Finishing a ticket](#finishing-a-ticket)).

An idea is a bare line while open (`- I3 text`, no checkbox); once settled it is closed in place like any other item,
`- [x] I3 text → became T9`, and no longer shown or counted as open.

**Corrections**: "drop Q3" deletes it. "Q3 is a follow-up" moves it (new F ID). "Q3: always hourly" closes it with
the answer and logs it.

**Inbox item to a ticket**: "move N2 to DL-1" moves an open inbox item to that ticket, as an idea unless you give
the kind ("N2 is a DL-1 follow-up", "move N2 to DL-1 as a todo"). It gets the next ID there with `(from inbox N2)`,
and the inbox entry is closed as `→ moved to DL-1 I3` (N2 is never reused). The ticket may be in another workspace
than the inbox, for an item captured in the wrong place; both data repos change. The ticket must already exist.

**Deleting a mistaken entry**: entries are history and normally stay (closed items, superseded decisions, the
append-only `log.md` and `qa.md`). When one is simply a mistake, say so, naming it: "delete D7", "delete that qa
entry, I gave the wrong idea number", "remove the last log entry", "delete R1.4". It is deleted whole, only on your
explicit word, never as a tidy-up; when it's unclear which entry you mean, Claude asks.

- Ticket and inbox items go as with "drop Q3" (planned items too). `log.md` entries, reviews and findings are deleted
  by the main session; `spec/` entries (`D`, `V`, qa) by the architect, through `/devlog:design delete <entry>` or
  the same plain words.
- If anything refers to the entry (a later decision superseding it, a planned item's refs, a finding `from:` it, a
  follow-up naming a finding), nothing is deleted yet: you get the list, and say "delete anyway" (the references
  stay as they are) or how to change them. Nothing is rewritten on its own.
- Deleting a decision undoes nothing else: spec.md text applied for it stays unless you say otherwise.
- Deleted IDs are never reused: deleting a `spec/` entry, a review or a finding logs a `note` entry (`deleted D7
  (spec/decisions.md): …`), and numbering counts it. Dropped ticket items and deleted log entries aren't logged.

**Another ticket**: start the capture with its key (`DL-1 q: …`, `fu for DL-1: …`). It goes to that ticket, the
current ticket stays as it is, and the acknowledgement includes the key (`→ DL-1 Q2`). The ticket must already exist.

**No current ticket** (no key from the branch or `devlog.ticket`, nothing picked): items go to the inbox of the code
repo's workspace (see [Workspaces](#workspaces)) with `N` IDs.

## The ticket files

Each workspace (or the single `DEVLOG_DIR`) has this layout:

```
<workspace>/
  README.md              formats and ID rules (the reference Claude reads)
  index.md               one line per ticket: status and title
  inbox.md               items not tied to a ticket
  tickets/<KEY>/
    ticket.md            Where I am, Todo, Questions, Follow-ups, Ideas, Reviews
    log.md               append-only journal
    reviews/             one checklist per review, R1-<date>-<slug>.md, ... (see Reviews)
    spec/                design spec, owned by the architect (see The design spec)
      spec.md            the design as currently intended
      decisions.md       your decisions and divergences, D1, D2, ...
      qa.md              questions to the architect and its answers
      vetting.md         what vetting a divergence found, V1, V2, ...
```

- **IDs** are per ticket and per type (`T1`, `Q1`, …), never reused. Closed items stay, checked, with a short
  resolution; dropped items are deleted. Any other entry is deleted only on your word (see [Capturing
  items](#capturing-items), "Deleting a mistaken entry").
- **Where I am** is the resume point; see [The resume point](#the-resume-point).
- **A description**, optional: a short paragraph of plain prose between the header lines and `## Where I am`.
  `/devlog:ticket` writes it from Jira for a new ticket (see [Jira lookup](#jira-lookup)); otherwise write it by hand
  if you want one. Status views don't show it.
- **log.md** gets an entry for each park, checkpoint, ticket finished, import, decision, answered question, delegated
  task (including an implemented review batch), review run or imported, spec seeded from a document, and
  implementation plan applied (kinds: `note`, `decision`, `answer`, `delegated`, `park`, `checkpoint`, `done`,
  `import`, `spec`, `plan`, `review`). It records nothing about the code repo's git state.
- **The `branch:` header** in `ticket.md` names the ticket's code branch. It's recorded only when the branch is the
  ticket's (it starts with the key, or carries no key and the repo's `devlog.ticket` is the key), so a ticket started
  or imported from `main` or another ticket's branch gets an empty one. `/devlog:ticket` fills an empty one in when run
  on the ticket's branch, and warns when you're on a different branch from the recorded one. Edit or empty the line by
  hand if it's wrong; empty means no warning.
- Everything is plain markdown; edit by hand whenever you like. Keep the section headings and item forms from
  `README.md` so the tools can find things.

### The resume point

**Where I am** in `ticket.md` is a summary paragraph of one or two lines (what's in flight, the next step), a blank
line, then the detail: how far the work got, the thread of thought and why, known gaps and caveats that aren't items,
and your notes in your words. The detail is as long as later context needs; open items aren't repeated there (Todo,
Questions and Follow-ups hold them). An open decision (options being weighed, a call waiting on you or someone else)
is recorded as a Question item rather than prose there, so status shows it with the other items. `/devlog:ticket`,
`/devlog:status` and the status pane show only the summary; ask for more ("more detail", "where was I exactly") and
the assistant answers from the detail. The assistant keeps it current as work is done (a delegated result, a
decision, an item closed, a change of thread), quietly and without a sync; `/devlog:park` and `/devlog:checkpoint`
rewrite it whole and sync.

### Importing an existing document

A ticket already under way often has its own notes: a progress doc, a plan with checkboxes, a scratch file.
`/devlog:import ACME-6000 ~/notes/progress.md` (or "import ~/notes/progress.md into ACME-6000"; without a key, the
repo's ticket) brings it in:

- **Where I am** is written from the document's current state and next step. Open tasks become todos, open questions
  questions (keeping who to ask), deferred work follow-ups, speculative notes ideas.
- Completed work becomes no items; it's summarised in one `import` entry in `log.md`, which names the source path.
- A new ticket is created as `/devlog:ticket` would, titled from the document if it has a title. A ticket already
  tracked is never overwritten: items are appended with the next free IDs, and the proposed **Where I am** replaces
  the existing one only if you agree.
- `ticket.md` gets a `source: <path>` header line. The document itself is never changed, moved or deleted.
- Anything it can't classify confidently is left out and listed at the end, not guessed. Add those by hand or with a
  capture.
- An architecture or design document (a spec, a design doc, an ADR) isn't a status document: bring it in with
  `/devlog:design <path>` instead (see [The design spec](#the-design-spec)).

### Finishing a ticket

A ticket is finished only on your word: `/devlog:done` (the current ticket), `/devlog:done ACME-5722 shipped in 4.2`,
or plain words asking to close it. The assistant never closes one on its own judgement.

- **Open items first.** If Todo, Questions or Follow-ups still have open items, it lists them and asks once: **Close
  anyway** (they stay in `ticket.md` as they are), **Move follow-ups to inbox** (each open follow-up becomes an inbox
  item with the next `N` ID, `(from ACME-5722 F2)`, and is closed in the ticket as `→ moved to inbox N7`), or
  **Cancel**. Ideas don't count. With nothing open, there's no question.
- **Closing** sets `status: done <date>` in `ticket.md` and its `index.md` line, adds `Done <date>: <your note>` at
  the end of **Where I am**, appends a `done` entry to `log.md`, and syncs. The ticket stops being the session's
  current ticket; captures go to the inbox until another one is current.
- **Afterwards**, `/devlog:status all` lists done tickets on one `Done: KEY, KEY` line per workspace;
  `/devlog:status <KEY>` still shows the ticket in full, with its done status. At session start on its branch, the
  resume context says in one line that the ticket is done.
- **Reopening.** `/devlog:ticket <KEY>` on a done ticket shows it and asks whether to reopen it. Reopen sets it back
  to `active`, logs a `note` entry (`reopened`) and makes it current; otherwise it's only shown.

## The design spec

A ticket can have a design spec in `tickets/<KEY>/spec/`, owned by the **architect**, a subagent that ships with the
plugin (`agents/architect.md`). The architect proposes; you decide. It drafts spec changes and lays out options with
trade-offs, but writes a decision only when you've made it, and only edits the spec's meaning to apply one.

| File | Holds |
|---|---|
| `spec.md` | The design as currently intended, free-form. Suggested sections: Context and goals, Design, Interfaces and data, Open points. A `status:` line says `draft` or `accepted <date>`; a `source:` line names the document it was seeded from, if any. |
| `decisions.md` | The history: your decisions, `D1`, `D2`, … (never reused): title, date, decision, reason, alternatives considered. A replaced decision stays, marked `superseded by Dn`. Decisions taken from a seeded document are marked with its `source:`; divergences are marked `divergence`. |
| `qa.md` | Append-only log of questions to the architect: time, question, answer, references. An answer the spec doesn't settle is marked `open`, with options if it has some. An entry made by mistake can be deleted on your word ("delete that qa entry"). |
| `vetting.md` | What vetting a divergence found (the findings), `V1`, `V2`, … (never reused): time, the divergence it came from, what's affected, why it's a problem, and a status (`open`, `resolved`, `dismissed`). |

The exact formats are in `templates/workspace/README.md`, which new workspaces get as their `README.md`; the
architect knows them either way.

**Seeding from an existing document.** `/devlog:design ~/docs/profiles-architecture.md` (no spec yet) copies the
document into `spec.md` faithfully, restructured only lightly, with a `source:` line; decisions it states explicitly
become `D` entries marked with the source. The original is never changed, moved or deleted, and from then on `spec/`
is the place to edit. If the ticket already has a spec, nothing is overwritten: the architect proposes how to merge
the document and you decide.

**Design requests.** `/devlog:design caching for profile loads` (or "what are the options for caching profile
loads?") gets proposed spec changes and/or options. Nothing is written until you answer ("go with B", "yes, but
per account"). Then the same architect applies the agreed edits and writes a `D` entry, and the ticket's `log.md`
gets a `decision` entry naming it.

**Questions.** `/devlog:ask are intervals ever 15-minute?` (or "what does the spec say about intervals?") gets an
answer grounded in the spec, citing sections and `D` IDs, plus the code where relevant; the question and answer are
appended to `qa.md`. When the spec doesn't settle something, the answer says so and is marked `open`. Open answers
don't become ticket items by themselves; capture one explicitly if you want it.

**`/devlog:design` with no argument** shows the spec's status and outline, its latest decisions, its open questions,
its open findings, and how many planned items are open and done.

**Plan and code.** The spec is your plan, not a rule; you diverge from it in the code when you choose. spec.md always
describes the design as currently intended, and decisions.md keeps the history. When you keep a divergence, it's
recorded as a `D` entry marked `divergence` with your reason and what was planned, superseding the planned decision
(or naming the spec section it changes when no decision covered it), and spec.md is updated to the new intent. A
divergence you state ("I went with an in-process cache instead of Redis, because there are only two instances") is
recorded the same way. When an answer from `/devlog:ask` finds the code and the spec differ, it says so, with both
references and whether a recorded divergence covers it, but records nothing.

**Syncing the spec with the code.** `/devlog:design sync` (or "reconcile the spec with the code") has the architect
walk the spec section by section against the code and classify each point as as planned, diverged or not built yet.
`/devlog:design sync caching` limits the walk to matching sections, which helps with large specs. It writes nothing
and replies with counts, then each divergence numbered, with the spec and code references, the proposed `D` entry and
spec edit, and a request for your reason (a guess, if offered, is labelled). Answer per item: `1 accept, reason: two
instances only; 2 reject`. Accepting records the divergence; rejecting means the code is wrong and the plan stands,
and nothing is written. Not-built-yet items are listed briefly; they aren't errors. The report itself isn't logged;
accepted divergences get a `decision` entry.

**Vetting and findings.** After recording any divergence, from a sync or one you stated, the architect traces what
assumed the old plan: other spec sections, decisions, open questions, and code depending on the changed thing. It
reports concrete problems (a broken invariant, an interface that no longer fits, unbuilt work designed around the old
shape, a contradicted decision) with references, and records each as a finding in `vetting.md`, `V1`, `V2`, …; if it
finds nothing it says so in one line and writes nothing. It never fixes code, and changes the spec for knock-on
effects only when you decide, though it may offer options. Settle findings in plain words: "V2 dismissed,
intentional", "V1 resolved by D6". Findings don't become ticket items unless you say so. (The file isn't called
`findings.md` because Claude Code blocks subagents from writing files named `FINDINGS*`, `REPORT*`, `SUMMARY*` or
`ANALYSIS*.md`.)

**Accepting the spec.** A spec starts as a draft (`status: draft` in spec.md, seeded or new). When it's complete and
you're happy with it, accept it: `/devlog:design accept`, or in plain words ("the spec is good, accept it"). The
status becomes `accepted <date>` and `log.md` gets a `decision` entry (no `D` entry). Later design changes don't
undo it; they get the re-plan check below instead.

**From spec to plan.** `/devlog:design plan` (or "plan the implementation from the spec") has the architect propose
an ordered list of implementation tasks, each one line sized for a Todo item, citing what it implements (spec
sections and `D` IDs), with dependencies noted only where they matter. It reads the code first: work already built
as the spec describes is listed as already in the code instead of proposed, and points the spec doesn't settle yet
are listed as not planned. It writes nothing. On a draft spec, `plan` says so and offers to mark it accepted first.
You see the numbered tasks, then a dialog: **Accept all**, **Cancel**, or edits in the free-text box ("drop 3, merge 4
and 5, add a task for X, reword 2: …"); the list is revised (by the architect when an edit needs design judgement)
and shown again until you accept or cancel. A question there is answered and the dialog shown again. Accepted tasks
are appended to **Todo** with the next free `T` IDs, a `plan` entry is logged, and the workspace syncs:

```
- [ ] T16 Add in-process profile cache (spec §Design > Caching; D5)
- [ ] T17 Invalidate the cache on profile import (spec §Design > Invalidation; D3; needs T16)
```

These are **planned items**: the trailing refs mark them. They are ordinary todos otherwise: the assistant's todo
list, closed when done like any other. Todos you capture by hand are **unplanned**, and planning never touches them.
Running `plan` again when planned items exist proposes changes to them, not a second set.

**Keeping the plan in step.** You can go back to the architect at any point during implementation to refine, rework
or replace parts of the design. Every design change (a decision, a divergence you state or keep from a sync or a
review, a spec edit) is recorded first as usual; then the architect checks the planned items against it and proposes
task changes, each shown with old → new text:

- **refine**: an open item reworded in place, same ID
- **replace**: the open item is closed as `→ superseded by T21 (D6)` and the new task added after it
- **drop**: the open item is no longer needed; it's closed as `→ dropped (D6)`, not deleted
- **add**: a new task; rework of a done item is a new task citing it (`(was T14; D6)`), since done items are never
  reopened or edited

A dialog follows: **Accept**, **Skip** (leave the items as they are), or edits in the free-text box. Accepted changes
are applied to `ticket.md` and noted in the design change's `decision` entry. When no planned item is affected you
see one line saying so, and nothing else. Nothing changes in Todo without your accept. After editing spec.md by
hand, run `/devlog:design plan` to bring the planned items in step. The item forms are in the workspace README
("Planned items").

Sync and vetting run only when you ask or record a divergence, never from park, checkpoint, ticket or hooks.

**The architect and your code.** It reads the code repo to compare the spec with it, but it can't change code or run
git: it has no shell, and it writes only inside `spec/` (plus the scratch directory). Planned items in `ticket.md`
are written by the main session, once you accept them.

**Sessions.** The architect is spawned once per ticket per session and reused for later `/devlog:design` and
`/devlog:ask` calls, so it keeps the conversation's context. In a new session it starts fresh and rebuilds from
`spec/`, `ticket.md` and `log.md`, so nothing depends on it remembering. The main session never edits `spec/`;
edit it by hand whenever you like.

## Delegating work

`/devlog:delegate` (or plain words: "implement T16 and T17", "find out why the import is slow") hands code work or an
investigation to one of two subagents that ship with the plugin. The main session never edits code itself; quick
questions about the code it still answers directly.

| Agent | For | Can |
|---|---|---|
| implementer (`devlog:implementer`) | code changes: planned or other Todo items, a request, a review batch | Edit the code repo and run its linter and tests. Read-only git only; no dependency changes, no lint, test or CI config changes, no weakened tests |
| analyst (`devlog:analyst`) | why something behaves as it does, where something is used, options, impact of a change | Read the code, run read-only commands and existing tests. Changes nothing; answers with `path:line` and spec refs, and says what it couldn't determine |

`/devlog:delegate implement T16` or `/devlog:delegate analyze <question>` picks the agent. Without the word it's
inferred from the request (change, fix, add → implementer; investigate, explain, find, compare → analyst), and you're
asked when it's unclear.

**The brief** is built from the files at the time, never from memory: your request verbatim, the Todo items you
named, the ticket's title and Where I am, the code repo and scratch paths, any constraints you gave, and, when the
ticket has a spec, the **design context**: each spec section and `D` entry the named items cite, quoted verbatim (a
superseded decision is followed to the current one), the status of the items they `need`, and the spec's path and
status. With a spec but no refs, it points the agent at the spec. The brief is saved in the scratch directory as
`brief-<KEY>-<YYYYMMDD-HHMM>.md` and passed to the agent in full.

**The result.** You see the agent's report as it wrote it. The implementer's has one line per item (`done`,
`partial`, `failed` or `skipped`), any spec conflicts, the lint and test commands with their results (failures
included) and the files changed; the analyst's has the answer, the evidence and what's still open. A `delegated`
entry in `log.md` records the agent, the items and outcomes, lint and tests, the files and the brief's path. An item
reported done is checked off only once the assistant has checked the change in the files, and it says why (`→ T16 ✓
(cache in src/cache/profile.ts:12; tests pass)`); a partial one stays open with a short note on what's left. Several
items in one delegation go to one implementer, in order, respecting `needs`. Nothing syncs; it goes up with the next
sync. Without a tracked ticket it still works, with no ticket context, and logs nothing.

**Spec conflicts.** The implementer follows the spec. When it can't (following it is impossible, clearly wrong for
the code as it is, or needs a design decision the spec doesn't settle), it doesn't depart from it silently: it does
what it can without contradicting the spec, leaves the rest undone, and reports the conflict with the spec reference,
what the code needs instead, and the options. You decide: keep the code's way, which is a divergence recorded through
`/devlog:design` (vetted, then the re-plan check), or follow the spec, and the implementer continues with that
instruction. Neither the assistant nor the agent makes that choice.

**Follow-ups.** Your answer to an agent's question, spec conflict or skipped item, or a follow-up question on the same
investigation ("what about X?"), goes back to the same agent in the same session, so it keeps its context and
finishes what it left; a review batch's implementer is resumed the same way. Agent IDs aren't stored anywhere: in a
new session, or once the agent is gone, a fresh one starts from the saved brief plus the earlier report and your
answer, and you're told so. A new task always gets a fresh agent.

## Reviews

`/devlog:review` keeps each code review of a ticket as its own checklist in `tickets/<KEY>/reviews/`, so you can work
through the findings at your own pace, across sessions, and decide each one. Reviews are numbered `R1`, `R2`, … per
ticket; the findings in R1 are `R1.1`, `R1.2`, …. Each review has a rollup line under **Reviews** in `ticket.md`,
kept current, which `/devlog:ticket` and `/devlog:status` show until you close the review:

```
- R1 code-review of current diff (2026-11-23): 9 findings · 3 open · 2 queued · 1 implemented · 2 fixed · 1 won't fix → reviews/R1-2026-11-23-diff.md
```

**Running a review.** `/devlog:review run [target] [level]` runs Claude Code's built-in code-review on the target (the
current diff by default, or a PR number, branch or path) at the level you give (`low` … `max`; as with
`/code-review`, no level reuses your last one). If the ticket has a spec, the architect checks the same change
against it at the same time and reports where the code diverges from the spec or settles something the spec doesn't,
with no recorded decision. Both sets of findings go into one checklist; spec findings are marked `source: architect`.
`--fix` and `--comment` aren't passed on: fixing goes through the batch, and nothing is posted. The architect records
nothing from a review; keeping a divergence it points out is a decision you make (below).

**Findings a decision already settles.** Code-review sees only the change, not the spec, so it may flag something
you already decided on purpose. On a run with a spec, once code-review is done, the architect vets its findings
against the current decisions. A finding a `D` entry explicitly settles (it objects to the very choice the decision
made, or to a consequence the decision accepts) is still recorded, but with the status `dismissed by architect:
settled by D4 — <reason>`, and isn't stepped through. Anything arguable stays open for you. The run's summary lists
them (`Dismissed by architect: 2 (R1.3 by D4, R1.6 by D2)`) and the rollup line counts them (`2 dismissed by
architect`), so you can look; `reopen R1.3` puts one back in the step-through, and any decision you give it by ID
replaces the architect's. Imported reviews aren't vetted.

**Importing a review.** `/devlog:review import 42` (or `#42`, or a PR URL) reads the PR with read-only `gh`
(`devlog.sh pr-import`: GraphQL queries and GETs, never a mutation): one finding per unresolved review thread, with
the reviewer, the location (`(outdated)` when the code under it has changed) and its `ref:`, plus review bodies and
conversation comments that ask for a change or a question, as `where: PR` findings. Left out: resolved threads,
threads whose last comment is yours (counted as already answered), bare approvals and "see comments" bodies, your own
comments, and bots that raise no issue. Review bots such as Greptile are recognised by login (`by:
@greptile-apps[bot]`); their threads are findings like anyone's, and their summary comment adds only what none of
their inline threads already says. Running `import 42` again while that PR's review is open refreshes it (see
"Rounds" below); a closed review is left alone and a new one started. Threads that raise one issue (a teammate and a review bot on the same bug) are linked rather than
merged: the later ones get `same as R3.2` on their `where:` line, keep their own words, and are decided together. A
file path (saved `/code-review` output, a reviewer's notes) or pasted text works too. The source is never changed,
and importing never posts anything to GitHub.

Both log a `review` entry and sync the workspace. Each finding records where (`path:line`), the problem in the
source's words, the severity if the source gave one, the source, and a status.

**A PR review is the ledger for answering it.** Findings imported from a PR may also carry `ref:` (the GitHub thread
and root comment, or the review or conversation comment, it came from), `commit:` (the code commit that resolved
it, or several: `commit: 875a5ac, 1f2e3d4`), `reply:` (the reply to post, in your words verbatim; a draft you
asked for waits as `reply-draft:` until you approve it) and `posted:` (the posted comment's URL once it's out).
`posted:` is tracked apart from the status, so a finding can be decided `fixed` and still be waiting for its reply.
**Rounds.** Review on a PR goes back and forth, and the review file follows it. `/devlog:review refresh [Rn]` reads
the PR in the review's header again (read-only); it also runs on its own when a step-through of a PR review starts
and before `post`'s dry run, but never between findings. New threads and comments become new findings. On a thread
the review already has, a comment from someone else after the last one its finding holds (the root, its folded
replies and your replies) starts a new round: your posted reply is kept as a round record (`round 1: <the reply as
posted>`, `round 1 posted: <URL>` and `round 1 commit: <the commits it covered>`; a reply you made on GitHub
directly is recorded the same way, without the commit line), the new comments
are added verbatim as `reply @who: …` lines, fresh empty `reply:` and `posted:` follow, and the finding is reopened
as `open: reviewer replied <date> · was <earlier status>`, so the next step-through shows it again, with the whole
exchange in its Comment block. That holds for any earlier decision: a deferred finding comes back too, and its `F`
item stays open in the ticket (deciding the finding another way asks what to do with it). A finding reopened while
its reply was still unposted keeps that reply but is held back from posting until you've decided it again. A
thread someone other than you resolves on GitHub marks its finding `fixed: thread resolved on GitHub by @who` (if
it was still open, queued or implemented; a decided finding keeps its status). Earlier rounds are history and are
never posted again; only the current `reply:` is. A thread you never replied to is checked against the comments
the finding holds too, so a reviewer's follow-up before your first reply reopens it as well.

The file lives in the workspace and syncs with it. `commit:` is the one place devlog writes a code repo's git state
(see [Code repos are yours](#code-repos-are-yours)); devlog itself never commits or pushes code. The format is in
`templates/workspace/README.md` ("PR reviews").

**Stepping through.** `/devlog:review` (or `next`) presents one open finding at a time (a PR review by severity: bugs
and blockers, then rule violations, then suggestions and nits, then any other severity words alphabetically, then
findings without a severity; others by number; findings linked with `same as` come together, as one decision): a
header line (ID, severity, source, `path:line`, position), the comment as written (the finding's `problem:` quoted
word for word, with a PR thread's later replies, then its `fix:` if any, never trimmed), a short plain-words synopsis,
enough context to follow it without remembering anything (what the code does there, why it matters, a few lines of
code when they help), and a recommended resolution with a brief reason, worked out from the code. This recommendation
is the one place devlog offers an opinion. Last comes the batch synopsis: how many findings are queued, which files
they touch, a rough size, and any interactions between them (same function, order dependence, one fix covering
another). The presentation is written out in full, not cut down to a sentence or two, and it ends Claude's turn:
there's no dialog. You answer in plain words: "accept" applies the recommendation, "dismiss" (with a reason if you
like) dismisses it, and anything else is read as a decision from the table below; a question is answered and the
finding waits for your decision. "Stop", or turning to something else, stops stepping. Each finding is read fresh with
`devlog.sh review-next`, and a hook adds a short protocol card to the context with it (the presentation as visible
reply text, since Claude's thinking isn't shown to you, in full detail, ending the turn), so every finding gets the
same treatment however long the review runs. The same plain words work by ID at any time, outside stepping:

| You say | Status |
|---|---|
| "queue it", "queue R1.4: use the existing helper" | `queued`, with your instructions; added to the batch |
| "won't fix, intentional" | `won't fix: intentional`; plain "won't fix" is `won't fix: no reason given`, or, on a PR finding with a recorded reply, the reply as the reason |
| "defer", "R1.3 defer, needs the new API" | a follow-up `F` item naming R1.3 is added to the ticket; status `deferred → F4` (`deferred → F4: needs the new API` with a reason; with none, a recorded reply is the reason) |
| "dismiss, not reachable" | `dismissed: not reachable` |
| "R1.2 fixed" | `fixed` (only ever on your word). In a PR review, "R3.2 fixed in 4e1f0c2" also records `commit: 4e1f0c2`; plain "R3.2 fixed" offers the latest commits on the finding's files (read-only `git log`) and asks you which, if any. A commit you give either way also records `reply: Fixed in {commit}` when the finding has no reply or draft yet. On a finding that already has a commit, "fixed in <hash>" asks whether to add it or replace it |
| "R3.2 also fixed in 1f2e3d4" | a later commit for a fix that missed something (the PR isn't rebased during review): appended, `commit: 875a5ac, 1f2e3d4`. If R3.2's reply was already posted, a follow-up round opens: the posted reply becomes a round record and the new reply is `Also in {commit}`, citing only the commits added since; the next post sends it |
| "answer only", "R3.4 answered" | `answered`: a PR finding settled by a reply alone, no code change |
| "R3.2 defer" on a reopened finding that was deferred | `deferred → F4` again, keeping its open `F` item; any other decision asks what to do with the `F` item |
| "skip" | stays `open`; offered again once the rest of the run is through |
| "R3.5 same as R3.2", "unlink R3.5" | links the two into one group (or unlinks it); decided together from then on |
| "reopen R1.3", "unqueue R1.4" | back to `open` (also for a finding dismissed by the architect) |
| "delete R1.4, pasted twice", "delete R2" | the finding (or the whole review) is deleted and a `note` logged; only on your word |

Without an ID, a decision applies to the finding just shown, and the next one follows (in step mode). Findings aren't ticket items
unless you defer them. On a spec finding, keeping the code as it is ("R1.5: keep Redis, because …", or accepting a
recommendation to keep it) is a divergence: it goes to the architect through `/devlog:design` like any decision.

**Step mode and focus mode.** Stepping through as above is **step mode**: after each decision the next finding
comes up at once, and fixes are queued for a batch. When you'd rather take findings one at a time, jump around and
fix as you go, switch the review to **focus mode** ("focus mode", or `/devlog:review mode focus`; "step mode" or
`mode step` switches back). In focus mode nothing advances on its own: `grok` (or `list`) shows the findings table
(below; it works in step mode too), and you pick findings by ID ("R3.4", "let's look at R3.4 and R3.7"), each presented
in full the same way (through `devlog.sh review-show`, with a focus-mode protocol card from the hook), followed by
an open-ended discussion for as long as you like. Decide one or several in one message ("R3.4 queue, R3.7 won't fix:
intentional"); each is acknowledged and Claude stops there. "Fix R3.4 now" or "implement R3.4 and R3.7" sends just
those to the implementer at once, with what the discussion concluded as your instructions; the result is recorded
like a batch's (`implemented (unverified)`, failed, skipped). Queue and `implement` still work. In focus mode one
implementer does all of the review's fixes in a session, resumed each time, so it keeps the context of the earlier
ones. A switch takes effect from the next finding: decisions made and the batch stay as they are. The mode is saved
in the review file's header (`mode: step` or `mode: focus`), so it holds across sessions and machines. A review
from `run` starts in step mode; an imported one (a PR, a file, pasted text) starts in focus mode, since answering a
PR review means recording commits and replies finding by finding. Either can be switched.

**Answering a PR review.** A reply is your words only: `reply R3.2: <text>` records the text exactly as you typed
it, line breaks included, and that form is your approval; Claude echoes it back verbatim as a receipt and never
rewords it. A finding you decide won't fix or defer without a reason takes its reply as the reason (joined to one
line), whether the reply was recorded before the decision or after it; a reason you gave is never replaced. Claude drafts a reply only when you ask ("draft a reply for R3.2"), as `reply-draft:`, which becomes
`reply:` only when you approve it; nothing is ever taken as a reply from a discussion. The one default: giving a finding's commit ("R3.2 fixed in <hash>", or
answering which commit after "R3.2 fixed") on a finding with no reply or draft yet records `reply: Fixed in {commit}`,
echoed back like any reply; a reply or draft already there is kept. Write `{commit}` in a reply to
cite the finding's commits; it's filled in when the reply is posted, as plain hashes (GitHub links them) joined as
prose (`875a5ac`, `875a5ac and 1f2e3d4`, `a, b and c`), and a reply with `{commit}` but no `commit:` waits. After a
round, `{commit}` cites only the commits added since the round's reply was posted (all of them if none was).
`/devlog:review post [Rn]` (or "post the replies") first refreshes the review (above), then runs a dry run of
`scripts/devlog-post.sh`: it checks that your local HEAD is the PR's head on GitHub (read with `gh pr view`; no
fetch: if you're ahead, push first; if the PR is ahead, pull first) and that every commit of each finding about to
post is in HEAD's history, then lists each reply with its full text and where it goes. When you say yes, the real
run asks for your permission (it is deliberately outside the skill's allowed tools), posts with your own `gh`
login, and writes each reply's URL to its `posted:` line as soon as it's out. It posts only replies (`reply:`,
never a draft) of decided findings (fixed, won't fix, answered, deferred or dismissed) not yet posted: a reply in the
thread for an inline comment, a PR comment for a review body or conversation comment. An open, reopened, queued or
implemented (unverified) finding's reply is held back, and the dry run says why. It
stops if GitHub says you have a pending review on the PR (submit or discard it first). It never resolves a
teammate's thread; a review bot's threads only when you ask (`--resolve-bot-threads`). It never pushes, pulls or
commits. During a `/devlog:review` run, a guard hook refuses any other GitHub write from Claude's shell (`gh pr
comment`, `review`, `merge`, `close` and `edit`, any `gh issue` command, `gh api` calls that aren't GETs, GraphQL
mutations). The run lasts from the `/devlog:review` command (or Claude starting the review skill for your words)
through your plain replies, until you start another command or skill; outside it, `gh` calls pass untouched.

**Implementing the batch.** Nothing queued is fixed until you say `implement` (or "implement the batch"). Then the
implementer agent (see [Delegating work](#delegating-work)) gets the queued findings with their locations and your
instructions, plus the design context when the ticket has a spec, makes the fixes, and runs the project's linter and
relevant unit tests, which it finds from the repo (package.json scripts, Makefile, CLAUDE.md, CI config); in focus
mode, "fix R3.4 now" does the same for just the findings you name. It reports
per finding what it changed, plus the lint and test results, failures included, and any spec conflicts, which come
to you as in delegation. It never commits, pushes or switches branches. The brief is saved in scratch. Fixed findings become `implemented (unverified)` with its note and the
results; a failed fix stays queued, a skipped one goes back to open, each with the reason. Say "R1.2 fixed" when
you've checked. A `delegated` entry in `log.md` records the batch. The main session never fixes findings itself.

**Closing a review.** Once you're done with a review (the PR merged, the rest left as is), `/devlog:review close R1
[reason]` (or "R1 is done, close it") checks its rollup line off in place, `- [x] R1 … · closed 2026-12-01: PR
merged`, so `/devlog:ticket`, `/devlog:status` and the pane stop showing it, and `/devlog:review` stops picking it as
the current review. Nothing else changes: the review file and its findings' statuses stay as they are, and you can
still name it (`next R1`, `R1.3 fixed`). If findings are still open or queued, a dialog asks first. `reopen R1` brings
it back. Both log a `review` entry; only on your word.

**The findings table.** `/devlog:review grok [Rn]` (also `list`, and any request to view or list a review's
findings, unless you ask for another format) shows every finding of the review as a plain-text table in a code
block: a header row, space-justified columns, one finding per line, no borders, sorted by severity (the
step-through's tiers, for every review) then ID number. `devlog.sh review-table` renders it, so the alignment is
exact. A PR review's table has ID, SEVERITY, STATUS (`open`, `queued`, `implemented`, `fixed`, `answered`, `won't
fix`, `deferred`, `dismissed`, `dismissed by architect`, `reopened`), REPLY (`none`, `draft`, `recorded`, `held` for a
reply that cites `{commit}` before there is a `commit:`, `posted`), COMMIT (the resolving commit, or blank; with
several, the first and a count, `875a5ac +1`) and
SYNOPSIS (the finding's title); any other review's table has the same without REPLY and COMMIT. The open count and
the batch line follow it.

```
ID    SEVERITY    STATUS    REPLY     COMMIT   SYNOPSIS
R3.2  bug         fixed     posted    4e1f0c2  Retry loop never stops on 4xx
R3.5              open      none               Structural notes on the change
R3.1  suggestion  answered  recorded           Export the helper from the barrel?
```

`/devlog:review status [Rn]` shows the counts (closed reviews as one `Closed:` line). The review file format is in `templates/workspace/README.md`
("Reviews"). Files are named `R<n>-<date>-<slug>.md` partly because Claude Code blocks subagents from writing files
named `REPORT*`, `SUMMARY*`, `FINDINGS*` or `ANALYSIS*.md`; the main session writes them anyway.

## Working across machines

Each data repo (workspace) is plain git and syncs on its own. Syncing is manual: it happens only when a command syncs,
namely `/devlog:ticket`, `/devlog:park`, `/devlog:checkpoint`, `/devlog:done`, `/devlog:import`, `/devlog:design` (after seeding or
merging), `/devlog:review` (after run and import) and `/devlog:sync`. Hooks never sync, and ending a session doesn't
either. Every sync commits locally first. Pull and push happen only when **both** hold:

1. that repo has an `origin` remote, and
2. `1.1.1.1` answers a ping within 2 seconds.

Each workspace gets one sync line (prefixed with the workspace name when there are several) saying what happened:

| Line | Meaning |
|---|---|
| `sync: up to date with origin` | Nothing to commit, pull or push. |
| `sync: committed, pulled, pushed` | Whichever of these happened, in that order (e.g. `sync: committed, pushed`, `sync: pulled`). `pushed` alone means earlier local commits went up. |
| `sync skipped: no origin remote` / `sync skipped: offline …` | Pull and push skipped; prefixed `committed; ` when a local commit was made. The commits wait for the next sync. |
| `sync: [committed; ]fetch failed` / `push failed` / `rebase … conflicted …` | A failure; local commits are kept. |

**Before switching machines**, run `/devlog:checkpoint`, `/devlog:park` or `/devlog:sync`. Otherwise the other
machine won't see the latest changes until you sync on this one. Nothing is lost: uncommitted edits stay on disk, and
the next sync here commits them as `devlog: leftover changes`.

Pull is fetch + rebase. If the rebase conflicts, it's aborted, the local commit is kept, and the sync line says so;
resolve by hand in the data repo (`git pull --rebase`, fix, `git rebase --continue`). `log.md` and `inbox.md` use
git's `union` merge, so appends made on two machines at once merge without conflict.

**Adding a remote** (you manage these): `git -C ~/devlog remote add origin <url>`, then `/devlog:sync`.
**Second machine**: clone the data repos and the plugin repo, add the same workspaces there
(`devlog.sh workspace add …` on an existing clone just registers it), set `devlog.workspace` / `devlog.ticket` in code
repos that need them, then register the plugin (see [Registering the plugin](#registering-the-plugin)).

## Workspaces

A workspace is a separate data repo with its own remote, for keeping kinds of work apart: say personal projects in
`~/devlog` pushing to your own GitHub, and work for an employer in `~/devlog-work` pushing wherever that work
belongs. Nothing from one workspace is ever written into another, so dropping one (leaving a job) means deleting one
directory and one config entry, with no trace in the others or their history.

**Routing by ticket prefix.** Each workspace lists the ticket prefixes it owns; a key with any other prefix goes to the
default workspace. Because routing follows the key, not the repo you're in, `DL-1 todo: …` typed in a work session
still lands in the personal workspace.

| Ticket | Goes to |
|---|---|
| `ACME-5722`, `OPS-12` | the workspace listing `ACME` / `OPS` |
| `DL-1`, anything else | the default workspace |

**Inbox items** (no ticket) go to the code repo's workspace: its `devlog.workspace` git config if set, else the
default. Set it once per clone in work repos so stray work thoughts land in the work inbox:

```
git -C ~/src/acme-app config devlog.workspace work
```

**Setting up.** In the config file:

```
WORKSPACE_personal=~/devlog
WORKSPACE_work=~/devlog-work
PREFIXES_work=ACME OPS
DEFAULT_WORKSPACE=personal
```

or with the script (`/devlog:configure workspace …` does the same with confirmation steps):

```
devlog.sh workspace add personal ~/devlog                # existing repo: just registered
devlog.sh workspace add work ~/devlog-work ACME OPS     # new path: repo created and seeded
devlog.sh workspace default personal
devlog.sh workspace prefixes work ACME OPS
devlog.sh workspace jira work acme.atlassian.net        # optional; see Jira lookup below
devlog.sh workspace for ACME-5722                       # → work
devlog.sh workspace                                     # list
```

The first workspace added becomes the default. With no `WORKSPACE_` entries, devlog uses the single `DEVLOG_DIR` repo
as before; a `DEVLOG_DIR` environment variable overrides workspaces for that run.

**What you see.** Resume output lists the workspaces and says which one the current ticket is in; `/devlog:status all`
groups tickets by workspace; sync prints one line per workspace. Commands and captures are otherwise unchanged.

**Dropping a workspace.** `/devlog:configure workspace remove work` unregisters it and, if you confirm, deletes the
directory. Its remote copy, if any, is yours to delete. Also unset `devlog.workspace` in code repos that pointed at
it. Separation is per ticket, not per sentence: if a personal ticket's notes mention work by name, that text stays
where it is.

**Permissions.** Add each workspace's path to the `permissions` block in `~/.claude/settings.json`
([Registering the plugin](#registering-the-plugin)), or edits there prompt every time.

### Jira lookup

A workspace can name the Jira site its tickets live on, so that `/devlog:ticket` fills in a new ticket's title and a
short description from the Jira issue:

```
JIRA_work=acme.atlassian.net
```

or `devlog.sh workspace jira work acme.atlassian.net` (`devlog.sh workspace jira work` clears it; `/devlog:configure
workspace jira …` does the same). The keys looked up are those whose prefix the workspace lists (`ACME-5722`,
`OPS-12` above); keys routed to it only as the default, and workspaces without a site (the personal one), are never
looked up. `devlog.sh jira-site ACME-5722` prints the site a key would use, or nothing.

- **It needs an Atlassian MCP server** added to Claude Code (Atlassian's official remote server or a community one);
  devlog doesn't install or configure one. The skill looks for a tool that fetches a Jira issue by key, whatever the
  server calls it, searching the deferred tools if none is loaded, and passes the site where the tool asks for its
  site or cloud ID.
- **The first lookup may prompt**: Claude Code asks permission for the MCP tool, and the server may ask you to sign
  in to Atlassian. Allow the tool in your settings to stop the prompt.
- **It's only on creation**: resuming a tracked ticket never calls Jira, and nothing is synced back to Jira.
- **It never blocks a ticket**: with no tool, a failed call or an unknown key, the ticket is created as without a
  site (title from the branch name), with one `Jira lookup skipped: …` line.
- The description is cut to at most three lines of plain prose; the full issue stays in Jira.

## Configuration

### Settings

| Key | Meaning | Default |
|---|---|---|
| `DEVLOG_DIR` | The data repo when no workspaces are configured | `~/devlog` |
| `DEVLOG_SCRATCH` | Scratch directory for temporary files | `${XDG_CACHE_HOME:-~/.cache}/devlog` |

Precedence, highest first: **environment variable**, **config file**, **default**. Use the config file normally; use
an environment variable for a one-off override (e.g. `DEVLOG_DIR=/tmp/try claude`).

The config file is `~/.config/devlog/config` (or `$XDG_CONFIG_HOME/devlog/config`, or `$DEVLOG_CONFIG`). It holds
`KEY=value` lines; `~/` is expanded; nothing else is, and the file is never executed.

```
DEVLOG_DIR=~/notes/devlog
DEVLOG_SCRATCH=/tmp/devlog-scratch
```

Edit it by hand, or use the script (from a terminal, or via `/devlog:configure`):

```
devlog.sh config                          # show effective values and their sources
devlog.sh config set DEVLOG_DIR ~/notes/devlog
devlog.sh config unset DEVLOG_SCRATCH     # back to the default
```

Workspaces have their own keys and commands; see [Workspaces](#workspaces).

`config set` only records the path. To move existing data as well, use `/devlog:configure`, which asks before moving
anything.

### Tickets without ticket branches

A repo whose branches don't start with a ticket key (a personal project on `main`, say) can name its ticket in git
config, once per clone:

```
git -C ~/src/claude-devlog config devlog.ticket DL-1
```

A key on the branch still wins; `devlog.ticket` is the fallback. It lives in the clone's `.git/config`, so it's never
committed and needs setting on each machine. Ticket keys don't have to come from Jira: anything shaped
`LETTERS-NUMBER` works. Remove it with `git config --unset devlog.ticket`.

### Scratch directory

Temporary files the plugin or its subagents produce (diffs, briefs, intermediate output) go here, never in the code
repo or the data repo. Anything in it can be deleted at any time. `devlog.sh scratch <name>` creates and prints a
subdirectory.

### Registering the plugin

The plugin repo's location isn't a devlog setting: Claude Code finds the plugin through the marketplace entry in
`~/.claude/settings.json`. Per machine, merge into that file:

```json
"extraKnownMarketplaces": {
  "devlog-local": { "source": { "source": "directory", "path": "/absolute/path/to/claude-devlog" } }
},
"enabledPlugins": { "devlog@devlog-local": true },
"permissions": {
  "additionalDirectories": ["~/devlog", "~/devlog-work", "~/.cache/devlog"],
  "allow": [
    "Read(~/devlog/**)", "Edit(~/devlog/**)",
    "Read(~/devlog-work/**)", "Edit(~/devlog-work/**)",
    "Read(~/.cache/devlog/**)", "Edit(~/.cache/devlog/**)"
  ]
}
```

The `permissions` part stops a prompt on every capture; leave it out to approve writes one by one. If you move the
data or scratch directory, update these paths too.

Merging means adding these keys alongside what's already in the file. Keep existing marketplaces and plugins, and if
`permissions` already exists, add to its arrays rather than replacing them. A file that isn't valid JSON is ignored
entirely, which disables every user-level setting and plugin, so check it after saving:

```
jq . ~/.claude/settings.json > /dev/null && echo valid
```

Per machine:

- `path` is the absolute location of the plugin repo on that machine (e.g. `/Users/<you>/src/claude-devlog` on macOS,
  `/home/<you>/src/claude-devlog` on Linux). Use the full path rather than `~`. It must not contain spaces: the
  skills run `bash ${CLAUDE_PLUGIN_ROOT}/scripts/devlog.sh` unquoted so their `allowed-tools` rules match, and a
  space splits that path into separate words.
- The `~/...` permission paths work unchanged on both systems. They must match `DEVLOG_DIR` and `DEVLOG_SCRATCH` if
  you changed those.

Start a new session afterwards; `/devlog:help` is a quick check that the plugin loaded.

The plugin loads in place from that directory: edits to it take effect at the next session start or after
`/reload-plugins`.

### Moving things

- **A workspace**: `/devlog:configure workspace move <name> <new path>` offers to move it, re-registers it, and shows
  the permission lines to update.
- **Single data repo** (no workspaces): `/devlog:configure DEVLOG_DIR <new path>` offers to move it, records the setting, and shows the
  permission lines to update. By hand: `mv`, `devlog.sh config set DEVLOG_DIR <new>`, update permissions.
- **Scratch**: same, with `DEVLOG_SCRATCH`. The old directory can simply be deleted.
- **Plugin repo**: `mv` it, update the `devlog-local` path in `~/.claude/settings.json`, restart Claude Code. A session
  running while it moves loses the plugin until restart.

## How it works

| Piece | File | Role |
|---|---|---|
| Output style | `output-styles/assistant.md` | Replaces Claude Code's coding-first framing in the main session with the tracker persona and capture rules. Subagents don't inherit it, so delegated coding works normally. `/devlog:enable` and `/devlog:disable` switch it per project. |
| Agents | `agents/*.md` | The architect (`architect.md`, `devlog:architect`) owns each ticket's design spec; spawned by `/devlog:design`, `/devlog:ask` and `/devlog:review`. The implementer (`implementer.md`) makes code changes, spawned by `/devlog:delegate` and `/devlog:review implement`; the analyst (`analyst.md`) investigates read-only, spawned by `/devlog:delegate`. |
| Skills | `skills/*/SKILL.md` | The `/devlog:*` commands. Each is a short instruction set Claude follows, calling the script for anything mechanical. |
| Script | `scripts/devlog.sh` | Config, workspaces and prefix routing, ticket-key parsing, ticket creation, git commit/pull/push per workspace, resume context, the read-only code repo synopsis (`repo-state`), the `/devlog:status` view (`status`), the next review finding to step through (`review-next`), findings picked by ID and the open ones listed (`review-show`, `review-list`), the findings table (`review-table`), a PR's review threads and comments for import and refresh (`pr-import`, read-only `gh`), the persona switch (`output-style`). Bash 3.2+, BSD or GNU tools, and `jq` (required: `output-style` edits settings with it, and the SessionStart hook reads its input with it). |
| Posting script | `scripts/devlog-post.sh` | `devlog-post.sh KEY Rn [--dry-run] [--resolve-bot-threads]`: posts a PR review's approved replies, the only GitHub write devlog makes (see [Reviews](#reviews), "Answering a PR review"). Reads the review file itself; checks HEAD against the PR's head and the cited commits against HEAD first; posts only each thread's current round (round records are history) and holds back findings a refresh reopened; writes `posted:` after each reply. Kept out of the review skill's allowed tools (only `--dry-run` is allowed), so every real run asks your permission. Needs `gh`, `git` and `jq`. |
| Hooks | `hooks/hooks.json` | SessionStart: print the resume context into the session, from the local files. It never syncs or touches the network. PreToolUse on Bash (`devlog.sh hook-pre-bash`): refuse commands that write to GitHub through `gh` (`gh pr comment\|review\|merge\|close\|edit`, `gh issue …`, `gh api` with a non-GET method or with fields and no `--method GET`, GraphQL mutations), parsed from the command string as defence in depth; `devlog-post.sh` makes its own calls out of its sight. PostToolUse on Bash (`devlog.sh hook-post-bash`): after a `review-next` that printed a finding, add its step-through protocol card to the context; after a `review-show` (focus mode), its focus-mode card. |
| Status pane | `hooks/pane.tsx` (named under `modules` in `hooks/hooks.json`) | A hooks module that runs `devlog.sh status --session=<id>` from the plugin's own folder and draws the result in a pane; `/devlog-pane` toggles it. See [Status pane](#status-pane). |
| Templates | `templates/` | `ticket.md` for new tickets; `workspace/` seeds a new workspace repo (README, index, inbox, `.gitattributes`). |

**Current ticket**: the key at the start of the branch name (`ACME-5722-…` → `ACME-5722`), else the repo's
`devlog.ticket` git config, unless `/devlog:ticket KEY`
picked another for the session.

**Division of labour**: the script does everything deterministic (git, paths, parsing). Claude does everything that
needs judgment (writing the resume point, recognising captures, choosing the item type). Ticket edits are ordinary
file edits by Claude, which is why the permission rules above matter.

**Hooks are optional.** The command hooks print the resume summary at session start (it doesn't sync) and add the
review step-through's protocol cards (step and focus mode) to the context. `/devlog:ticket` does the start-of-session sync and resume;
`/devlog:park` (or `/devlog:checkpoint`, mid-ticket) does the commit and push. Where hooks are disabled
(`"disableAllHooks": true`, as in some repos' `.claude/settings.local.json`), use those commands and nothing is lost
except the automatic resume summary, the step-through's protocol cards (the review skill still describes the
protocol) and the guard against GitHub writes from Claude's shell (the permission prompt for `devlog-post.sh`
stays).

### Code repos are yours

You manage git in your code repos by hand. devlog never writes their git state into its files: `ticket.md`, `log.md`,
the spec and reviews hold no branch names in prose, commit hashes, uncommitted file lists or ahead/behind counts,
because those go stale. (The `branch:` header in `ticket.md` names the ticket's branch for the mismatch warning; it
isn't state.) The one exception is a PR review's `commit:` lines, which cite the commit that resolved each finding:
citing it is part of answering PR feedback, and a PR isn't rebased during review, so the hashes stay valid. It never changes their git state (commit, push, pull, fetch, stash, reset, switch or create branches) or
offers to, unless you ask. Read-only git (`status`, `diff`, `log`, `show`, `blame`) is fine whenever it helps, with
the result shown in the conversation: `/devlog:ticket` and `/devlog:status` show a short synopsis (`devlog.sh
repo-state`, on lines: `repo:` the repository from the origin remote (owner/name; the directory name and `no origin`
without one), `branch:` the branch name alone (`detached HEAD` when none), `state:` clean or dirty (uncommitted file
count) and up to date, ahead or behind the upstream as of your last fetch, `path:` the repo's local path; it never
fetches) and a `warning:` line when the branch isn't the ticket's, `/devlog:review` reads the change it reviews,
and `/devlog:delegate` checks an agent's result against the diff. The architect reads code files but has no shell;
the implementer edits files but never changes git state; the analyst changes nothing. devlog also reads the branch
name and the `devlog.ticket` / `devlog.workspace` git config to find the ticket and inbox, and its own data repos
still sync when its commands do.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `/devlog:*` commands don't exist | Plugin not registered or enabled on this machine; see [Registering the plugin](#registering-the-plugin), then restart. |
| `/devlog:*` commands fail with `No such file or directory` for a cut-off `devlog.sh` path | The plugin repo's path contains a space. The skills run the script unquoted (so their `allowed-tools` rules match), which needs a path without spaces; move the repo (see [Moving things](#moving-things)). |
| `devlog needs jq, which isn't installed` | Install `jq` (`brew install jq`, `apt install jq`). Until then `/devlog:enable` and `/devlog:disable` change nothing, and the session-start summary uses the project directory instead of the hook's `cwd`. |
| No resume summary at session start | Hooks disabled in this repo, or the branch has no ticket key. Run `/devlog:ticket`. |
| Mentions aren't being captured | Persona not on: `/devlog:enable`, then send another message (or `/clear` if it still isn't on). Or the phrasing was ambiguous; use a prefix. |
| Permission prompt on every capture | Add the `permissions` lines for your data and scratch paths. |
| `[committed; ]sync skipped: no origin remote` | Expected until you add a remote. |
| `[committed; ]sync skipped: offline` | 1.1.1.1 didn't answer (offline, or ICMP blocked). Commits are kept; next sync pushes. |
| The other machine doesn't have the latest ticket state | Nothing has synced since the change; syncing is manual. Run `/devlog:sync` (or park or checkpoint) on the machine that made it, then `/devlog:ticket` or `/devlog:sync` on this one. |
| `rebase … conflicted` | Two machines edited the same lines. Resolve in the data repo by hand, then `/devlog:sync`. |
| `No devlog repo found` / `sync skipped: no git repo at …` | A workspace (or `DEVLOG_DIR`) points somewhere without a git repo. Check `devlog.sh config`; clone it there, or `devlog.sh workspace add` a new path to create one. |
| `warning: on branch X, ticket KEY is on Y` | You're not on the branch recorded in the ticket's `branch:` header. Check out the ticket's branch yourself, or fix or empty that line in `ticket.md` if it's wrong. |
| A ticket landed in the wrong workspace | Its prefix isn't listed where you expected. `devlog.sh workspace for <KEY>` shows the routing; `devlog.sh workspace prefixes <name> …` fixes it. Move the existing ticket directory and its `index.md` line by hand. |
| Commits fail | No git identity on this machine: set `user.name` and `user.email`. |
| `Jira lookup skipped: …` on a new ticket | No Atlassian MCP server is connected (check `/mcp`), you declined its sign-in or tool permission, or the key doesn't exist on the workspace's Jira site (`devlog.sh jira-site <KEY>`). The ticket is created anyway; fill in the title by hand. |
