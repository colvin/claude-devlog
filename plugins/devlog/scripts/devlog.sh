#!/usr/bin/env bash
# devlog helper. Portable across macOS (bash 3.2, BSD userland) and Linux (GNU userland):
# no associative arrays, no sed -i, no GNU-only flags. Requires jq (enable/disable and the SessionStart hook).
#
# Usage: devlog.sh <command> [args]
#   config                   show effective settings, workspaces, and where each comes from
#   config get KEY           print DEVLOG_DIR or DEVLOG_SCRATCH
#   config set KEY PATH      record DEVLOG_DIR or DEVLOG_SCRATCH in the config file (does not move anything)
#   config unset KEY         remove DEVLOG_DIR or DEVLOG_SCRATCH from the config file
#   workspace                list workspaces
#   workspace add NAME PATH [PREFIX...]
#                            register a workspace; creates and seeds the repo at PATH if it doesn't exist
#   workspace remove NAME    unregister a workspace (its directory is left alone)
#   workspace default NAME   make NAME the default workspace
#   workspace prefixes NAME [PREFIX...]
#                            set the ticket prefixes routed to NAME (none: clear)
#   workspace jira NAME [SITE]
#                            set the Jira site for NAME's tickets, e.g. acme.atlassian.net (none: clear)
#   workspace for KEY        print the workspace a ticket key belongs to
#   jira-site KEY            print the Jira site for KEY: its workspace's JIRA_ setting, when KEY's prefix is one
#                            listed for that workspace; nothing otherwise
#   dir [--key KEY | --workspace NAME | --path PATH]
#                            print a workspace directory: for a ticket, by name, or for a code repo's inbox
#                            (default: the default workspace)
#   scratch [NAME]           create and print the scratch directory, or a NAME subdirectory of it
#   ticket [path]            print the ticket key for the repo at path (default: cwd): branch prefix,
#                            else `git config devlog.ticket`
#   init-ticket KEY [path]   create tickets/KEY in its workspace if missing; print its directory. Records
#                            the branch at path only if it is KEY's (see `ticket`); on an existing ticket, fills
#                            in an empty `branch:` the same way
#   repo-state [--key KEY] [path]
#                            read-only synopsis of the code repo at path, on lines: repo (origin's owner/name),
#                            branch name, state (clean/dirty, up to date/ahead/behind upstream), local path;
#                            with --key, warn if the branch isn't KEY's recorded branch
#   commit [MESSAGE]         commit all changes in every workspace
#   sync [MESSAGE]           commit, then pull (rebase) and push each workspace that has an origin, when online
#   resume [--nosync] [--key KEY] [path]
#                            sync (unless --nosync), then print resume context for KEY (default: repo ticket); a
#                            done ticket gets one line saying so instead
#   current SESSION [KEY | none [KEY]]
#                            the session's current ticket, kept in scratch as session-SESSION.ticket (SESSION: the
#                            Claude Code session ID). No KEY: print it (a key, `none`, or nothing if not recorded);
#                            KEY: record it; none: record that the session has none, with KEY only if KEY is its
#                            current ticket (recorded, else the repo's). Writes print nothing and prune session
#                            files older than 30 days
#   status [--session=ID] [--key KEY | KEY | all]
#                            read-only view for /devlog:status, in final form: repo-state, then the ticket (Where I
#                            am's summary paragraph, open items, open reviews' rollups, and a Design summary when it
#                            has spec/) and the open inbox count; or, for all, one line per ticket with open counts
#                            (done tickets on one `Done:` line per workspace) plus open inbox items. No KEY: the session's current ticket (see `current`), else the repo's;
#                            either, or --key KEY, is marked as the current ticket (adds repo-state's branch warning)
#   status --paths [--session=ID]
#                            one line: workspaces, scratch, inbox and the current ticket (the session's, else the
#                            repo's)
#   review-next [KEY] [Rn] [--skip=Rn.m,...]
#                            read-only, for /devlog:review next: the next open finding of review Rn (default: the
#                            highest-numbered review not closed with open or queued findings, else the highest not
#                            closed) of KEY
#                            (default: the repo's ticket), with its header line and batch line; with none open, says
#                            so with the batch and rollup lines. Lowest number first; a review imported from a PR by
#                            severity (bugs and blockers, rule violations, suggestions and nits, other severity words
#                            alphabetically, no severity). Findings linked by `same as` print together with a group:
#                            line. --skip leaves those findings out (says so when only they are open). A finding a PR
#                            refresh reopened gets a reopened: line (with whether the F item it was deferred to is still
#                            open). The step-through protocol card comes from the PostToolUse hook (hook-post-bash).
#                            Step mode only: on a review whose header says `mode: focus`, says so and prints no finding
#   review-show [KEY] Rn.m[,Rn.m...]
#                            read-only, for /devlog:review focus mode: the named findings of one review, whatever
#                            their status, each with its header line (an open one with its group's other open
#                            findings, as review-next prints them), then a shown: line and the batch line. Focus mode
#                            only: on a review in step mode (`mode: step`, or no mode: line), says so and prints none.
#                            The focus-mode protocol card comes from the PostToolUse hook
#   review-list [KEY] [Rn]   read-only: the review's mode, then its open findings one line each (ID, severity,
#                            where, title, same as, a status note), in review-next's order, with the batch line
#   review-table [KEY] [Rn]  read-only, for /devlog:review grok and list: every finding of the review as a plain-text
#                            table (header row, space-justified columns, one finding per line, no borders), by
#                            severity tier (review-next's tiers, for every review) then ID number. A PR review (header
#                            `source: import (PR #…`): ID, severity, status, reply (none, draft, recorded, held: waits
#                            for a commit, posted), commit (the first, ` +N` for N more), synopsis (the title); any
#                            other review: ID, severity, status, synopsis. Then the open count, the batch line and
#                            the rollup
#   pr-import [KEY] [Rn] PR | pr-import [KEY] Rn
#                            read-only, for /devlog:review import <PR> and refresh (a number, #N or URL; needs gh):
#                            reads the PR's review threads (GraphQL), review bodies and conversation comments, and
#                            writes the candidates to scratch as pr-KEY-N.md: open threads not yet answered by you
#                            (resolved ones and those whose last comment is yours left out, outdated ones flagged,
#                            bots marked), review bodies with text and others' conversation comments. When KEY has
#                            an open review imported from that PR (or Rn, which must be one; with Rn alone, the PR
#                            in its header), it's a refresh: what the review already has a ref: line for isn't new,
#                            and its threads that changed are listed with what to write: comments posted after the
#                            last one the finding holds, when someone other than you posted one, and threads
#                            someone other than you resolved. Prints the file's header (counts) and path
#   output-style enable|disable [PROJECT-DIR]
#                            set (enable) or remove (disable) "outputStyle": "devlog:assistant" in the project's
#                            .claude/settings.local.json (default: $CLAUDE_PROJECT_DIR, else cwd), keeping its other
#                            keys; disable warns when .claude/settings.json or ~/.claude/settings.json still sets one
#   hook-start               SessionStart hook: resume from local files (no sync, no network)
#   hook-pre-bash            PreToolUse hook on Bash: during a /devlog:review run (the session's latest skill or
#                            slash command is devlog:review), refuse gh commands that write to GitHub (gh pr
#                            comment|review|merge|close|edit, gh issue, gh api non-GET, GraphQL mutations); PR
#                            replies go out only through devlog-post.sh. Outside review runs gh passes untouched
#   hook-post-bash           PostToolUse hook on Bash: after review-next printed a finding, add its protocol card
#                            to the session's context (additionalContext); after review-show printed findings, the
#                            focus-mode card
#
# Settings, highest precedence first: environment variable, config file, default.
#   DEVLOG_DIR      data repo when no workspaces are configured   default: ~/devlog
#   DEVLOG_SCRATCH  scratch for temporary files                    default: ${XDG_CACHE_HOME:-~/.cache}/devlog
# Workspaces (config file only):
#   WORKSPACE_<name>=PATH    a data repo; ticket keys are routed to it by prefix
#   PREFIXES_<name>=ACME OPS ticket prefixes belonging to <name>
#   JIRA_<name>=SITE         Jira site for those prefixes (e.g. acme.atlassian.net); /devlog:ticket looks new
#                            tickets up there when an Atlassian MCP tool is available
#   DEFAULT_WORKSPACE=<name> receives keys with unlisted prefixes (default: first workspace listed)
# A DEVLOG_DIR environment variable overrides workspaces for that run (single repo).
# Config file: $DEVLOG_CONFIG, else ${XDG_CONFIG_HOME:-~/.config}/devlog/config, with KEY=value lines.

set -u

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
CONFIG_FILE="${DEVLOG_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/devlog/config}"
CONFIG_KEYS="DEVLOG_DIR DEVLOG_SCRATCH"
KEY_RE='[A-Za-z][A-Za-z0-9]*-[0-9]+'

# ---------------------------------------------------------------------------------------------------------------
# Config

# Expand a leading ~ (config values are never passed through a shell).
expand_path() {
  case "$1" in
    "~") echo "$HOME" ;;
    "~/"*) echo "$HOME/${1#??}" ;;
    *) echo "$1" ;;
  esac
}

# Last KEY=value line in the config file, with surrounding quotes and whitespace removed. Never sourced.
config_file_value() {
  [ -f "$CONFIG_FILE" ] || return 0
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$CONFIG_FILE" | tail -n 1 |
    sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"
}

default_for() {
  case "$1" in
    DEVLOG_DIR) echo "$HOME/devlog" ;;
    DEVLOG_SCRATCH) echo "${XDG_CACHE_HOME:-$HOME/.cache}/devlog" ;;
  esac
}

# Print "<source>|<value>" for KEY, where source is env, config or default.
resolve() {
  local env_val="" file_val
  eval "env_val=\${$1:-}"
  if [ -n "$env_val" ]; then echo "env|$(expand_path "$env_val")"; return; fi
  file_val=$(config_file_value "$1")
  if [ -n "$file_val" ]; then echo "config|$(expand_path "$file_val")"; return; fi
  echo "default|$(default_for "$1")"
}

r=$(resolve DEVLOG_DIR); DEVLOG_SRC="${r%%|*}"; SINGLE_DIR="${r#*|}"
r=$(resolve DEVLOG_SCRATCH); SCRATCH_SRC="${r%%|*}"; SCRATCH="${r#*|}"
unset r

# Rewrite the config file without KEY, then optionally append KEY=VALUE.
config_write() {
  local key="$1" value="${2:-}" dir tmp
  dir=$(dirname "$CONFIG_FILE")
  mkdir -p "$dir" || return 1
  tmp="$dir/.config.$$"
  if [ -f "$CONFIG_FILE" ]; then
    grep -v "^[[:space:]]*$key[[:space:]]*=" "$CONFIG_FILE" >"$tmp" || true
  else
    printf '# devlog settings (see devlog.sh config). KEY=value, ~ allowed, no shell expansion.\n' >"$tmp"
  fi
  [ -n "$value" ] && printf '%s=%s\n' "$key" "$value" >>"$tmp"
  mv "$tmp" "$CONFIG_FILE"
}

# ---------------------------------------------------------------------------------------------------------------
# Workspaces. With none configured (or DEVLOG_DIR set in the environment) there is one, named "default".

ws_configured_names() {
  [ -f "$CONFIG_FILE" ] || return 0
  sed -n 's/^[[:space:]]*WORKSPACE_\([a-z0-9_]*\)[[:space:]]*=.*/\1/p' "$CONFIG_FILE" | awk '!seen[$0]++'
}

# WS_MODE, when set (by cmd_status, which never changes the config), saves re-reading the config on every call.
WS_MODE=""
ws_mode() {
  if [ -n "$WS_MODE" ]; then echo "$WS_MODE"
  elif [ "$DEVLOG_SRC" = env ] || [ -z "$(ws_configured_names)" ]; then echo single; else echo multi; fi
}

ws_names() {
  if [ "$(ws_mode)" = single ]; then echo default; else ws_configured_names; fi
}

ws_exists() { ws_names | grep -qx "$1"; }

ws_dir() {
  if [ "$(ws_mode)" = single ]; then echo "$SINGLE_DIR"; else expand_path "$(config_file_value "WORKSPACE_$1")"; fi
}

ws_prefixes() {
  [ "$(ws_mode)" = single ] && return 0
  config_file_value "PREFIXES_$1" | tr ',' ' ' | tr '[:lower:]' '[:upper:]'
}

# The Jira site set for a workspace (JIRA_<name>), as a bare host; empty if none.
ws_jira() {
  [ "$(ws_mode)" = single ] && return 0
  config_file_value "JIRA_$1"
}

# Reduce a Jira site as given (https://acme.atlassian.net/, acme.atlassian.net) to its host; fails if it isn't one.
jira_host() {
  local h="$1"
  h="${h#*://}"; h="${h%%/*}"
  printf '%s' "$h" | grep -qxE '[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+' || return 1
  printf '%s\n' "$h" | tr '[:upper:]' '[:lower:]'
}

# The Jira site for a ticket key: set on its workspace, and the key's prefix listed there (not routed by default).
jira_for_key() {
  local prefix name site p
  prefix=$(printf '%s' "${1%%-*}" | tr '[:lower:]' '[:upper:]')
  for name in $(ws_names); do
    for p in $(ws_prefixes "$name"); do
      if [ "$p" = "$prefix" ]; then site=$(ws_jira "$name"); [ -n "$site" ] && echo "$site"; return 0; fi
    done
  done
  return 0
}

ws_default() {
  local d
  if [ "$(ws_mode)" = single ]; then echo default; return; fi
  d=$(config_file_value DEFAULT_WORKSPACE)
  if [ -n "$d" ] && ws_exists "$d"; then echo "$d"; else ws_names | head -n 1; fi
}

ws_for_key() {
  local prefix name p
  prefix=$(printf '%s' "${1%%-*}" | tr '[:lower:]' '[:upper:]')
  for name in $(ws_names); do
    for p in $(ws_prefixes "$name"); do
      [ "$p" = "$prefix" ] && { echo "$name"; return; }
    done
  done
  ws_default
}

# Workspace for a code repo's inbox items: its `devlog.workspace` git config, else the default.
ws_for_path() {
  local w
  w=$(git -C "${1:-$PWD}" config --get devlog.workspace 2>/dev/null)
  if [ -n "$w" ] && [ "$(ws_mode)" = multi ] && ws_exists "$w"; then echo "$w"; else ws_default; fi
}

# Point DEVLOG (used by g and the git helpers) at a workspace.
DEVLOG=""
WS=""
use_ws() { WS="$1"; DEVLOG=$(ws_dir "$1"); }

valid_ws_name() {
  printf '%s' "$1" | grep -qxE '[a-z0-9_]+' && return 0
  echo "invalid workspace name: '$1' (use lowercase letters, digits, _)" >&2
  return 1
}

# ---------------------------------------------------------------------------------------------------------------
# Git and sync

# Never let a sync hang on credential or host-key prompts.
export GIT_TERMINAL_PROMPT=0
: "${GIT_SSH_COMMAND:=ssh -o BatchMode=yes -o ConnectTimeout=5}"
export GIT_SSH_COMMAND

g() { git -C "$DEVLOG" "$@"; }

now() { date '+%Y-%m-%d %H:%M'; }

host() { hostname -s 2>/dev/null || hostname 2>/dev/null || echo unknown; }

is_repo() { [ -d "$DEVLOG/.git" ]; }

