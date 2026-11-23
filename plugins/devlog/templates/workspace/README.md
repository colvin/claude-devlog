# devlog

Working state for tickets, maintained by the `devlog` Claude Code plugin and by hand. Everything here is plain
markdown; edit freely. This repo is one devlog workspace; other workspaces (if any) are separate repos with the same
layout, and ticket keys are routed to them by prefix.

## Layout

```
index.md                  one line per ticket: status and title
inbox.md                  ideas and follow-ups not tied to a ticket
tickets/<KEY>/
  ticket.md               current state: resume point and item lists
  log.md                  append-only dated journal
  reviews/<date>-<name>.md  one checklist per review (later phase)
  spec/                   design notes, owned by the architect agent (later phase)
```

## Item IDs

Items in `ticket.md` carry a per-ticket ID by type, numbered upward and never reused:

| Prefix | Section    | Form                                  |
|--------|------------|---------------------------------------|
| T      | Todo       | `- [ ] T4 text`                       |
| Q      | Questions  | `- [ ] Q2 (ask: who) text`            |
| F      | Follow-ups | `- [ ] F1 text`                       |
| I      | Ideas      | `- I3 text`                           |

Items recorded from conversation rather than an explicit request end with `_(inferred)_`. Closed items stay in
place, checked, with a short resolution: `- [x] Q2 ... → always hourly`. Dropped items are deleted.

Inbox items use the prefix `N` (`N1`, `N2`, ...).

The `branch:` line in a `ticket.md` header is the ticket's code branch, or empty when it isn't known. Nothing here
records a code repo's git state (commits, uncommitted changes); the plugin leaves code repos' git to the user.

## Sync

Commits happen when `/devlog:ticket`, `/devlog:park`, `/devlog:checkpoint`, `/devlog:import` or `/devlog:sync` run,
and at session start and end where the plugin's hooks are enabled. Push and pull happen only when this repo has an
`origin` remote and `1.1.1.1` answers a ping; otherwise the skip is reported in the sync line. The sync line says
what happened (e.g. `sync: committed, pushed`, `sync: up to date with origin`).