# Ticket key for the repo at path: a KEY-123 prefix on the branch name, else the repo's `devlog.ticket` git config.
ticket_from_path() {
  local path="${1:-$PWD}" branch key
  branch=$(git -C "$path" rev-parse --abbrev-ref HEAD 2>/dev/null) || return 0
  key=$(printf '%s\n' "$branch" | grep -oE "^$KEY_RE")
  if [ -z "$key" ]; then
    key=$(git -C "$path" config --get devlog.ticket 2>/dev/null | grep -xE "$KEY_RE")
  fi
  [ -n "$key" ] && printf '%s\n' "$key" | tr '[:lower:]' '[:upper:]'
  return 0
}

ONLINE=""
online() {
  if [ -z "$ONLINE" ]; then
    ONLINE=no
    if command -v ping >/dev/null 2>&1; then
      case "$(uname -s)" in
        Darwin | *BSD) ping -c 1 -t 2 1.1.1.1 >/dev/null 2>&1 && ONLINE=yes ;; # -t: overall timeout, seconds
        *) ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1 && ONLINE=yes ;;              # -W: reply timeout, seconds
      esac
    fi
  fi
  [ "$ONLINE" = yes ]
}

has_origin() { g remote get-url origin >/dev/null 2>&1; }

# Print why sync is not possible, or nothing if it is.
sync_blocker() {
  if ! has_origin; then echo "no origin remote"
  elif ! online; then echo "offline (1.1.1.1 unreachable)"
  fi
}

# Commit everything in DEVLOG. Sets COMMITTED=yes when a commit was made.
COMMITTED=""
commit_all() {
  local msg="${1:-devlog: update ($(host))}"
  COMMITTED=""
  is_repo || return 0
  g add -A >/dev/null 2>&1 || return 1
  if ! g diff --cached --quiet 2>/dev/null; then
    g commit -q -m "$msg" >/dev/null 2>&1 || { echo "commit failed in $DEVLOG"; return 1; }
    COMMITTED=yes
  fi
}

# Fetch and rebase onto origin/<branch> if it exists. Leaves the repo untouched on conflict.
pull() {
  local branch
  branch=$(g rev-parse --abbrev-ref HEAD 2>/dev/null) || return 1
  g fetch -q origin 2>/dev/null || { echo "fetch failed"; return 1; }
  g rev-parse --verify -q "origin/$branch" >/dev/null 2>&1 || return 0
  if ! g rebase -q "origin/$branch" >/dev/null 2>&1; then
    g rebase --abort >/dev/null 2>&1
    echo "rebase onto origin/$branch conflicted; resolve by hand in $DEVLOG"
    return 1
  fi
}

push() {
  g push -q origin HEAD >/dev/null 2>&1 || { echo "push failed"; return 1; }
}

# Does HEAD have commits that origin/<current branch> lacks (or does that branch not exist on origin yet)?
has_unpushed() {
  local branch
  branch=$(g rev-parse --abbrev-ref HEAD 2>/dev/null) || return 1
  g rev-parse --verify -q HEAD >/dev/null 2>&1 || return 1
  g rev-parse --verify -q "origin/$branch" >/dev/null 2>&1 || return 0
  [ "$(g rev-list --count "origin/$branch..HEAD" 2>/dev/null)" != 0 ]
}

# One-line sync status for the current workspace (DEVLOG). What happened, as a comma list:
#   sync: up to date with origin | sync: committed, pulled, pushed (any non-empty subset, in that order)
#   [committed; ]sync skipped: <why>
#   sync: [<what happened>; ]<error>
sync_one() {
  local blocker err done="" before
  if ! is_repo; then echo "sync skipped: no git repo at $DEVLOG"; return 1; fi
  commit_all "${1:-}" || return 1
  [ -n "$COMMITTED" ] && done="committed"
  blocker=$(sync_blocker)
  if [ -n "$blocker" ]; then echo "${done:+$done; }sync skipped: $blocker"; return 0; fi
  before=$(g rev-parse -q --verify HEAD 2>/dev/null)
  err=$(pull) || { echo "sync: ${done:+$done; }$err"; return 1; }
  [ "$(g rev-parse -q --verify HEAD 2>/dev/null)" != "$before" ] && done="${done:+$done, }pulled"
  if has_unpushed; then
    err=$(push) || { echo "sync: ${done:+$done; }$err"; return 1; }
    done="${done:+$done, }pushed"
  fi
  echo "sync: ${done:-up to date with origin}"
}

# Sync every workspace. Single mode prints one bare line; multi mode prefixes each line with the workspace name.
cmd_sync() {
  local name line rc=0
  # Decide online once, in this shell, so each workspace's subshell reuses the answer instead of pinging again.
  for name in $(ws_names); do
    use_ws "$name"
    if is_repo && has_origin; then online || true; break; fi
  done
  for name in $(ws_names); do
    use_ws "$name"
    line=$(sync_one "${1:-}") || rc=1
    if [ "$(ws_mode)" = single ]; then echo "$line"; else echo "$name: $line"; fi
  done
  return $rc
}

cmd_commit() {
  local name rc=0
  for name in $(ws_names); do use_ws "$name"; commit_all "${1:-}" || rc=1; done
  return $rc
}

# ---------------------------------------------------------------------------------------------------------------
# Tickets

# Print the body of a "## Heading" section from a markdown file.
section() {
  awk -v h="## $2" '
    $0 == h { on = 1; next }
    on && /^## / { exit }
    on { print }
  ' "$1"
}

# Drop leading and trailing blank lines.
trim_blank() {
  awk 'NF { started = 1; for (; pending > 0; pending--) print ""; print; next } started { pending++ }'
}

count() { grep -cE "$1" "$2" 2>/dev/null || true; }

upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }

# The branch checked out at path, if it belongs to KEY: its name carries KEY, or it carries no key and the repo's
# `devlog.ticket` is KEY. Anything else (an unrelated branch, detached HEAD, not a repo) prints nothing.
branch_for_key() {
  [ "$(ticket_from_path "$2")" = "$1" ] || return 0
  git -C "$2" symbolic-ref -q --short HEAD 2>/dev/null
  return 0
}

# The branch recorded in a ticket.md header (`branch: X · started: …`); empty if none.
recorded_branch() {
  awk '/^branch:/ { sub(/^branch:[ \t]*/, ""); sub(/[ \t]*·.*$/, ""); print; exit }' "$1" 2>/dev/null
}

# The status recorded in a ticket.md header (`status: done 2026-11-23`); empty if none.
ticket_status() {
  awk '/^## / { exit } /^status:/ { sub(/^status:[ \t]*/, ""); sub(/[ \t]+$/, ""); print; exit }' "$1" 2>/dev/null
}

# Create the ticket if missing. On an existing ticket whose recorded branch is empty, fill it in when the branch at
# path is the ticket's. Never records an unrelated branch.
cmd_init_ticket() {
  local key path="${2:-$PWD}" dir branch esc tmp
  key=$(upper "$1")
  use_ws "$(ws_for_key "$key")"
  if ! is_repo; then echo "workspace $WS has no git repo at $DEVLOG" >&2; return 1; fi
  dir="$DEVLOG/tickets/$key"
  branch=$(branch_for_key "$key" "$path")
  if [ ! -f "$dir/ticket.md" ]; then
    mkdir -p "$dir"
    esc=$(printf '%s' "$branch" | sed 's/[\\&|]/\\&/g') # branch names may hold & or |
    sed -e "s|{{KEY}}|$key|g" -e "s|{{BRANCH}}|$esc|g" -e "s|{{DATE}}|$(now)|g" \
      "$PLUGIN_ROOT/templates/ticket.md" >"$dir/ticket.md"
    printf '# %s log\n\n## %s — created (%s)\n' "$key" "$(now)" "$(host)" >"$dir/log.md"
  elif [ -n "$branch" ] && [ -z "$(recorded_branch "$dir/ticket.md")" ] && grep -q '^branch:' "$dir/ticket.md"; then
    tmp="$dir/.ticket.md.$$"
    awk -v b="$branch" '!done && /^branch:/ { sub(/^branch:[ \t]*/, ""); print "branch: " b " " $0; done = 1; next }
      { print }' "$dir/ticket.md" >"$tmp" && mv "$tmp" "$dir/ticket.md"
  fi
  echo "$dir"
}

# Read-only synopsis of the code repo at path. Never fetches or writes refs, index or config
# (GIT_OPTIONAL_LOCKS=0 stops `git status` refreshing the index). Up to date/ahead/behind is against the last fetch.
#   repo: <origin's repo path, e.g. owner/name>      (no origin: <directory name> (no origin))
#   branch: <branch name> | detached HEAD
#   state: clean | dirty (<n> uncommitted) · up to date with <upstream> | ahead A, behind B of <upstream> | no upstream
#   path: <repo's top-level directory, ~ for $HOME>
#   warning: on branch X, ticket KEY is on Y        (with --key, when the ticket's recorded branch differs)
cmd_repo_state() {
  local path="$PWD" key="" branch dirty up counts line file rec top url
  while [ $# -gt 0 ]; do
    case "$1" in
      --key) shift; key=$(upper "${1:-}") ;;
      *) path="$1" ;;
    esac
    shift
  done
  cgit() { GIT_OPTIONAL_LOCKS=0 git -C "$path" "$@" 2>/dev/null; }
  if ! cgit rev-parse --git-dir >/dev/null; then echo "repo: not a git repo"; return 0; fi
  top=$(cgit rev-parse --show-toplevel) || top=$(cd "$path" 2>/dev/null && pwd) || top="$path"
  if url=$(cgit remote get-url origin) && [ -n "$url" ]; then
    echo "repo: $(origin_name "$url")"
  else
    echo "repo: ${top##*/} (no origin)"
  fi
  branch=$(cgit symbolic-ref -q --short HEAD)
  echo "branch: ${branch:-detached HEAD}"
  dirty=$(cgit status --porcelain | grep -c . || true)
  if [ "$dirty" -eq 0 ] 2>/dev/null; then line="state: clean"; else line="state: dirty ($dirty uncommitted)"; fi
  if [ -n "$branch" ]; then
    if up=$(cgit rev-parse --abbrev-ref '@{upstream}'); then
      if counts=$(cgit rev-list --left-right --count "HEAD...@{upstream}"); then
        set -- $counts
        if [ "$1" -eq 0 ] && [ "$2" -eq 0 ]; then line="$line · up to date with $up"
        elif [ "$2" -eq 0 ]; then line="$line · ahead $1 of $up"
        elif [ "$1" -eq 0 ]; then line="$line · behind $2 of $up"
        else line="$line · ahead $1, behind $2 of $up"
        fi
      fi
    else
      line="$line · no upstream"
    fi
  fi
  echo "$line"
  case "$top" in
    "$HOME") top="~" ;;
    "$HOME"/*) top="~${top#"$HOME"}" ;;
  esac
  echo "path: $top"
  [ -n "$key" ] || return 0
  file="$(ws_dir "$(ws_for_key "$key")")/tickets/$key/ticket.md"
  rec=$(recorded_branch "$file")
  [ -n "$rec" ] && [ "$rec" != "$branch" ] &&
    echo "warning: on ${branch:+branch }${branch:-detached HEAD}, ticket $key is on $rec"
  return 0
}

# The repository an origin URL names: its path on the host (owner/name), or a local remote's directory name.
#   git@github.com:owner/name.git, https://github.com/owner/name, ssh://git@host:22/owner/name.git -> owner/name
origin_name() {
  local u="${1%/}"
  u="${u%.git}"
  case "$u" in
    file://* | /* | .* | [A-Za-z]:[\\/]*) u="${u##*/}" ;;
    *://*) u="${u#*://}"; u="${u#*/}" ;;
    *:*) u="${u#*:}" ;;
  esac
  printf '%s\n' "${u#/}"
}

# ---------------------------------------------------------------------------------------------------------------
# Commands: config, workspace, dir, scratch

valid_key() {
  case " $CONFIG_KEYS " in *" $1 "*) return 0 ;; esac
  echo "unknown setting: $1 (expected one of: $CONFIG_KEYS; workspaces use 'devlog.sh workspace')" >&2
  return 1
}

# Describe the repo at DEVLOG: "git repo, origin URL" / "git repo, no origin" / "NOT a git repo".
repo_state() {
  if is_repo; then
    if has_origin; then echo "git repo, origin $(g remote get-url origin)"; else echo "git repo, no origin"; fi
  else
    echo "NOT a git repo"
  fi
}

cmd_workspace_list() {
  local name def p j
  def=$(ws_default)
  for name in $(ws_names); do
    use_ws "$name"
    p=$(ws_prefixes "$name")
    j=$(ws_jira "$name")
    printf '  %-10s %s%s%s%s (%s)\n' "$name" "$DEVLOG" "${p:+  prefixes: $p}" "${j:+  jira: $j}" \
      "$([ "$name" = "$def" ] && [ "$(ws_mode)" = multi ] && echo '  default')" "$(repo_state)"
  done
}

cmd_config() {
  local sub="${1:-show}" key value env_val mroot settings
  case "$sub" in
    show)
      echo "Config file:    $CONFIG_FILE$([ -f "$CONFIG_FILE" ] || echo ' (not present)')"
      if [ "$(ws_mode)" = single ]; then
        use_ws default
        echo "DEVLOG_DIR:     $DEVLOG ($DEVLOG_SRC), $(repo_state)"
        [ "$DEVLOG_SRC" = env ] && [ -n "$(ws_configured_names)" ] &&
          echo "                (environment override: configured workspaces are ignored this run)"
      else
        echo "Workspaces (ticket prefix → workspace; other prefixes → default):"
        cmd_workspace_list
        [ "$DEVLOG_SRC" = config ] && echo "DEVLOG_DIR:     set in config but unused while workspaces are configured"
      fi
      printf 'DEVLOG_SCRATCH: %s (%s)%s\n' "$SCRATCH" "$SCRATCH_SRC" "$([ -d "$SCRATCH" ] || echo ', not created yet')"
      echo "Plugin root:    $PLUGIN_ROOT"
      mroot=$(cd "$PLUGIN_ROOT/../.." 2>/dev/null && pwd)
      if [ -n "$mroot" ] && [ -f "$mroot/.claude-plugin/marketplace.json" ]; then
        settings="$HOME/.claude/settings.json"
        if grep -qF "\"$mroot\"" "$settings" 2>/dev/null; then
          echo "Marketplace:    $mroot (registered in $settings)"
        else
          echo "Marketplace:    $mroot (path not found in $settings)"
        fi
      fi
      ;;
    get)
      key="${2:-}"; valid_key "$key" || return 2
      case "$key" in DEVLOG_DIR) echo "$SINGLE_DIR" ;; DEVLOG_SCRATCH) echo "$SCRATCH" ;; esac
      ;;
    set)
      key="${2:-}"; value="${3:-}"; valid_key "$key" || return 2
      case "$value" in
        /* | "~" | "~/"*) ;;
        *) echo "path must be absolute or start with ~/: '$value'" >&2; return 2 ;;
      esac
      config_write "$key" "$value" || return 1
      echo "$key=$value recorded in $CONFIG_FILE"
      eval "env_val=\${$key:-}"
      [ -n "$env_val" ] && echo "note: environment variable $key=$env_val is set and takes precedence"
      [ "$key" = DEVLOG_DIR ] && [ -n "$(ws_configured_names)" ] &&
        echo "note: workspaces are configured, so DEVLOG_DIR is unused"
      return 0
      ;;
    unset)
      key="${2:-}"; valid_key "$key" || return 2
      [ -f "$CONFIG_FILE" ] && config_write "$key"
      echo "$key removed from $CONFIG_FILE (default: $(default_for "$key"))"
      ;;
    *) echo "usage: devlog.sh config [show | get KEY | set KEY PATH | unset KEY]" >&2; return 2 ;;
  esac
}

# Create and seed a workspace repo at DEVLOG.
seed_workspace() {
  local t="$PLUGIN_ROOT/templates/workspace"
  mkdir -p "$DEVLOG/tickets" || return 1
  cp "$t/README.md" "$t/index.md" "$t/inbox.md" "$DEVLOG/" && cp "$t/gitattributes" "$DEVLOG/.gitattributes" &&
    : >"$DEVLOG/tickets/.gitkeep" || return 1
  g init -q && g symbolic-ref HEAD refs/heads/main && g add -A &&
    g commit -q -m "Initialize devlog workspace $WS" >/dev/null || { echo "git init/commit failed in $DEVLOG" >&2; return 1; }
}

cmd_workspace() {
  local sub="${1:-list}" name path p
  case "$sub" in
    list) cmd_workspace_list ;;
    for)
      [ -n "${2:-}" ] || { echo "usage: devlog.sh workspace for KEY" >&2; return 2; }
      ws_for_key "$2"
      ;;
    add)
      name="${2:-}"; path="${3:-}"
      [ -n "$name" ] && [ -n "$path" ] || { echo "usage: devlog.sh workspace add NAME PATH [PREFIX...]" >&2; return 2; }
      valid_ws_name "$name" || return 2
      case "$path" in
        /* | "~" | "~/"*) ;;
        *) echo "path must be absolute or start with ~/: '$path'" >&2; return 2 ;;
      esac
      shift 3
      WS="$name"; DEVLOG=$(expand_path "$path")
      if [ -e "$DEVLOG" ] && ! is_repo; then
        echo "$DEVLOG exists but is not a git repo; refusing to seed it" >&2; return 1
      fi
      if ! is_repo; then seed_workspace || return 1; echo "created and seeded $DEVLOG"; fi
      config_write "WORKSPACE_$name" "$path" || return 1
      p=$(upper "$*")
      if [ -n "$p" ]; then config_write "PREFIXES_$name" "$p" || return 1; fi
      [ -z "$(config_file_value DEFAULT_WORKSPACE)" ] && config_write DEFAULT_WORKSPACE "$name"
      echo "workspace $name → $DEVLOG${p:+ (prefixes: $p)}"
      [ "$DEVLOG_SRC" = env ] && echo "note: DEVLOG_DIR is set in the environment and overrides workspaces"
      return 0
      ;;
    remove)
      name="${2:-}"
      ws_configured_names | grep -qx "$name" || { echo "no such workspace: $name" >&2; return 1; }
      p=$(expand_path "$(config_file_value "WORKSPACE_$name")")
      config_write "WORKSPACE_$name" && config_write "PREFIXES_$name" && config_write "JIRA_$name"
      [ "$(config_file_value DEFAULT_WORKSPACE)" = "$name" ] && config_write DEFAULT_WORKSPACE
      echo "workspace $name removed from config; $p was not touched"
      ;;
    default)
      name="${2:-}"
      ws_configured_names | grep -qx "$name" || { echo "no such workspace: $name" >&2; return 1; }
      config_write DEFAULT_WORKSPACE "$name" && echo "default workspace: $name"
      ;;
    prefixes)
      name="${2:-}"
      ws_configured_names | grep -qx "$name" || { echo "no such workspace: $name" >&2; return 1; }
      shift 2
      p=$(upper "$*")
      if [ -n "$p" ]; then config_write "PREFIXES_$name" "$p"; else config_write "PREFIXES_$name"; fi
      echo "prefixes for $name: ${p:-none}"
      ;;
    jira)
      name="${2:-}"
      ws_configured_names | grep -qx "$name" || { echo "no such workspace: $name" >&2; return 1; }
      if [ -z "${3:-}" ]; then config_write "JIRA_$name" && echo "jira site for $name: none"; return; fi
      p=$(jira_host "$3") || { echo "not a Jira site: '$3' (e.g. acme.atlassian.net)" >&2; return 2; }
      config_write "JIRA_$name" "$p" || return 1
      echo "jira site for $name: $p"
      [ -n "$(ws_prefixes "$name")" ] ||
        echo "note: $name has no prefixes, so no ticket key is looked up; set them with 'devlog.sh workspace prefixes'"
      ;;
    *) echo "usage: devlog.sh workspace [list | add NAME PATH [PREFIX...] | remove NAME | default NAME | prefixes NAME [PREFIX...] | jira NAME [SITE] | for KEY]" >&2
      return 2 ;;
  esac
}

cmd_dir() {
  case "${1:-}" in
    --key) ws_dir "$(ws_for_key "${2:-}")" ;;
    --workspace) ws_exists "${2:-}" || { echo "no such workspace: ${2:-}" >&2; return 1; }; ws_dir "$2" ;;
    --path) ws_dir "$(ws_for_path "${2:-$PWD}")" ;;
    "") ws_dir "$(ws_default)" ;;
    *) echo "usage: devlog.sh dir [--key KEY | --workspace NAME | --path PATH]" >&2; return 2 ;;
  esac
}

cmd_scratch() {
  local name="${1:-}" dir="$SCRATCH"
  case "$name" in *..*) echo "invalid scratch name: $name" >&2; return 2 ;; esac
  [ -n "$name" ] && dir="$SCRATCH/$name"
  mkdir -p "$dir" || return 1
  echo "$dir"
}

# ---------------------------------------------------------------------------------------------------------------
# The session's current ticket: one small file per session in scratch, holding a ticket key or `none`.

valid_session() { printf '%s\n' "$1" | grep -qxE '[A-Za-z0-9_-]{16,128}'; }

session_file() { echo "$SCRATCH/session-$1.ticket"; }

# The ticket recorded for a session: a key or `none`; nothing if none is recorded or the session ID is invalid.
session_ticket() {
  local v
  valid_session "${1:-}" || return 0
  v=$(head -n 1 "$(session_file "$1")" 2>/dev/null | tr -d '[:space:]')
  if [ "$v" = none ]; then echo none
  elif printf '%s\n' "$v" | grep -qxE "$KEY_RE"; then upper "$v"; echo
  fi
  return 0
}

cmd_current() {
  local sid="${1:-}" val="${2:-}" only="${3:-}" f cur
  if ! valid_session "$sid"; then
    echo "usage: devlog.sh current SESSION [KEY | none [KEY]] (SESSION: the session ID, got '$sid')" >&2; return 2
  fi
  if [ -z "$val" ]; then session_ticket "$sid"; return 0; fi
  if [ "$val" != none ]; then
    printf '%s\n' "$val" | grep -qxE "$KEY_RE" || { echo "invalid ticket key: $val" >&2; return 2; }
    val=$(upper "$val")
  elif [ -n "$only" ]; then
    cur=$(session_ticket "$sid")
    [ -n "$cur" ] || cur=$(ticket_from_path "$PWD")
    [ "$cur" = "$(upper "$only")" ] || return 0
  fi
  mkdir -p "$SCRATCH" || return 1
  f=$(session_file "$sid")
  if ! { printf '%s\n' "$val" >"$f.$$" && mv "$f.$$" "$f"; }; then
    rm -f "$f.$$"; echo "could not write $f" >&2; return 1
  fi
  find "$SCRATCH" -maxdepth 1 -type f -name 'session-*.ticket' -mtime +30 -exec rm -f {} + 2>/dev/null
  return 0
}

# ---------------------------------------------------------------------------------------------------------------
# Output style: /devlog:enable and /devlog:disable edit the `outputStyle` key that `/output-style` saves in the
# project's .claude/settings.local.json (a plugin can't run /output-style itself). Edited with jq, so other keys and
# nesting are kept (jq rewrites the file with its own formatting).

STYLE_NAME="devlog:assistant"

# have_jq: true when jq is on PATH. JQ_MISSING is the message for commands that can't run without it.
have_jq() { command -v jq >/dev/null 2>&1; }
JQ_MISSING="devlog needs jq, which isn't installed: install jq (e.g. brew install jq, apt install jq)"

# json_edit MODE FILE [KEY [VALUE]]: read FILE (empty or missing: no object yet). mode=get prints KEY's top-level value
# as compact JSON (nothing if absent); mode=set prints the file with KEY set to the JSON value VALUE; mode=del prints
# it with KEY removed. Fails when the file isn't a single JSON object.
json_edit() {
  local mode="$1" f="$2" key="${3:-outputStyle}" val="${4:-null}"
  [ -f "$f" ] || f=/dev/null
  # shellcheck disable=SC2016 # $k, $v and $m are jq variables
  jq -s -r --arg k "$key" --arg m "$mode" --argjson v "$val" '
    if length > 1 or ((.[0] // {}) | type) != "object" then error("not a JSON object") else (.[0] // {}) end
    | if $m == "get" then (if has($k) then .[$k] | tojson else empty end)
      elif $m == "set" then .[$k] = $v
      else del(.[$k]) end' "$f"
}

# Replace FILE's content with the output of `json_edit MODE FILE KEY VALUE`. Written through a temp file, then copied
# over the original (not moved), so its permissions and any symlink are kept.
json_rewrite() {
  local file="$2" tmp rc
  tmp="$(dirname "$file")/.$(basename "$file").$$"
  json_edit "$1" "$file" "${3:-outputStyle}" "${4:-}" >"$tmp"; rc=$?
  if [ $rc -eq 0 ]; then cat "$tmp" >"$file" || rc=1; fi
  rm -f "$tmp"
  return $rc
}

# Always exits 0 (but for usage), since a failing command aborts a skill's injected context.
cmd_output_style() {
  local sub="${1:-}" dir="${2:-${CLAUDE_PROJECT_DIR:-$PWD}}" file cur f v
  local next="takes effect from your next message (or after /clear if it doesn't)"
  case "$sub" in
    enable | disable) ;;
    *) echo "usage: devlog.sh output-style enable|disable [PROJECT-DIR]" >&2; return 2 ;;
  esac
  if [ ! -d "$dir" ]; then echo "No project directory at $dir; nothing changed."; return 0; fi
  if ! have_jq; then echo "$JQ_MISSING; nothing changed."; return 0; fi
  file="$dir/.claude/settings.local.json"
  if ! cur=$(json_edit get "$file" 2>/dev/null); then
    echo "Couldn't read $file as a JSON object; left it unchanged. Edit \"outputStyle\" there by hand, or use /output-style."
    return 0
  fi
  if [ "$sub" = enable ]; then
    if [ "$cur" = "\"$STYLE_NAME\"" ]; then
      echo "devlog persona already on: $file sets outputStyle \"$STYLE_NAME\"; nothing changed."
    elif mkdir -p "$dir/.claude" && json_rewrite set "$file" outputStyle "\"$STYLE_NAME\""; then
      echo "devlog persona on: outputStyle \"$STYLE_NAME\" set in $file${cur:+ (was $cur)}; $next."
    else
      echo "Couldn't write $file; nothing changed. Use /output-style $STYLE_NAME instead."
    fi
    return 0
  fi
  if [ -z "$cur" ]; then
    echo "devlog persona wasn't set in $file; nothing changed."
  elif json_rewrite del "$file" outputStyle; then
    echo "devlog persona off: outputStyle $cur removed from $file; $next."
  else
    echo "Couldn't write $file; nothing changed."
  fi
  for f in "$dir/.claude/settings.json" "$HOME/.claude/settings.json"; do
    v=$(json_edit get "$f" 2>/dev/null) || continue
    [ -n "$v" ] && echo "warning: $f still sets outputStyle $v, which shows through."
  done
  return 0
}

# ---------------------------------------------------------------------------------------------------------------
# Resume and hooks

# Without jq the hook still runs (from $CLAUDE_PROJECT_DIR or the cwd) and says to install it, so a session never
# starts without its resume context.
cmd_hook_start() {
  read_hook_input
  local cwd="" nojq=""
  if have_jq; then cwd=$(hook_field cwd); else nojq=1; fi
  cwd="${cwd:-${CLAUDE_PROJECT_DIR:-$PWD}}"
  local rc=0
  cmd_resume --nosync "$cwd" || rc=$? # never sync or touch the network from a hook
  [ -n "$nojq" ] && printf '\nwarning: %s\n' "$JQ_MISSING"
  return $rc
}

cmd_resume() {
  local cwd="$PWD" nosync="" key="" file name inbox_ws any="" st
  while [ $# -gt 0 ]; do
    case "$1" in
      --nosync) nosync=1 ;;
      --key) shift; key=$(upper "${1:-}") ;;
      *) cwd="$1" ;;
    esac
    shift
  done

  echo "# devlog"
  for name in $(ws_names); do use_ws "$name"; is_repo && any=1; done
  if [ -z "$any" ]; then
    echo "No devlog repo found ($(ws_names | while read -r n; do ws_dir "$n"; done | tr '\n' ' '))."
    echo "Tracking is unavailable this session; see devlog.sh config."
    return 0
  fi
  if [ "$(ws_mode)" = single ]; then
    echo "Devlog dir: $(ws_dir default)"
  else
    echo "Workspaces (ticket prefix → workspace; other prefixes → default):"
    cmd_workspace_list
  fi
  echo "Scratch dir: $SCRATCH"

  [ -n "$nosync" ] || cmd_sync "devlog: leftover changes ($(host))"

  inbox_ws=$(ws_for_path "$cwd")
  echo "Inbox (items without a ticket): $(ws_dir "$inbox_ws")/inbox.md"

  [ -n "$key" ] || key=$(ticket_from_path "$cwd")
  if [ -z "$key" ]; then
    echo "Current ticket: none (no ticket key in the branch or devlog.ticket git config; items go to the inbox)."
  else
    use_ws "$(ws_for_key "$key")"
    file="$DEVLOG/tickets/$key/ticket.md"
    if [ ! -f "$file" ]; then
      echo "Current ticket: $key, workspace $WS (not tracked yet; /devlog:ticket starts it)."
    elif st=$(ticket_status "$file") && [ "${st%% *}" = done ]; then
      echo "Current ticket: none ($key, workspace $WS, is $st; /devlog:ticket $key shows it and offers to reopen it)."
    else
      echo "Current ticket: $key, workspace $WS ($file)"
      echo
      echo "## $key — Where I am"
      section "$file" "Where I am" | grep -v '^<!--.*-->$' | trim_blank
      echo
      printf 'Open items: todo %s, questions %s, follow-ups %s, ideas %s.\n' \
        "$(count '^- \[ \] T[0-9]+' "$file")" "$(count '^- \[ \] Q[0-9]+' "$file")" \
        "$(count '^- \[ \] F[0-9]+' "$file")" "$(count '^- I[0-9]+' "$file")"
    fi
  fi

  any=""
  for name in $(ws_names); do
    use_ws "$name"
    grep -qE '^- \[' "$DEVLOG/index.md" 2>/dev/null || continue
    if [ -z "$any" ]; then echo; echo "## Tracked tickets"; any=1; fi
    [ "$(ws_mode)" = multi ] && echo "$name:"
    grep -E '^- \[' "$DEVLOG/index.md" | head -n 20
  done
}

# ---------------------------------------------------------------------------------------------------------------
# Status: the /devlog:status view, rendered in final form (markdown). Read-only: no sync, no network, no writes.
# Always exits 0, since a failing command aborts a skill's injected context.

# One ticket.md: title, status, the summary of Where I am (its first paragraph; the detail after the first blank
# line is left to the assistant, on request), open items by section (checkbox dropped, continuation lines kept),
# review rollup lines. Checked items, closed reviews' rollup lines (`- [x] R1 ...`) and empty sections are left
# out. Follow-ups are shown last among the item sections: right after Ideas (else before Reviews, else at the end),
# whatever their place in ticket.md.
render_ticket() { # FILE WORKSPACE-LABEL
  awk -v ws="$2" -v key="$3" '
    function putfu() { out = out fu; fu = "" }
    function flush() {
      if (sec == "Reviews") putfu()
      if (sec == "Follow-ups") { if (body != "") fu = "\n### " sec "\n" body }
      else if (body != "") out = out "\n### " sec "\n" body
      if (sec == "Ideas") putfu()
      body = ""
    }
    NR == 1 { title = $0; sub(/^#[ \t]*[^ \t]+[ \t]*/, "", title); sub(/^—[ \t]*/, "", title); next }
    sec == "" && /^status:/ { st = $0; sub(/^status:[ \t]*/, "", st); next }
    /^## / { flush(); sec = substr($0, 4); isopen = 0; next }
    sec == "" { next }
    sec == "Where I am" {
      if ($0 ~ /^<!--.*-->$/ || wdone) next
      if (NF) body = body $0 "\n"; else if (body != "") wdone = 1
      next
    }
    sec == "Reviews" { if (/^- / && !/^- \[[xX]\]/) body = body $0 "\n"; next }
    /^- \[[xX]\]/ { isopen = 0; next }
    /^- / { isopen = 1; line = $0; sub(/^- \[ \][ \t]*/, "- ", line); body = body line "\n"; next }
    /^[ \t]+[^ \t]/ { if (isopen) body = body $0 "\n"; next }
    { isopen = 0 }
    END {
      flush(); putfu()
      printf "## %s%s\nstatus: %s%s\n%s", key, (title != "" ? " — " title : ""), (st != "" ? st : "unknown"),
        (ws != "" ? " · workspace: " ws : ""), out
    }
  ' "$1"
}

# awk functions reading a ticket's spec/ (formats: templates/workspace/README.md), shared by render_design and
# render_index. A missing file or section counts as empty.
#   design_open(SPECDIR): dn, ditem[1..dn] = the open design lines, in order: open qa.md entries (`- Q <time>
#     <question>`), spec.md's Open points items (`- Open point: <text>`), open vetting.md findings (`- V2 <title>
#     (from D5)`); dstat = spec.md's status (`draft` when the line is missing; empty without spec.md).
#   design_last(SPECDIR): the highest D ID in decisions.md, or "".
#   design_plan(TICKETFILE): popen, pdone = open and done planned items (Todo items ending in spec/D refs);
#     items closed as superseded or dropped count as neither.
DESIGN_AWK='
function dadd(s) { ditem[++dn] = s }
function vadd(id, title, from, st) {
  if (id != "" && st ~ /^open([ \t]|$)/) dadd("- " id (title != "" ? " " title : "") (from != "" ? " (from " from ")" : ""))
}
function design_open(d,   f, l, r, t, q, inq, top, sec, inop, id, title, from, st) {
  dn = 0; dstat = ""
  f = d "/qa.md"; inq = 0
  while ((getline l < f) > 0) {
    if (l ~ /^## /) {
      if (inq) dadd("- Q " t (q != "" ? " " q : ""))
      inq = 0; q = ""
      if (l ~ /[ \t](—|-)[ \t]*open[ \t]*$/) {
        inq = 1; t = l; sub(/^##[ \t]+/, "", t); sub(/[ \t]*(—|-)[ \t]*open[ \t]*$/, "", t)
      }
    } else if (inq && q == "" && l ~ /^Q:/) { q = l; sub(/^Q:[ \t]*/, "", q); sub(/[ \t]+$/, "", q) }
  }
  close(f)
  if (inq) dadd("- Q " t (q != "" ? " " q : ""))

  f = d "/spec.md"; top = 1; sec = 0; inop = 0
  if ((r = (getline l < f)) >= 0) dstat = "draft"
  while (r > 0) {
    if (l ~ /^##?[ \t]/) {
      if (l ~ /^##[ \t]/) top = 0
      t = tolower(l); sub(/^##?[ \t]+/, "", t); sub(/[ \t]+$/, "", t)
      sec = (l ~ /^##[ \t]/ && t == "open points"); inop = 0
    } else if (top && l ~ /^status:/) {
      t = l; sub(/^status:[ \t]*/, "", t); sub(/[ \t]+$/, "", t); if (t != "") dstat = t; top = 0
    } else if (sec && l ~ /^([-*]|[0-9]+[.)])[ \t]/) {
      inop = 0
      if (l !~ /^[-*][ \t]+\[[xX]\]/) {
        t = l; sub(/^([-*]|[0-9]+[.)])[ \t]+/, "", t); sub(/^\[ \][ \t]*/, "", t); sub(/[ \t]+$/, "", t)
        if (t != "") { dadd("- Open point: " t); inop = 1 }
      }
    } else if (inop && l ~ /^[ \t]+[^ \t*-]/) {
      t = l; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t); ditem[dn] = ditem[dn] " " t
    } else inop = 0
    r = (getline l < f)
  }
  close(f)

  f = d "/vetting.md"; id = ""
  while ((getline l < f) > 0) {
    if (l ~ /^## /) {
      vadd(id, title, from, st); id = title = from = st = ""
      if (l ~ /^##[ \t]+V[0-9]+/) {
        id = l; sub(/^##[ \t]+/, "", id); title = id; sub(/[^V0-9].*$/, "", id)
        sub(/^V[0-9]+[ \t]*(—|-)?[ \t]*/, "", title); sub(/[ \t]+$/, "", title)
      }
    } else if (id != "" && from == "" && (l ~ /^(time|from):/ || l ~ /·[ \t]*from:/) && match(l, /from:[ \t]*D[0-9]+/)) {
      from = substr(l, RSTART, RLENGTH); sub(/^from:[ \t]*/, "", from)
    } else if (id != "" && l ~ /^[Ss]tatus:/) { st = l; sub(/^[Ss]tatus:[ \t]*/, "", st) }
  }
  close(f)
  vadd(id, title, from, st)
}
function design_last(d,   f, l, n, max) {
  f = d "/decisions.md"; max = 0
  while ((getline l < f) > 0)
    if (l ~ /^##[ \t]+D[0-9]+/) { n = l; sub(/^##[ \t]+D/, "", n); sub(/[^0-9].*$/, "", n); if (n + 0 > max) max = n + 0 }
  close(f)
  return max ? "D" max : ""
}
function pitem(s, chk,   res, refs, a, n, i, ok) {
  res = ""
  if (match(s, /[ \t]*→[ \t]*/)) { res = substr(s, RSTART + RLENGTH); s = substr(s, 1, RSTART - 1) }
  sub(/[ \t]+·[ \t]+partial[ \t:].*$/, "", s); sub(/[ \t]+$/, "", s)
  if (!match(s, /\([^()]*\)$/)) return
  refs = substr(s, RSTART + 1, RLENGTH - 2); n = split(refs, a, ";"); ok = 0
  for (i = 1; i <= n; i++) {
    sub(/^[ \t]+/, "", a[i]); sub(/[ \t]+$/, "", a[i])
    if (a[i] ~ /^spec §/ || a[i] ~ /^D[0-9]+$/) ok = 1
  }
  if (!ok) return
  if (!chk) popen++
  else if (res !~ /^(superseded by|dropped)/) pdone++
}
function design_plan(f,   l, t, s, sec, chk, have) {
  popen = pdone = 0; sec = have = 0
  while ((getline l < f) > 0) {
    if (l ~ /^## /) { if (have) pitem(s, chk); have = 0; sec = (l ~ /^## Todo[ \t]*$/); continue }
    if (!sec) continue
    if (l ~ /^- \[[ xX]\] T[0-9]/) { if (have) pitem(s, chk); have = 1; chk = (l !~ /^- \[ \]/); s = l; continue }
    if (have && l ~ /^[ \t]+[^ \t]/) { t = l; sub(/^[ \t]+/, "", t); s = s " " t; continue }
    if (have) pitem(s, chk)
    have = 0
  }
  close(f)
  if (have) pitem(s, chk)
}
'

# The ticket's design spec, when it has a spec/ directory: a summary line (spec status, latest decision, planned
# items), then up to 5 open design lines (see DESIGN_AWK) and `+N more`.
render_design() { # SPEC-DIR TICKET-FILE
  [ -d "$1" ] || return 0
  awk -v d="$1" -v f="$2" "$DESIGN_AWK"'
    BEGIN {
      design_open(d); design_plan(f); last = design_last(d)
      line = "spec: " (dstat != "" ? dstat : "no spec.md") " · " (last != "" ? last : "no decisions")
      if (popen + pdone) line = line " · planned " popen " open, " pdone " done"
      print "\n### Design\n" line
      for (i = 1; i <= dn && i <= 5; i++) print ditem[i]
      if (dn > 5) print "+" (dn - 5) " more"
    }' 2>/dev/null || true
}

# Open items in an inbox.md, checkbox dropped.
inbox_items() {
  awk '/^- \[[xX]\]/ { isopen = 0; next }
    /^- / { isopen = 1; sub(/^- \[ \][ \t]*/, "- "); print; next }
    /^[ \t]+[^ \t]/ { if (isopen) print; next }
    { isopen = 0 }' "$1" 2>/dev/null
}

# A workspace's index.md, one line per ticket with open counts from its ticket.md (and `· design N open` when its
# spec/ has open design lines), then a `Done: KEY, KEY` line for its done tickets (none: no line), then its open
# inbox items. One awk process per workspace, however many tickets.
render_index() { # DIR
  awk -v dir="$1" "$DESIGN_AWK"'
    function counts(f,   l, t, q, u, i) {
      t = q = u = i = 0
      if ((getline l < f) < 0) return " · no ticket.md"
      do {
        if (l ~ /^- \[ \] T[0-9]/) t++
        else if (l ~ /^- \[ \] Q[0-9]/) q++
        else if (l ~ /^- \[ \] F[0-9]/) u++
        else if (l ~ /^- I[0-9]/) i++
      } while ((getline l < f) > 0)
      close(f)
      l = (t ? " T" t : "") (q ? " Q" q : "") (u ? " F" u : "") (i ? " I" i : "")
      return l != "" ? " ·" l : ""
    }
    function design(d) { design_open(d); return dn ? " · design " dn " open" : "" }
    /^- \[/ {
      key = $0; sub(/^- \[/, "", key); sub(/\].*/, "", key)
      rest = $0; sub(/^- \[[^]]*\]\([^)]*\)[ \t]*/, "", rest); sub(/^—[ \t]*/, "", rest)
      st = rest; title = ""
      if (match(rest, /[ \t]*—[ \t]*/)) { st = substr(rest, 1, RSTART - 1); title = substr(rest, RSTART + RLENGTH) }
      sub(/[ \t]+$/, "", title)
      if (st ~ /^done([ \t]|$)/) { done = done (done != "" ? ", " : "") key; next }
      print "- " key " · " st (title != "" ? " · " title : "") counts(dir "/tickets/" key "/ticket.md") design(dir "/tickets/" key "/spec")
      n++
    }
    END {
      if (done != "") print (n ? "\n" : "") "Done: " done
      else if (!n) print "No tracked tickets."
      f = dir "/inbox.md"
      while ((getline l < f) > 0) {
        if (l ~ /^- \[[xX]\]/) { isopen = 0; continue }
        if (l ~ /^- /) { isopen = 1; sub(/^- \[ \][ \t]*/, "- ", l) }
        else if (!(isopen && l ~ /^[ \t]+[^ \t]/)) { isopen = 0; continue }
        if (!m++) print "\n### Inbox"
        print l
      }
    }
  ' "$1/index.md" 2>/dev/null || echo "No index.md in $1."
}

# Repo-state lines as separate markdown paragraphs.
status_repo() { cmd_repo_state "$@" | awk 'NR > 1 { print "" } { print }'; }

# One line for later use in the session (not shown): workspaces, scratch, inbox and the current ticket (the
# session's, else the repo's).
status_paths() { # [SESSION]
  local name p def line="" key from=session
  def=$(ws_default)
  for name in $(ws_names); do
    p=$(ws_prefixes "$name")
    if [ "$WS_MODE" = single ]; then line="devlog dir $(ws_dir "$name")"
    else line="${line:+$line, }$name $(ws_dir "$name")${p:+ (prefixes $p)}$([ "$name" = "$def" ] && echo ' (default)')"
    fi
  done
  [ "$WS_MODE" = multi ] && line="workspaces: $line"
  key=$(session_ticket "${1:-}")
  [ -n "$key" ] || { key=$(ticket_from_path "$PWD"); from=repo; }
  echo "$line; scratch $SCRATCH; inbox $(ws_dir "$(ws_for_path "$PWD")")/inbox.md; current ticket ($from): ${key:-none}"
}

cmd_status() {
  local arg="" key="" current="" name file label dir n any="" session="" paths="" rec=""
  WS_MODE=$(ws_mode)
  while [ $# -gt 0 ]; do
    case "$1" in
      --paths) paths=1 ;;
      --session=*) session="${1#--session=}" ;; # one word, so an empty ID can't swallow the next argument
      --key) shift; key=$(upper "${1:-}"); current=1 ;;
      [aA][lL][lL]) arg=all ;;
      *) if printf '%s\n' "$1" | grep -qxE "$KEY_RE"; then key=$(upper "$1")
         else echo "Unknown argument: $1 (expected a ticket key or all)."; return 0; fi ;;
    esac
    shift
  done
  if [ -n "$paths" ]; then status_paths "$session"; return 0; fi
  for name in $(ws_names); do [ -d "$(ws_dir "$name")/.git" ] && any=1; done
  if [ -z "$any" ]; then
    echo "No devlog repo found ($(for n in $(ws_names); do ws_dir "$n"; done | tr '\n' ' ')); see devlog.sh config."
    return 0
  fi

  if [ "$arg" = all ]; then
    status_repo
    for name in $(ws_names); do
      echo
      [ "$WS_MODE" = multi ] && printf '## %s\n' "$name"
      render_index "$(ws_dir "$name")"
    done
    return 0
  fi

  if [ -z "$key" ]; then
    rec=$(session_ticket "$session")
    case "$rec" in
      none) ;;
      "") key=$(ticket_from_path "$PWD") ;;
      *) key="$rec" ;;
    esac
    current=1
  fi
  if [ "$rec" = none ]; then
    status_repo
    echo
    echo "No current ticket this session; /devlog:ticket makes one current."
  elif [ -z "$key" ]; then
    status_repo
    echo
    echo "No current ticket: no ticket key in the branch or devlog.ticket git config."
  else
    status_repo ${current:+--key "$key"}
    echo
    name=$(ws_for_key "$key")
    dir=$(ws_dir "$name")
    file="$dir/tickets/$key/ticket.md"
    [ "$WS_MODE" = multi ] && label="$name" || label=""
    if [ -f "$file" ]; then
      render_ticket "$file" "$label" "$key"
      render_design "$dir/tickets/$key/spec" "$file"
    else
      echo "## $key"
      echo "Not tracked yet${label:+ (workspace $label)}; /devlog:ticket starts it."
    fi
  fi
  n=$(inbox_items "$(ws_dir "$(ws_for_path "$PWD")")/inbox.md" | grep -c '^- ')
  [ "$n" -gt 0 ] 2>/dev/null && printf '\nInbox: %s open\n' "$n"
  return 0
}

# ---------------------------------------------------------------------------------------------------------------
# Review step-through: /devlog:review next runs review-next for every finding, so the finding's data and (from the
# PostToolUse hook) a short protocol card are fresh in context each turn, however long the review and after
# compaction. In focus mode, review-show does the same for findings the user picks by ID, with its own card.
# Read-only. Review file format: templates/workspace/README.md ("Reviews").

review_num() { local b; b=$(basename "$1"); b=${b#R}; printf '%s\n' "${b%%-*}"; }

review_has_pending() { grep -qE '^status:[ 	]*(open|queued)([ 	:]|$)' "$1"; }

# The review numbers closed in ticket.md FILE: rollup lines checked off, `- [x] R<n> ...`.
review_closed() { section "$1" Reviews | sed -nE 's/^- \[[xX]\][ 	]+R([0-9]+)([ 	].*)?$/\1/p'; }

# Print the next open finding of FILE (review RID) with its header and batch line; or, with none open, say so with the
# batch line and ROLLUP. The next one is the lowest-numbered, except in a review imported from a PR (header `source:
# import (PR #…`), which goes by severity tier (bugs and blockers, rule violations, suggestions and nits, other severity
# words alphabetically, case-insensitive, then no severity), lowest number first within a tier (and word). Findings
# linked by `same as R<n>.<m>` in their where: line are one group: the group's open findings are printed together,
# after the first. SKIP (IDs, space-separated) are left out; when only
# they are open, says so instead. A finding a PR refresh reopened (`status: open: reviewer replied <date>[ · was
# <earlier status>]`) gets a `reopened:` line; when it was deferred, saying whether its F item is still open (FOPEN:
# the open F IDs of ticket.md, space-separated).
#
# The review's mode is its header's `mode:` line (step or focus; none: step). WHAT is next, show or list:
# - next: as above, in step mode only; in focus mode, says so and prints no finding (so no protocol card follows).
# - show: the findings in IDS (space-separated, in place of SKIP), in focus mode only: each with its header and body,
#   whatever its status; an open one with the other open findings of its group. Ends with a `shown:` line naming the
#   findings shown. In step mode, says so and prints none.
# - list: one line per open finding, in next's order, in either mode.
# - table: every finding as a plain-text table, in either mode, sorted by severity tier (in every review, not only PR
#   imports) then ID number. A PR review gets the reply and commit columns (a finding's first commit, with ` +N` for
#   N more). Runs awk in the C locale so that column widths can count UTF-8 characters, not bytes.
render_review() { # WHAT FILE RID ROLLUP [SKIP|IDS] [FOPEN]
  local loc="${LC_ALL:-}"
  [ "$1" = table ] && loc=C
  LC_ALL="$loc" awk -v what="$1" -v rid="$3" -v rollup="$4" -v file="$2" -v skip=" ${5:-} " -v fopen=" ${6:-} " '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    function has(l, re) { return l ~ ("(^|[^a-z0-9])(" re ")([^a-z0-9]|$)") }
    function tier(s,   l) {
      l = tolower(s)
      if (l == "") return 6
      if (has(l, "p0|p1|blocker|blocking|blocks|bug|bugs|logic|syntax|critical|security|high|important|major|error|severe|must")) return 1
      if (has(l, "rule|rules|violation|convention|lint|style|standard|standards|guideline|guidelines")) return 3
      if (has(l, "nit|nits|nitpick|suggestion|suggest|minor|optional|low|p2|p3|question|info|polish|trivial|consider")) return 4
      return 5
    }
    # The sort key of finding i with number n within its tier: tier, then (for a severity word tier() does not
    # recognise) the alphabetical rank of the word among those of the review (case-insensitive), then n.
    function sevkey(i, n,   s, t) {
      s = tolower(trim(sev_of(i))); t = tier(s)
      if (t == 5 && !ranked) rankwords()
      return (t * 1000 + (t == 5 ? wrank[s] : 0)) * 1000000 + n
    }
    function rankwords(   i, s, nw, j, k) {
      ranked = 1; nw = 0
      for (i = 1; i <= nf; i++) {
        s = tolower(trim(sev_of(i)))
        if (tier(s) != 5 || (s in seen)) continue
        seen[s] = 1
        for (j = nw; j > 0 && ("" w_[j]) > ("" s); j--) w_[j + 1] = w_[j]
        w_[j + 1] = s; nw++
      }
      for (k = 1; k <= nw; k++) wrank[w_[k]] = k
    }
    function attr(w, name,   k, p, j, v) {
      k = split(w, p, " · ")
      for (j = 2; j <= k; j++) if (p[j] ~ ("^" name)) { v = p[j]; sub("^" name "[ \t:]*", "", v); return trim(v) }
      return ""
    }
    function root(i,   r, n) { r = i; n = 0; while (same[r] != "" && (same[r] in idx) && idx[same[r]] != r && n++ < 20) r = idx[same[r]]; return r }
    function sev_of(i,   w) { w = wl[i]; sub(/^where:[ \t]*/, "", w); return attr(w, "severity:") }
    function header(i, pos,   w, k, p, where, sev, src) {
      w = wl[i]; sub(/^where:[ \t]*/, "", w)
      k = split(w, p, " · "); where = trim(p[1])
      if (where == "") where = "unknown"
      sev = attr(w, "severity:"); src = attr(w, "source:")
      return "header: " id[i] (sev != "" ? " · " sev : "") (src != "" ? " · " src : "") " · " where (pos ? " (" i " of " nf "; " nopen " open)" : "")
    }
    function bodyof(i,   b) { b = body[i]; while (b ~ /\n\n$/) sub(/\n$/, "", b); return b }
    function reopened(i,   s, f) {
      s = st[i]; if (s !~ /^status:[ \t]*open: reviewer replied/) return ""
      sub(/^status:[ \t]*open: /, "", s); f = ""
      if (match(s, / · was deferred → F[0-9]+/)) {
        f = substr(s, RSTART, RLENGTH); sub(/^.*→ /, "", f)
        f = " (" f (index(fopen, " " f " ") ? " still open" : " not open") " in ticket.md)"
      }
      return "reopened: " id[i] " · " s f "\n"
    }
    function batchline(   q, p, k, j, ids, nq, nfl, size, inter, a, out) {
      q = bq; sub(/^queued:[ \t]*/, "", q)
      k = split(q, p, " · "); ids = trim(p[1])
      if (ids == "" || ids == "none") return "Batch " rid ": empty"
      nq = split(ids, a, /,[ \t]*/); nfl = 0; size = ""
      for (j = 2; j <= k; j++) {
        if (p[j] ~ /^files:/) { sub(/^files:[ \t]*/, "", p[j]); if (trim(p[j]) != "") nfl = split(trim(p[j]), a, /,[ \t]*/) }
        else if (p[j] ~ /^size:/) { size = p[j]; sub(/^size:[ \t]*/, "", size); sub(/[ \t(].*$/, "", size) }
      }
      inter = bi; sub(/^interactions:[ \t]*/, "", inter); inter = trim(inter)
      out = "Batch " rid ": " nq " queued (" ids ")"
      if (nfl) out = out " · " nfl (nfl == 1 ? " file" : " files")
      if (size != "") out = out " · " size
      if (inter != "") out = out " · " inter
      return out
    }
    function isopen(i) { return st[i] ~ /^status:[ \t]*open([ \t:]|$)/ }
    # Table cells: the status word, the state of the current reply, the number after the dot in the ID, and the width
    # of a cell in characters (awk runs in the C locale for the table, so UTF-8 continuation bytes are dropped).
    function sword(i,   s) {
      s = st[i]; sub(/^status:[ \t]*/, "", s); s = trim(s)
      if (s == "") return "unknown"
      if (s ~ /^open:[ \t]*reviewer replied/) return "reopened"
      if (s ~ /^dismissed by architect/) return "dismissed by architect"
      if (s ~ /^deferred/) return "deferred"
      if (s ~ /^implemented/) return "implemented"
      sub(/[ \t]*[:(].*$/, "", s); s = trim(s)
      return (s == "" ? "unknown" : s)
    }
    function rstate(i) {
      if (po[i] != "") return "posted"
      if (trim(rp[i]) != "") return ((index(rp[i], "{commit}") && cm[i] == "") ? "held" : "recorded")
      if (rd[i]) return "draft"
      return "none"
    }
    function idnum(i,   n) { n = id[i]; sub(/^.*\./, "", n); return (n ~ /^[0-9]+$/ ? n + 0 : i) }
    function cw(s,   t) { t = s; return length(s) - gsub(ucont, "", t) }
    function whereof(i,   w, p) { w = wl[i]; sub(/^where:[ \t]*/, "", w); split(w, p, " · "); w = trim(p[1]); return (w == "" ? "unknown" : w) }
    function printgroup(n,   j, gl) {
      printf "%s\n\n", header(grp[1], 1)
      printf "%s\n", bodyof(grp[1])
      for (j = 2; j <= n; j++) printf "same group, decided together:\n%s\n\n%s\n", header(grp[j], 0), bodyof(grp[j])
      for (j = 1; j <= n; j++) printf "%s", reopened(grp[j])
      if (n > 1) { gl = id[grp[1]]; for (j = 2; j <= n; j++) gl = gl ", " id[grp[j]]; printf "group: %s (one decision for all; each keeps its own reply)\n", gl }
    }
    BEGIN { ucont = "[" sprintf("%c", 128) "-" sprintf("%c", 191) "]" }
    NR == 2 && /source:[ \t]*import[ \t]*\(PR #/ { bysev = 1 }
    sec == "" && /^mode:/ { mode = $0; sub(/^mode:[ \t]*/, "", mode); mode = tolower(trim(mode)) }
    /^## / { sec = trim(substr($0, 4)); cur = 0; rk = ""; next }
    sec == "Batch" { if ($0 ~ /^queued:/) bq = $0; else if ($0 ~ /^interactions:/) bi = $0; next }
    sec == "Findings" && /^### / {
      cur = ++nf; body[nf] = $0 "\n"; id[nf] = $2; idx[$2] = nf; rk = ""
      t = $0; sub(/^###[ \t]+[^ \t]+[ \t]*/, "", t); sub(/^—[ \t]*/, "", t); title[nf] = t
      next
    }
    cur {
      body[cur] = body[cur] $0 "\n"
      if ($0 ~ /^where:/ && wl[cur] == "") { wl[cur] = $0; s = $0; sub(/^where:[ \t]*/, "", s); s = attr(s, "same as"); sub(/[ \t].*$/, "", s); same[cur] = s }
      if ($0 ~ /^status:/) st[cur] = $0
      # The ledger of a PR finding (for the table): commit:, the current reply: or reply-draft: (which runs to the
      # next posted: or status: line) and posted:.
      if ($0 ~ /^(posted|status):/) rk = ""
      else if (rk != "") { if (trim($0) != "") { if (rk == "r") rp[cur] = rp[cur] " " $0; else rd[cur] = 1 } }
      else if ($0 ~ /^commit:/) {
        # The first of its commits, plus how many more: `875a5ac +1`.
        s = $0; sub(/^commit:[ \t]*/, "", s); gsub(/,/, " ", s); ncm = split(trim(s), cml, /[ \t]+/)
        cm[cur] = (ncm ? cml[1] : "") (ncm > 1 ? " +" (ncm - 1) : "")
      }
      if ($0 ~ /^reply:/) { rk = "r"; s = $0; sub(/^reply:[ \t]*/, "", s); rp[cur] = trim(s) }
      else if ($0 ~ /^reply-draft:/) { rk = "d"; s = $0; sub(/^reply-draft:[ \t]*/, "", s); if (trim(s) != "") rd[cur] = 1 }
      else if ($0 ~ /^posted:/) { s = $0; sub(/^posted:[ \t]*/, "", s); po[cur] = trim(s) }
    }
    END {
      if (mode != "focus") mode = "step"
      printf "review: %s (%s)\n", rid, file
      if (what == "next" && mode == "focus") {
        printf "mode: focus: %s steps through findings only in step mode; show findings by ID with review-show, list them with review-table, or switch the review to step mode\n", rid
        printf "batch line: %s\n", batchline()
        exit
      }
      if (what == "show" && mode == "step") {
        printf "mode: step: %s shows findings by ID only in focus mode; step through with review-next, or switch the review to focus mode\n", rid
        printf "batch line: %s\n", batchline()
        exit
      }
      if (what == "table") {
        printf "kind: %s\n", (bysev ? "PR review" : "non-PR review")
        printf "mode: %s\n", mode
        if (!nf) {
          printf "%s: no findings\n", rid
          printf "batch line: %s\n", batchline()
          if (rollup != "") printf "rollup: %s\n", rollup
          exit
        }
        n = 0
        for (i = 1; i <= nf; i++) {
          k = sevkey(i, idnum(i))
          for (j = n; j > 0 && ok[j] > k; j--) { ok[j + 1] = ok[j]; oi[j + 1] = oi[j] }
          ok[j + 1] = k; oi[j + 1] = i; n++
          if (isopen(i)) nopen++
        }
        nc = split(bysev ? "ID SEVERITY STATUS REPLY COMMIT SYNOPSIS" : "ID SEVERITY STATUS SYNOPSIS", hd, " ")
        for (c = 1; c <= nc; c++) { cell[0, c] = hd[c]; wd[c] = cw(hd[c]) }
        for (j = 1; j <= n; j++) {
          i = oi[j]; c = 0
          cell[j, ++c] = id[i]; cell[j, ++c] = sev_of(i); cell[j, ++c] = sword(i)
          if (bysev) { cell[j, ++c] = rstate(i); cell[j, ++c] = cm[i] }
          cell[j, ++c] = title[i]
          for (c = 1; c < nc; c++) if (cw(cell[j, c]) > wd[c]) wd[c] = cw(cell[j, c])
        }
        printf "\n"
        for (j = 0; j <= n; j++) {
          line = ""
          for (c = 1; c < nc; c++) {
            line = line cell[j, c]
            for (p = cw(cell[j, c]); p < wd[c] + 2; p++) line = line " "
          }
          line = line cell[j, nc]; sub(/[ ]+$/, "", line)
          printf "%s\n", line
        }
        printf "\n"
        printf "%s: %d open of %d finding%s\n", rid, nopen, nf, (nf == 1 ? "" : "s")
        printf "order: by severity (bugs and blockers, rule violations, suggestions and nits, other severities alphabetically, no severity), then ID number\n"
        printf "batch line: %s\n", batchline()
        if (rollup != "") printf "rollup: %s\n", rollup
        exit
      }
      if (what == "list") {
        n = 0
        for (i = 1; i <= nf; i++) {
          if (!isopen(i)) continue
          k = (bysev ? sevkey(i, i) : i)
          for (j = n; j > 0 && ok[j] > k; j--) { ok[j + 1] = ok[j]; oi[j + 1] = oi[j] }
          ok[j + 1] = k; oi[j + 1] = i; n++
        }
        printf "mode: %s\n", mode
        for (j = 1; j <= n; j++) {
          i = oi[j]; s = st[i]; sub(/^status:[ \t]*open[ \t:]*/, "", s); s = trim(s)
          printf "%s%s · %s · %s%s%s\n", id[i], (sev_of(i) != "" ? " · " sev_of(i) : ""), whereof(i), title[i], \
            (same[i] != "" ? " · same as " same[i] : ""), (s != "" ? " · " s : "")
        }
        if (n) printf "%s: %d open of %d finding%s\n", rid, n, nf, (nf == 1 ? "" : "s")
        else printf "%s: no open findings (%d finding%s)\n", rid, nf, (nf == 1 ? "" : "s")
        if (bysev && n) printf "order: by severity (bugs and blockers, rule violations, suggestions and nits, other severities alphabetically, no severity), lowest number first\n"
        printf "batch line: %s\n", batchline()
        if (rollup != "") printf "rollup: %s\n", rollup
        exit
      }
      if (what == "show") {
        for (i = 1; i <= nf; i++) if (isopen(i)) nopen++
        nw = split(trim(skip), want, /[ \t]+/); shown = ""; bad = 0
        for (w = 1; w <= nw; w++) {
          if (!(want[w] in idx)) { printf "%s: no such finding in %s\n", want[w], rid; bad++; continue }
          i = idx[want[w]]
          if (done[i]) continue
          # An open finding comes with the other open findings of its group; a decided one alone.
          n = 0; grp[++n] = i; g = root(i)
          if (isopen(i)) for (j = 1; j <= nf; j++) if (j != i && isopen(j) && root(j) == g) grp[++n] = j
          if (shown != "") printf "\n"
          printgroup(n)
          for (j = 1; j <= n; j++) done[grp[j]] = 1
          if (!done[g]) printf "linked: same as %s, %s\n", id[g], (st[g] == "" ? "status: unknown" : st[g])
          shown = shown (shown == "" ? "" : ", ") id[i]
        }
        if (shown == "") exit 1
        printf "shown: %s\n", shown
        printf "batch line: %s\n", batchline()
        exit
      }
      best = ""
      for (i = 1; i <= nf; i++) {
        if (!isopen(i)) continue
        nopen++
        if (index(skip, " " id[i] " ")) { sk = sk (sk == "" ? "" : ", ") id[i]; continue }
        cand[i] = 1
        key = (bysev ? sevkey(i, i) : i)
        if (best == "" || key < best) { best = key; pick = i }
      }
      if (!pick) {
        if (sk != "") printf "%s: no open findings left but the skipped ones: %s (%d finding%s, %d open)\n", rid, sk, nf, (nf == 1 ? "" : "s"), nopen
        else printf "%s: no open findings (%d finding%s)\n", rid, nf, (nf == 1 ? "" : "s")
        printf "batch line: %s\n", batchline()
        if (rollup != "") printf "rollup: %s\n", rollup
        exit
      }
      # The group: findings with the same root (via same as), open and not skipped, the root (if so) first.
      g = root(pick); n = 0
      if (cand[g]) grp[++n] = g
      for (i = 1; i <= nf; i++) if (i != g && cand[i] && root(i) == g) grp[++n] = i
      printgroup(n)
      if (!cand[g]) printf "linked: same as %s, %s\n", id[g], (st[g] == "" ? "status: unknown" : st[g])
      if (bysev) printf "order: by severity (bugs and blockers, rule violations, suggestions and nits, other severities alphabetically, no severity), lowest number first\n"
      printf "batch line: %s\n", batchline()
    }
  ' "$2"
}

# The step-through protocol card for finding ID, given to the session by the PostToolUse hook on review-next.
review_card() { # ID [GROUP] [REOPENED]
  printf 'Protocol for %s (devlog:review next; follow it for this finding and every next one, whatever earlier replies did):\n' "${2:-$1}"
  [ -n "${2:-}" ] && printf '0. %s are one group (same as): present them together, each with its own header line and Comment block, one synopsis and context covering each thread'"'"'s words, one recommendation; the decision applies to every one of them, and each keeps its own reply.\n' "$2"
  echo "1. First read the code at the location and its callers (for a spec finding, also the spec section and D entry it cites)."
  echo "2. Your thinking is not shown to the user; only reply text is. Write the whole presentation as a visible text block in your reply, never in thinking or a summary of it, in this order: the header line; \"Comment:\" quoting the finding's problem: text exactly as review-next printed it, every line as a \"> \" line (with the folded \"reply @who: ...\" lines of a PR thread), then its fix: if it has one, as a \"> fix: ...\" line, then the rest of a PR thread's exchange in file order (round records, \"round N: ...\" and \"round N posted: ...\" but not \"round N commit: ...\", and the later \"reply @who: ...\" lines), in full, never trimmed, shortened or summed up (every review, not only PR imports); a synopsis paragraph; context; \"Recommendation: <resolution>. <why>\"; the batch line, last."
  echo "3. The terse style does not apply to the presentation: give enough detail to decide without remembering anything (what the code does there, the failure scenario, why the recommendation). One or two sentences is not sufficient."
  printf '4. The presentation ends your turn: no dialog, no AskUserQuestion, no tool call after it. The user decides %s in plain words in their next message (accept, dismiss, queue, won'"'"'t fix, defer, fixed, answer only, skip, a question).\n' "${2:-$1}"
  echo "5. A question about this finding: answer it and end the turn again, without re-presenting. Once it is decided, run review-next again, and the next finding gets the full presentation. If the user has switched the review to focus mode meanwhile, don't: acknowledge the decision in one line and end the turn."
  [ -n "${3:-}" ] && printf '6. Reopened by a PR refresh (%s): in the context, say what the reviewer said since the last round and how it was decided before (the "was" part). If it was deferred to an F item, say "deferred to F<n>, still open" (or that it is no longer open); the F item stays as it is, and if the user now decides it other than defer, ask what to do with the F item before touching it.\n' "$3"
  return 0
}

# The focus-mode protocol card for the findings review-show printed (SHOWN: their IDs, comma-separated), given to the
# session by the PostToolUse hook on review-show.
review_show_card() { # SHOWN [GROUPS] [REOPENED]
  printf 'Protocol for %s (devlog:review focus mode: shown by ID, no stepping; follow it for these findings and every one shown this way, whatever earlier replies did):\n' "$1"
  case "$1" in *,*) printf '0. %s were picked together: present each in full, one after another, each with its own recommendation; each is decided on its own.\n' "$1" ;; esac
  [ -n "${2:-}" ] && printf '0. Groups (same as): %s. Present a group together, each finding with its own header line and Comment block, one synopsis and context covering each thread'"'"'s words, one recommendation; the decision applies to every one of them, and each keeps its own reply.\n' "$2"
  echo "1. First read the code at the location and its callers (for a spec finding, also the spec section and D entry it cites)."
  echo "2. Your thinking is not shown to the user; only reply text is. Write the whole presentation as a visible text block in your reply, never in thinking or a summary of it, in this order: the header line; \"Comment:\" quoting the finding's problem: text exactly as review-show printed it, every line as a \"> \" line (with the folded \"reply @who: ...\" lines of a PR thread), then its fix: if it has one, as a \"> fix: ...\" line, then the rest of a PR thread's exchange in file order (round records, \"round N: ...\" and \"round N posted: ...\" but not \"round N commit: ...\", and the later \"reply @who: ...\" lines), in full, never trimmed, shortened or summed up; a synopsis paragraph; context (for a finding already decided, how it was decided: its status: line); \"Recommendation: <resolution>. <why>\"; the batch line, last."
  echo "3. The terse style does not apply to the presentation: give enough detail to decide without remembering anything (what the code does there, the failure scenario, why the recommendation). One or two sentences is not sufficient."
  echo "4. The presentation ends your turn: no dialog, no AskUserQuestion, no tool call after it. Then the discussion is open-ended: answer questions, read more code, weigh alternatives, for as many turns as the user wants, without re-presenting and without pressing for a decision."
  echo "5. Never run review-next or present another finding on your own. A decision (one or several findings in one message): record each, acknowledge each in one line, and end the turn; the user picks what comes next (an ID, list, a mode switch). \"Fix R3.4 now\" or \"implement R3.4 and R3.7\": queue just those with the discussion's conclusions as the user's instructions and send them to the review's implementer at once (devlog:review, \"Fix now\"); never change code yourself."
  [ -n "${3:-}" ] && printf '6. Reopened by a PR refresh (%s): in the context, say what the reviewer said since the last round and how it was decided before (the "was" part). If it was deferred to an F item, say "deferred to F<n>, still open" (or that it is no longer open); the F item stays as it is, and if the user now decides it other than defer, ask what to do with the F item before touching it.\n' "$3"
  return 0
}

# PostToolUse hook on Bash: after a review-next call that printed a finding, add the step-through protocol card for it
# to the session's context; after a review-show call that printed findings, the focus-mode card. Any other command
# passes untouched.
cmd_hook_post_bash() {
  read_hook_input
  case "$HOOK_INPUT" in *review-next*|*review-show*) ;; *) return 0 ;; esac
  have_jq || return 0
  local cmd out id grp reo card
  cmd=$(printf '%s' "$HOOK_INPUT" | jq -r '.tool_input.command // empty | strings' 2>/dev/null)
  out=$(printf '%s' "$HOOK_INPUT" | jq -r '.tool_response | if type == "object" then (.stdout // "") else . end | strings' 2>/dev/null)
  reo=$(printf '%s\n' "$out" | sed -nE 's/^reopened: //p' | awk 'NR > 1 { printf "; " } { printf "%s", $0 }')
  if printf '%s\n' "$cmd" | grep -qE 'devlog\.sh"?[[:space:]]+review-next'; then
    id=$(printf '%s\n' "$out" | sed -nE 's/^header: (R[0-9]+\.[0-9]+)([ 	].*)?$/\1/p' | head -n 1)
    [ -n "$id" ] || id=$(printf '%s\n' "$out" | sed -nE 's/^### (R[0-9]+\.[0-9]+)([ 	].*)?$/\1/p' | head -n 1)
    [ -n "$id" ] || return 0
    grp=$(printf '%s\n' "$out" | sed -nE 's/^group: (R[0-9]+\.[0-9]+(, R[0-9]+\.[0-9]+)+) \(.*$/\1/p' | head -n 1)
    card=$(review_card "$id" "$grp" "$reo")
  elif printf '%s\n' "$cmd" | grep -qE 'devlog\.sh"?[[:space:]]+review-show'; then
    id=$(printf '%s\n' "$out" | sed -nE 's/^shown: (R[0-9]+\.[0-9]+(, R[0-9]+\.[0-9]+)*)$/\1/p' | tail -n 1)
    [ -n "$id" ] || return 0
    grp=$(printf '%s\n' "$out" | sed -nE 's/^group: (R[0-9]+\.[0-9]+(, R[0-9]+\.[0-9]+)+) \(.*$/\1/p' | awk 'NR > 1 { printf "; " } { printf "%s", $0 }')
    card=$(review_show_card "$id" "$grp" "$reo")
  else
    return 0
  fi
  jq -n --arg c "$card" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}'
}

# review-next, review-show, review-list and review-table: parse the arguments, find the review and render it
# (render_review).
cmd_review() { # next|show|list|table ARGS...
  local what="$1" key="" rn="" tdir f n file="" best="" bestn=-1 hi="" hin=-1 rollup closed any="" ids="" s usage
  shift
  case "$what" in
    next) usage="usage: devlog.sh review-next [KEY] [Rn] [--skip=Rn.m,…]" ;;
    show) usage="usage: devlog.sh review-show [KEY] Rn.m[,Rn.m…]" ;;
    table) usage="usage: devlog.sh review-table [KEY] [Rn]" ;;
    *) usage="usage: devlog.sh review-list [KEY] [Rn]" ;;
  esac
  while [ $# -gt 0 ]; do
    s=-
    case "$what:$1" in
      next:--skip=*) s=${1#--skip=} ;;
      next:--skip) [ $# -ge 2 ] || { echo "$usage" >&2; return 2; }; shift; s=$1 ;;
      show:[rR][0-9]*.[0-9]*) s=$1 ;;
    esac
    if [ "$s" != - ]; then
      s=$(printf '%s' "$s" | tr ',' ' ' | tr '[:lower:]' '[:upper:]')
      for f in $s; do
        printf '%s\n' "$f" | grep -qxE 'R[0-9]+\.[0-9]+' || { echo "$usage" >&2; return 2; }
        if [ "$what" = show ]; then
          n=${f%%.*}; n=$((10#${n#R}))
          [ -z "$rn" ] || [ "$rn" -eq "$n" ] || { echo "review-show: findings of one review at a time ($f isn't in R$rn)"; return 2; }
          rn=$n
        fi
        ids="$ids $f"
      done
    elif printf '%s\n' "$1" | grep -qxE "$KEY_RE"; then key=$(upper "$1")
    elif [ "$what" != show ] && printf '%s\n' "$1" | grep -qxE '[rR][0-9]+'; then rn=${1#?}
    else echo "$usage" >&2; return 2; fi
    shift
  done
  [ "$what" != show ] || [ -n "$ids" ] || { echo "$usage" >&2; return 2; }
  [ -n "$key" ] || key=$(ticket_from_path "$PWD")
  [ -n "$key" ] || { echo "No ticket key: name one (devlog.sh review-$what KEY …)."; return 1; }
  tdir="$(ws_dir "$(ws_for_key "$key")")/tickets/$key"
  [ -f "$tdir/ticket.md" ] || { echo "$key isn't tracked"; return 1; }
  closed=" $(review_closed "$tdir/ticket.md" | tr '\n' ' ')"
  for f in "$tdir"/reviews/R[0-9]*-*.md; do
    [ -f "$f" ] || continue
    n=$(review_num "$f")
    printf '%s\n' "$n" | grep -qxE '[0-9]+' || continue
    if [ -n "$rn" ]; then [ "$((10#$n))" -eq "$((10#$rn))" ] && file="$f"; continue; fi
    any=1
    case "$closed" in *" $((10#$n)) "*) continue ;; esac
    [ "$n" -gt "$hin" ] && { hin=$n; hi="$f"; }
    review_has_pending "$f" && [ "$n" -gt "$bestn" ] && { bestn=$n; best="$f"; }
  done
  if [ -n "$rn" ]; then
    [ -n "$file" ] || { echo "$key has no review R$((10#$rn))"; return 1; }
  else
    file="${best:-$hi}"
    [ -n "$file" ] || { echo "$key has no ${any:+open }reviews"; return 1; }
  fi
  n=$(review_num "$file"); n=$((10#$n))
  rollup=$(section "$tdir/ticket.md" Reviews | grep -E "^- (\[[ xX]\] )?R$n([ 	]|$)" | head -n 1)
  render_review "$what" "$file" "R$n" "$rollup" "$ids" \
    "$(section "$tdir/ticket.md" Follow-ups | sed -nE 's/^- \[ \][ 	]+(F[0-9]+)([ 	].*)?$/\1/p' | tr '\n' ' ')"
}

# PR import for /devlog:review import <PR>: read-only (GraphQL queries and REST GETs through gh; never a mutation).
# Review threads come from GraphQL, the only API with isResolved. Mechanical filtering is done here; judging which
# comments raise an issue is left to the skill. Writes the candidates to scratch as pr-<KEY>-<n>.md and prints its
# header block.

# The open (not closed) review of ticket dir TDIR imported from PR N: highest-numbered file whose header says
# `source: import (PR #N…`. Prints its path, or nothing.
pr_open_review() { # TDIR N
  local closed f n best="" bestn=-1
  closed=" $(review_closed "$1/ticket.md" | tr '\n' ' ')"
  for f in "$1"/reviews/R[0-9]*-*.md; do
    [ -f "$f" ] || continue
    n=$(review_num "$f")
    printf '%s\n' "$n" | grep -qxE '[0-9]+' || continue
    case "$closed" in *" $((10#$n)) "*) continue ;; esac
    sed -n 2p "$f" | grep -qE "source:[ 	]*import[ 	]*\(PR #$2([^0-9]|$)" || continue
    [ "$n" -gt "$bestn" ] && { bestn=$n; best="$f"; }
  done
  [ -n "$best" ] && printf '%s\n' "$best"
  return 0
}

# The thread findings of PR review FILE, as a JSON object keyed by thread node ID: {id, status, last, posted, after,
# replies, rounds}. last: the comment ID in the URL of the finding's last round record (`round N posted:`); posted:
# the one in its posted: line (0 when none); after: the `reply @` lines after that round record; replies: all its
# `reply @` lines; rounds: its highest round number. A round record's text runs to its `round N posted:` line (or
# status:).
pr_review_threads() { # FILE
  awk '
    function flush() {
      if (id != "" && thread != "") printf "%s\t%s\t%s\t%s\t%d\t%d\t%d\t%s\n", thread, id, (last == "" ? 0 : last), (posted == "" ? 0 : posted), after, replies, rounds, st
      id = thread = last = posted = st = ""; after = replies = rounds = inround = 0
    }
    function cid(s) { return match(s, /discussion_r[0-9]+/) ? substr(s, RSTART + 12, RLENGTH - 12) : "" }
    function num(s) { sub(/:.*$/, "", s); return s + 0 }
    /^## / { flush(); sec = substr($0, 4); next }
    sec != "Findings" { next }
    /^### / { flush(); id = $2; next }
    id == "" { next }
    /^round [0-9]+ posted:/ { inround = 0; if (num($2) > rounds) rounds = num($2); last = cid($0); after = 0; next }
    /^round [0-9]+:/ { inround = 1; if (num($2) > rounds) rounds = num($2); next }
    /^status:/ { inround = 0; st = $0; sub(/^status:[ \t]*/, "", st); next }
    inround { next }
    /^ref:[ \t]*thread[ \t]/ { thread = $0; sub(/^ref:[ \t]*thread[ \t]+/, "", thread); sub(/[ \t].*$/, "", thread); next }
    /^posted:/ { posted = cid($0); next }
    /^reply @/ { replies++; if (last != "") after++; next }
    END { flush() }
  ' "$1" | jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
    | {key: .[0], value: {id: .[1], last: (.[2] | tonumber), posted: (.[3] | tonumber), after: (.[4] | tonumber),
       replies: (.[5] | tonumber), rounds: (.[6] | tonumber), status: (.[7:] | join("\t"))}}) | from_entries'
}

# jq program rendering gh's output (--slurpfile meta, threads, reviews, comments; --argjson known: the refs already in
# the open review, as kind:id; --argjson found: its thread findings, from pr_review_threads) as the candidates file's
# text.
#
# On a refresh, each thread the review has is checked against the comments its finding already holds: those up to the
# latest comment ID among its posted: and round URLs plus the `reply @` lines after that round record, or, with no
# such URL, its root comment and every `reply @` line. Comments after those are new. When someone other than you
# posted one of them, the finding takes them all, in order: yours as round records, others' as `reply @` lines (a
# posted reply becoming a round record first), and is reopened. A thread someone other than you resolved marks a
# finding still open, queued or implemented `fixed`; a decided one keeps its status.
# shellcheck disable=SC2016 # jq program
PR_IMPORT_JQ='
def who(a): if a == null then "ghost"
  elif a.__typename == "Bot" and ((a.login | endswith("[bot]")) | not) then a.login + "[bot]"
  else a.login end;
def isbot(a): a != null and a.__typename == "Bot";
def text: (. // "") | gsub("\r\n"; "\n") | sub("\\s+$"; "");
def gist: text | split("\n") | map(select(test("\\S"))) | (.[0] // "") | if length > 100 then .[0:100] + "…" else . end;
def known($k): any($known[]; . == $k);
def loc: (.path // "unknown") + (if (.line // .originalLine) != null then ":" + ((.line // .originalLine) | tostring) else "" end)
  + (if .isOutdated then " (outdated)" else "" end);
def comment(c): "----- @" + who(c.author) + " " + ((c.createdAt // "")[0:10])
  + (if c.state == "PENDING" then " (pending, not submitted)" else "" end) + " -----\n" + (c.body | text);
def wasof(s): if (s | test("^open([ \t:]|$)")) then ((s | capture(" · was (?<w>.*)$") | .w) // "") else s end;
def plural(n; w): "\(n) \(w)" + (if n == 1 then "" else "s" end);

($meta[0].data.viewer.login) as $me
| ($meta[0].data.repository.pullRequest) as $p
| ($threads | map(.data.repository.pullRequest.reviewThreads.nodes[]) | map(
    .comments.nodes[0] as $root | (.latest.nodes | last) as $last | ($found[.id] // null) as $f
    | . + {ref: ("thread " + .id + " · comment " + ($root.databaseId | tostring)), by: who($root.author), bot: isbot($root.author), f: $f,
           why: (if $f != null or known("thread:" + .id) then "known"
                 elif .isResolved then "resolved"
                 elif $last != null and who($last.author) == $me and $last.state != "PENDING" then "answered"
                 else "" end)}
    | if $f == null then . else
        # The thread as GitHub has it (first and last 50 comments), drafts left out, oldest first.
        ([.comments.nodes[], .latest.nodes[]] | map(select(.state != "PENDING")) | unique_by(.databaseId)
          | map(. + {mine: (who(.author) == $me)})) as $all
        | ([$f.last, $f.posted] | max) as $L
        | (if $L > 0 then ([$all[] | select(.databaseId <= $L)] | length) + (if $f.posted > $f.last then 0 else $f.after end)
           else 1 + $f.replies end) as $held
        | ($all[$held:]) as $new
        | ($new | map(select(.mine | not))) as $others
        | (.isResolved and who(.resolvedBy) != $me) as $res
        | ($f.status | test("^(open|queued|implemented)")) as $unsettled
        | (if ($others | length) > 0 then $new else [] end) as $take
        | ($f.rounds + (if ($take | length) > 0 and $f.posted > 0 then 1 else 0 end)) as $base
        | . + {take: [foreach $take[] as $c ({n: $base}; if $c.mine then .n += 1 else . end;
                       $c + {round: (if $c.mine then .n else null end)})],
               fromposted: (($take | length) > 0 and $f.posted > 0),
               resolver: (if $res then who(.resolvedBy) else null end),
               date: ($others | last | .createdAt // "" | .[0:10])}
        | . + {change: (if $res and $unsettled then "fixed"
                        elif ($take | length) > 0 and $res then "resolved"
                        elif ($take | length) > 0 then "reopen"
                        else "" end)}
        | . + {status: (if .change == "fixed" then "fixed: thread resolved on GitHub by @\(.resolver)"
                        elif .change == "reopen" then "open: reviewer replied \(.date)"
                          + (wasof($f.status) as $w | if $w == "" then "" else " · was " + $w end)
                        else $f.status end)}
      end)) as $T
| ($reviews | map(.[]?) | map(select(.state != "PENDING" and .login != $me))) as $R0
| ($R0 | map(select(.body | text | test("\\S")))
    | map(. + {ref: "review \(.id)", why: (if known("review:\(.id)") then "known" else "" end)})) as $R
| ($comments | map(.[]?) | map(select(.login != $me))
    | map(. + {ref: "pr-comment \(.id)", why: (if known("pr-comment:\(.id)") then "known" else "" end)})) as $C
| ($T | map(select(.why == ""))) as $Tn | ($R | map(select(.why == ""))) as $Rn | ($C | map(select(.why == ""))) as $Cn
| ($T | map(select(.why == "known" and (.change // "") != ""))) as $Tk
| (if $rid == "" then "" else " already in " + $rid end) as $inrid
| [ "PR #\($p.number) · \($p.title) · \($p.url) · \($p.state | ascii_downcase) · by @\(who($p.author)) · you: @\($me)",
    (if $rid == "" then "refresh: no (no open review of this PR; a new review)"
     else "refresh: \($rid) (\($rfile)); new: what it has no ref: for; changed: its threads with new comments or resolved" end),
    "threads: \($T | length) · \($Tn | length) new, \($T | map(select(.why == "resolved")) | length) resolved, \($T | map(select(.why == "answered")) | length) last comment yours"
      + (if $rid == "" then "" else ", \($T | map(select(.why == "known")) | length)\($inrid)"
           + " (\($Tk | map(select(.change == "reopen")) | length) reviewer replied, \($Tk | map(select(.change != "reopen")) | length) resolved on GitHub)" end),
    "review bodies: \($Rn | length) new, \(($R0 | length) - ($R | length)) without text"
      + (if $rid == "" then "" else ", \($R | map(select(.why == "known")) | length)\($inrid)" end),
    "conversation comments: \($Cn | length) new"
      + (if $rid == "" then "" else ", \($C | map(select(.why == "known")) | length)\($inrid)" end),
    "",
    "## Threads (new)",
    "",
    ($Tn[] | "### \(.ref)", "where: \(loc) · by: @\(.by)" + (if .bot then " · bot" else "" end),
       "url: \(.comments.nodes[0].url)",
       (if .comments.totalCount > (.comments.nodes | length) then "(first \(.comments.nodes | length) of \(.comments.totalCount) comments)" else empty end),
       (.comments.nodes[] | comment(.)), ""),
    (if $rid == "" then empty else
      "## Threads already in \($rid) (changed)",
      "<!-- Each heading names the finding. status: is the line to write. take: the comments to add, in order, after the",
      "     finding'"'"'s last exchange line (before commit:): ----- round N ----- blocks as round records (round N: <text>,",
      "     then round N posted: <url>), ----- @who ----- blocks as reply @who: <text>. -->",
      "",
      ($Tk[] | "### \(.f.id) · \(.ref)", "where: \(loc) · by: @\(.by)" + (if .bot then " · bot" else "" end),
         "was: \(.f.status)",
         "change: " + (if .change == "reopen" then "reviewer replied \(.date): reopen"
                       elif .change == "fixed" then "resolved on GitHub by @\(.resolver): mark fixed"
                       else "resolved on GitHub by @\(.resolver): status stays (already decided)" end),
         "status: \(.status)",
         (if (.take | length) == 0 then empty else
            "take: " + ([(if .fromposted then "round \(.f.rounds + 1) from the current reply: (with {commit} filled in as posted), posted: URL and commit: (as round \(.f.rounds + 1) commit:, when it has one)" else empty end),
                         plural(.take | length; "comment")]
                        + (if .fromposted and .change == "reopen" then ["then a fresh empty reply: and posted:"] else [] end) | join(" · ")),
            (.take[] | if .round != null
               then "----- round \(.round) · your reply on GitHub · @\(who(.author)) \((.createdAt // "")[0:10]) · \(.url) -----\n" + (.body | text)
               else comment(.) end)
          end),
         (if .comments.totalCount > 100 then "(\(.comments.totalCount) comments: only the first and last 50 were read; check the thread on GitHub)" else empty end),
         ""),
      "" end),
    "## Review bodies (new)",
    "",
    ($Rn[] | "### \(.ref)", "where: PR · by: @\(.login)" + (if .bot then " · bot" else "" end) + " · state: \(.state | ascii_downcase)",
       "url: \(.url)", (.body | text), ""),
    "## Conversation comments (new)",
    "",
    ($Cn[] | "### \(.ref)", "where: PR · by: @\(.login)" + (if .bot then " · bot" else "" end), "url: \(.url)", (.body | text), ""),
    "## Not imported",
    "<!-- For reference only (e.g. a bot summary repeating these threads); never findings. -->",
    "",
    ($T[] | select(.why == "answered") | "- last comment yours · \(.ref) · \(loc) · @\(.by): \(.comments.nodes[0].body | gist)"),
    ($T[] | select(.why == "resolved") | "- resolved · \(.ref) · \(loc) · @\(.by): \(.comments.nodes[0].body | gist)"),
    ($T[] | select(.why == "known" and (.change // "") == "") | "- in \($rid)" + (if .f != null then " as \(.f.id)" else "" end)
       + (if .isResolved then " (resolved)" else "" end) + " · \(.ref) · \(loc) · @\(.by): \(.comments.nodes[0].body | gist)"),
    ($R[] | select(.why == "known") | "- in \($rid) · \(.ref) · @\(.login): \(.body | gist)"),
    ($C[] | select(.why == "known") | "- in \($rid) · \(.ref) · @\(.login): \(.body | gist)")
  ] | .[]
'

cmd_pr_import() {
  local key="" pr="" rn="" repo="" arg tdir f n hpr rfile="" rid="" tmp out rc=0 known found
  local usage="usage: devlog.sh pr-import [KEY] [Rn] <PR number | #N | URL>, or pr-import [KEY] Rn"
  for arg in "$@"; do
    if printf '%s\n' "$arg" | grep -qxE "$KEY_RE"; then key=$(upper "$arg")
    elif printf '%s\n' "$arg" | grep -qxE '[rR][0-9]+'; then rn=$((10#${arg#?}))
    elif printf '%s\n' "$arg" | grep -qxE '#?[0-9]+'; then pr=${arg#\#}
    elif printf '%s\n' "$arg" | grep -qE '^https?://github\.com/[^/]+/[^/]+/pull/[0-9]+'; then
      repo=$(printf '%s\n' "$arg" | sed -E 's#^https?://github\.com/([^/]+/[^/]+)/pull/.*#\1#')
      pr=$(printf '%s\n' "$arg" | sed -E 's#^https?://github\.com/[^/]+/[^/]+/pull/([0-9]+).*#\1#')
    else echo "$usage" >&2; return 2; fi
  done
  [ -n "$pr" ] || [ -n "$rn" ] || { echo "$usage" >&2; return 2; }
  have_jq || { echo "$JQ_MISSING"; return 1; }
  command -v gh >/dev/null 2>&1 || { echo "devlog needs the GitHub CLI (gh) to import a PR, and it isn't installed."; return 1; }
  [ -n "$key" ] || key=$(ticket_from_path "$PWD")
  [ -n "$key" ] || { echo "No ticket key: name one (devlog.sh pr-import KEY <PR>)."; return 1; }
  tdir="$(ws_dir "$(ws_for_key "$key")")/tickets/$key"
  [ -f "$tdir/ticket.md" ] || { echo "$key isn't tracked"; return 1; }
  # A refresh of review Rn: it must be an open review imported from a PR (that PR, when one is given too).
  if [ -n "$rn" ]; then
    for f in "$tdir"/reviews/R[0-9]*-*.md; do
      [ -f "$f" ] || continue
      n=$(review_num "$f")
      printf '%s\n' "$n" | grep -qxE '[0-9]+' || continue
      [ "$((10#$n))" -eq "$rn" ] && rfile="$f"
    done
    [ -n "$rfile" ] || { echo "$key has no review R$rn"; return 1; }
    case " $(review_closed "$tdir/ticket.md" | tr '\n' ' ')" in
      *" $rn "*) echo "R$rn is closed, and a closed review isn't refreshed (importing its PR again starts a new review)."; return 1 ;;
    esac
    hpr=$(sed -n 2p "$rfile" | sed -nE 's/.*source:[ 	]*import[ 	]*\(PR #([0-9]+).*/\1/p')
    [ -n "$hpr" ] || { echo "R$rn wasn't imported from a GitHub PR (its header has no \`source: import (PR #N\`); nothing to refresh."; return 1; }
    [ -z "$pr" ] || [ "$pr" = "$hpr" ] || { echo "R$rn is PR #$hpr's review, not PR #$pr's."; return 1; }
    pr=$hpr
  fi
  if [ -z "$repo" ]; then
    repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>/dev/null)
    [ -n "$repo" ] || { echo "Can't tell which GitHub repository PR $pr is in: run from its clone, or give the PR's URL."; return 1; }
  fi
  [ -n "$rfile" ] || rfile=$(pr_open_review "$tdir" "$pr")
  [ -n "$rfile" ] && rid="R$((10#$(review_num "$rfile")))"
  mkdir -p "$SCRATCH" || return 1
  tmp="$SCRATCH/.pr-import-$$"
  out="$SCRATCH/pr-$key-$pr.md"
  # shellcheck disable=SC2016 # GraphQL variables
  gh api graphql -F n="$pr" -f owner="${repo%%/*}" -f name="${repo#*/}" -f query='
query($owner:String!, $name:String!, $n:Int!){ viewer{ login }
  repository(owner:$owner, name:$name){ pullRequest(number:$n){ number title url state author{ __typename login } } } }' \
    >"$tmp-meta.json" 2>"$tmp-err" || rc=1
  # shellcheck disable=SC2016 # GraphQL variables
  [ $rc -eq 0 ] && { gh api graphql --paginate -F n="$pr" -f owner="${repo%%/*}" -f name="${repo#*/}" -f query='
query($owner:String!, $name:String!, $n:Int!, $endCursor:String){ repository(owner:$owner, name:$name){ pullRequest(number:$n){
  reviewThreads(first:100, after:$endCursor){ pageInfo{ hasNextPage endCursor }
    nodes{ id isResolved isOutdated path line originalLine resolvedBy{ __typename login }
      comments(first:50){ totalCount nodes{ databaseId author{ __typename login } body url createdAt state } }
      latest: comments(last:50){ nodes{ databaseId author{ __typename login } body url createdAt state } } } } } } }' \
    >"$tmp-threads.json" 2>"$tmp-err" || rc=1; }
  # shellcheck disable=SC2016 # jq program
  [ $rc -eq 0 ] && { gh api --method GET "repos/$repo/pulls/$pr/reviews" --paginate \
    --jq '[.[] | {id, body, state, url: .html_url, login: (.user.login // "ghost"), bot: (.user.type == "Bot")}]' \
    >"$tmp-reviews.json" 2>"$tmp-err" || rc=1; }
  # shellcheck disable=SC2016 # jq program
  [ $rc -eq 0 ] && { gh api --method GET "repos/$repo/issues/$pr/comments" --paginate \
    --jq '[.[] | {id, body, url: .html_url, login: (.user.login // "ghost"), bot: (.user.type == "Bot")}]' \
    >"$tmp-comments.json" 2>"$tmp-err" || rc=1; }
  if [ $rc -ne 0 ]; then
    echo "Couldn't read PR $pr of $repo with gh:"; sed 's/^/  /' "$tmp-err"
    rm -f "$tmp"-*; return 1
  fi
  known=$( { [ -n "$rfile" ] && sed -nE 's/^ref:[ 	]*(thread|review|pr-comment)[ 	]+([^ 	]+).*$/\1:\2/p' "$rfile"; } | jq -R . | jq -s -c .)
  found='{}'
  [ -n "$rfile" ] && found=$(pr_review_threads "$rfile")
  [ -n "$found" ] || found='{}'
  if ! jq -n -r --slurpfile meta "$tmp-meta.json" --slurpfile threads "$tmp-threads.json" \
      --slurpfile reviews "$tmp-reviews.json" --slurpfile comments "$tmp-comments.json" \
      --argjson known "$known" --argjson found "$found" --arg rid "$rid" --arg rfile "$rfile" "$PR_IMPORT_JQ" >"$out" 2>"$tmp-err"; then
    echo "Couldn't read gh's output for PR $pr:"; sed 's/^/  /' "$tmp-err"
    rm -f "$tmp"-* "$out"; return 1
  fi
  rm -f "$tmp"-*
  awk '/^## / { exit } { print }' "$out" | trim_blank
  echo "candidates: $out"
}

# Read the hook's JSON stdin (if any) and print a top-level string field (nothing if absent, not a string, or the
# input isn't JSON).
HOOK_INPUT=""
read_hook_input() {
  if [ ! -t 0 ]; then HOOK_INPUT=$(cat); fi
}
hook_field() {
  [ -n "$HOOK_INPUT" ] || return 0
  # shellcheck disable=SC2016 # $k is a jq variable
  printf '%s' "$HOOK_INPUT" | jq -r --arg k "$1" 'if type == "object" and (.[$k] | type) == "string" then .[$k] else empty end' 2>/dev/null
  return 0
}

# ---------------------------------------------------------------------------------------------------------------
# GitHub write guard (PreToolUse hook on Bash): during a /devlog:review run, refuse gh calls that write to GitHub, so
# PR replies go out only through scripts/devlog-post.sh, behind the user's permission prompt. Defence in depth, string-parsed: it reads the
# command as the shell would split it (quotes, escapes, ; & | newlines, subshells, $( ) and backticks) well enough to
# find each simple command, but it is not a shell. devlog-post.sh's own gh calls run inside the script, out of its
# sight.

# Split a shell command line (stdin) into simple commands, one per output line, words separated by \037 with quotes
# removed. A newline inside a quoted word becomes a space.
# shellcheck disable=SC2016 # awk program
GUARD_SPLIT_AWK='
function word() { if (inw) { seg = seg (nw++ ? "\037" : "") w; w = ""; inw = 0 } }
function cut() { word(); if (nw) print seg; seg = ""; nw = 0 }
{ s = s (NR > 1 ? "\n" : "") $0 }
END {
  n = length(s); q = ""; d = 0
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1); c2 = substr(s, i + 1, 1)
    if (q == "\047") { if (c == "\047") q = ""; else w = w (c == "\n" ? " " : c); continue }
    if (c == "$" && c2 == "(" || c == "<" && c2 == "(" || c == ">" && c2 == "(") { cut(); qs[++d] = q; q = ""; i++; continue }
    if (c == "`") { cut(); if (d > 0 && bt[d]) { q = qs[d]; bt[d] = 0; d-- } else { qs[++d] = q; bt[d] = 1; q = "" }; continue }
    if (q == "\"") {
      if (c == "\"") q = ""
      else if (c == "\\" && c2 ~ /[\\"$`]/) { w = w c2; i++ }
      else w = w (c == "\n" ? " " : c)
      continue
    }
    if (c == "\\") { if (c2 == "\n") i++; else { w = w c2; inw = 1; i++ }; continue }
    if (c == "\047" || c == "\"") { q = c; inw = 1; continue }
    if (c == ")" && d > 0 && !bt[d]) { cut(); q = qs[d]; d--; continue }
    if (c ~ /[;&|()\n]/) { cut(); continue }
    if (c ~ /[ \t]/) { word(); continue }
    w = w c; inw = 1
  }
  cut()
}'

# Print why the command line $1 writes to GitHub through gh, and succeed; fail (print nothing) when it doesn't.
gh_write_reason() { # COMMAND [DEPTH]
  local depth=${2:-0} line n i j w a m b method fields input graphql mut t
  [ "$depth" -le 3 ] || return 1
  while IFS= read -r line; do
    t=()
    IFS=$'\037' read -r -a t <<EOF
$line
EOF
    n=${#t[@]}; i=0
    # Skip what comes before the command word: assignments, keywords, wrappers and their options.
    while [ $i -lt $n ]; do
      w=${t[$i]}
      case "$w" in
        [A-Za-z_]*=*) case "${w%%=*}" in *[!A-Za-z0-9_]*) break ;; esac; i=$((i + 1)) ;;
        command|builtin|exec|nohup|time|nice|'!'|'{'|'}'|then|do|else|elif|if|while|until) i=$((i + 1)) ;;
        env|sudo|doas|xargs)
          i=$((i + 1))
          while [ $i -lt $n ]; do
            a=${t[$i]}
            case "$a" in
              -I|-n|-P|-L|-d|-E|-s|-J|-R|-S|-u|-g|-C|-U) i=$((i + 2)) ;;
              -*) i=$((i + 1)) ;;
              [A-Za-z_]*=*) case "${a%%=*}" in *[!A-Za-z0-9_]*) break ;; esac; i=$((i + 1)) ;;
              *) break ;;
            esac
          done ;;
        *) break ;;
      esac
    done
    [ $i -lt $n ] || continue
    b=${t[$i]##*/}
    case "$b" in
      bash|sh|zsh|dash|ksh)
        for ((j = i + 1; j < n; j++)); do
          case "${t[$j]}" in
            --) break ;;
            -*c*) [ $((j + 1)) -lt $n ] && gh_write_reason "${t[$((j + 1))]}" $((depth + 1)) && return 0; break ;;
            -*) ;;
            *) break ;;
          esac
        done
        continue ;;
      eval)
        gh_write_reason "${t[*]:$((i + 1))}" $((depth + 1)) && return 0
        continue ;;
      gh) ;;
      *) continue ;;
    esac
    case "${t[$((i + 1))]:-}" in
      pr)
        case "${t[$((i + 2))]:-}" in
          comment|review|merge|close|edit) echo "gh pr ${t[$((i + 2))]}"; return 0 ;;
        esac ;;
      issue) echo "gh issue ${t[$((i + 2))]:-}"; return 0 ;;
      api)
        method="" fields="" input="" graphql="" mut=""
        for ((j = i + 2; j < n; j++)); do
          a=${t[$j]}
          case "$a" in *[Mm][Uu][Tt][Aa][Tt][Ii][Oo][Nn]*) mut=1 ;; esac
          case "$a" in
            -X|--method) j=$((j + 1)); method=${t[$j]:-} ;;
            --method=*) method=${a#--method=} ;;
            -X*) method=${a#-X} ;;
            -f|-F|--field|--raw-field)
              fields=1; j=$((j + 1))
              case "${t[$j]:-}" in *[Mm][Uu][Tt][Aa][Tt][Ii][Oo][Nn]*) mut=1 ;; esac ;;
            --field=*|--raw-field=*|-f*|-F*) fields=1 ;;
            --input) input=1; j=$((j + 1)) ;;
            --input=*) input=1 ;;
            graphql) graphql=1 ;;
          esac
        done
        m=$(printf '%s' "$method" | tr '[:lower:]' '[:upper:]')
        if [ -n "$graphql" ]; then
          [ -n "$mut" ] && { echo "gh api graphql with a mutation"; return 0; }
          [ -n "$input" ] && { echo "gh api graphql --input (the query can't be checked for a mutation)"; return 0; }
        elif [ -n "$m" ]; then
          case "$m" in GET|HEAD) ;; *) echo "gh api --method $m"; return 0 ;; esac
        elif [ -n "$fields$input" ]; then
          echo "gh api with -f/-F/--input and no --method GET (gh sends a POST)"; return 0
        fi ;;
    esac
  done <<EOF
$(printf '%s\n' "$1" | awk "$GUARD_SPLIT_AWK")
EOF
  return 1
}

# Slash commands that don't start a new task: they leave the session's current skill run as it was.
GUARD_PASSIVE_COMMANDS=" reload-plugins compact context cost usage model config status statusline hooks memory mcp"
GUARD_PASSIVE_COMMANDS="$GUARD_PASSIVE_COMMANDS permissions agents output-style help doctor resume rename export ide vim theme "

# Succeed when the session (transcript FILE) is in a /devlog:review run: the skill of the latest user turn that
# started one is devlog:review. A turn starts one with a slash command (other than GUARD_PASSIVE_COMMANDS) or with the
# first Skill tool call answering a plain prompt; Skill calls later in the same turn run inside that skill (the
# review's code-review, an implement hand-off) and leave it current. Plain prompts without one (decisions in the
# step-through) keep the current skill. Fails (lets gh through) when the transcript is missing or unreadable.
in_review_run() { # FILE
  [ -n "$1" ] && [ -r "$1" ] || return 1
  local cur
  # Events, one per line: P (a plain user prompt), C<TAB>name (a slash command), S<TAB>name (a Skill tool call).
  cur=$(jq -R -r '
    fromjson? | select(type == "object" and (.isSidechain | not) and (.isMeta | not) and (.isCompactSummary | not))
    | (.message.content? // null) as $c
    | if .type == "user" and ($c | type) == "string" then
        if ($c | test("<command-name>")) then
          ($c | capture("<command-name>/?(?<n>[^<[:space:]]+)</command-name>")? | "C\t" + .n)
        elif ($c | test("^[[:space:]]*<(local-command-|command-)")) then empty
        else "P" end
      elif .type == "user" and ($c | type) == "array" then
        if any($c[]; type == "object" and .type == "tool_result") then empty else "P" end
      elif .type == "assistant" and ($c | type) == "array" then
        $c[] | select(type == "object" and .type == "tool_use" and .name == "Skill")
        | .input.skill | strings | "S\t" + ltrimstr("/")
      else empty end
  ' "$1" 2>/dev/null | awk -F '\t' -v passive="$GUARD_PASSIVE_COMMANDS" '
    $1 == "P" { started = 0; next }
    $1 == "C" { if (index(passive, " " $2 " ")) next; cur = $2; started = 1; next }
    $1 == "S" { if (!started) { cur = $2; started = 1 }; next }
    END { print cur }
  ')
  [ "$cur" = devlog:review ]
}

# PreToolUse hook on Bash: during a /devlog:review run (see in_review_run), refuse a command that writes to GitHub
# through gh (see gh_write_reason). Anything else, and every gh call outside a review run, passes untouched.
cmd_hook_pre_bash() {
  read_hook_input
  case "$HOOK_INPUT" in *gh*) ;; *) return 0 ;; esac
  have_jq || return 0
  local cmd why
  cmd=$(printf '%s' "$HOOK_INPUT" | jq -r '.tool_input.command // empty | strings' 2>/dev/null)
  [ -n "$cmd" ] || return 0
  why=$(gh_write_reason "$cmd") || return 0
  in_review_run "$(hook_field transcript_path)" || return 0
  jq -n --arg r "devlog guard: refused \`$why\`, a write to GitHub. devlog posts PR replies only through scripts/devlog-post.sh (/devlog:review post), which asks the user's permission on every real run; other gh writes are refused. Don't work around this guard (no other tool, wrapper or API path). If the user wants this done, tell them what to run in their own terminal." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}

# ---------------------------------------------------------------------------------------------------------------

cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  config) cmd_config "$@" ;;
  workspace) cmd_workspace "$@" ;;
  dir) cmd_dir "$@" ;;
  scratch) cmd_scratch "${1:-}" ;;
  ticket) ticket_from_path "${1:-$PWD}" ;;
  jira-site) [ -n "${1:-}" ] || { echo "usage: devlog.sh jira-site KEY" >&2; exit 2; }
    jira_for_key "$1" ;;
  init-ticket) [ -n "${1:-}" ] || { echo "usage: devlog.sh init-ticket KEY [path]" >&2; exit 2; }
    cmd_init_ticket "$@" ;;
  commit) cmd_commit "${1:-}" ;;
  sync) cmd_sync "${1:-}" ;;
  repo-state) cmd_repo_state "$@" ;;
  current) cmd_current "$@" ;;
  resume) cmd_resume "$@" ;;
  status) cmd_status "$@" ;;
  review-next) cmd_review next "$@" ;;
  review-show) cmd_review show "$@" ;;
  review-list) cmd_review list "$@" ;;
  review-table) cmd_review table "$@" ;;
  pr-import) cmd_pr_import "$@" ;;
  output-style) cmd_output_style "$@" ;;
  hook-start) cmd_hook_start ;;
  hook-post-bash) cmd_hook_post_bash ;;
  hook-pre-bash) cmd_hook_pre_bash ;;
  *) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2 ;;
esac
