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
#   review-next [KEY] [Rn]   read-only, for /devlog:review next: the next open finding of review Rn (default: the
#                            highest-numbered review not closed with open or queued findings, else the highest not
#                            closed) of KEY
#                            (default: the repo's ticket), with its header line and batch line; with none open, says
#                            so with the batch and rollup lines. The step-through protocol card comes from the
#                            PostToolUse hook (hook-post-bash)
#   output-style enable|disable [PROJECT-DIR]
#                            set (enable) or remove (disable) "outputStyle": "devlog:assistant" in the project's
#                            .claude/settings.local.json (default: $CLAUDE_PROJECT_DIR, else cwd), keeping its other
#                            keys; disable warns when .claude/settings.json or ~/.claude/settings.json still sets one
#   hook-start               SessionStart hook: resume from local files (no sync, no network)
#   hook-pre-ask             PreToolUse hook on AskUserQuestion: refuse a review finding's dialog (R<n>.<m>) when the
#                            transcript has no reply text presenting it since the last review-next
#   hook-post-bash           PostToolUse hook on Bash: after review-next printed a finding, add its protocol card
#                            to the session's context (additionalContext)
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
# compaction; the PreToolUse hook on AskUserQuestion refuses a finding's dialog not preceded by its presentation.
# Read-only. Review file format: templates/workspace/README.md ("Reviews").

review_num() { local b; b=$(basename "$1"); b=${b#R}; printf '%s\n' "${b%%-*}"; }

review_has_pending() { grep -qE '^status:[ 	]*(open|queued)([ 	:]|$)' "$1"; }

# The review numbers closed in ticket.md FILE: rollup lines checked off, `- [x] R<n> ...`.
review_closed() { section "$1" Reviews | sed -nE 's/^- \[[xX]\][ 	]+R([0-9]+)([ 	].*)?$/\1/p'; }

# Print the first open finding of FILE (review RID) with its header and batch line; or, with none
# open, say so with the batch line and ROLLUP.
render_review_next() { # FILE RID ROLLUP
  awk -v rid="$2" -v rollup="$3" -v file="$1" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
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
    /^## / { sec = trim(substr($0, 4)); cur = 0; next }
    sec == "Batch" { if ($0 ~ /^queued:/) bq = $0; else if ($0 ~ /^interactions:/) bi = $0; next }
    sec == "Findings" && /^### / { cur = ++nf; body[nf] = $0 "\n"; id[nf] = $2; next }
    cur {
      body[cur] = body[cur] $0 "\n"
      if ($0 ~ /^where:/ && wl[cur] == "") wl[cur] = $0
      if ($0 ~ /^status:/) st[cur] = $0
    }
    END {
      for (i = 1; i <= nf; i++) if (st[i] ~ /^status:[ \t]*open([ \t:]|$)/) { nopen++; if (!pick) pick = i }
      printf "review: %s (%s)\n", rid, file
      if (!pick) {
        printf "%s: no open findings (%d finding%s)\n", rid, nf, (nf == 1 ? "" : "s")
        printf "batch line: %s\n", batchline()
        if (rollup != "") printf "rollup: %s\n", rollup
        exit
      }
      f = id[pick]; w = wl[pick]; sub(/^where:[ \t]*/, "", w)
      k = split(w, p, " · "); where = trim(p[1]); sev = src = ""
      for (j = 2; j <= k; j++) {
        if (p[j] ~ /^severity:/) { sev = p[j]; sub(/^severity:[ \t]*/, "", sev); sev = trim(sev) }
        else if (p[j] ~ /^source:/) { src = p[j]; sub(/^source:[ \t]*/, "", src); src = trim(src) }
      }
      if (where == "") where = "unknown"
      b = body[pick]; while (b ~ /\n\n$/) sub(/\n$/, "", b)
      printf "header: %s%s%s · %s (%d of %d; %d open)\n\n", f, (sev != "" ? " · " sev : ""), (src != "" ? " · " src : ""), where, pick, nf, nopen
      printf "%s\n", b
      printf "batch line: %s\n", batchline()
    }
  ' "$1"
}

# The step-through protocol card for finding ID, given to the session by the PostToolUse hook on review-next.
review_card() { # ID
  printf 'Protocol for %s (devlog:review next; follow it for this finding and every next one, whatever earlier replies did):\n' "$1"
  echo "1. First read the code at the location and its callers (for a spec finding, also the spec section and D entry it cites)."
  echo "2. Write the presentation as reply text, in this order: the header line; a synopsis paragraph; context; \"Recommendation: <resolution>. <why>\"; the batch line, last."
  printf '3. Then, in the same reply and after that text, call AskUserQuestion: one question "%s: how do you want to resolve it?", header "%s", options Accept (the recommendation in a few words) and Dismiss ("Not a real issue (reason optional, in notes)"). A %s dialog with no reply text presenting %s since the last review-next is refused.\n' "$1" "$1" "$1" "$1"
  echo "4. Never put the presentation in the dialog, and never skip the dialog because you have a recommendation: the generic AskUserQuestion guidance does not apply here."
  echo "5. Re-ask without the presentation only after answering a question about this same finding; once it is decided, run review-next again, and the next finding gets the full presentation and dialog."
}

# Whether the transcript (JSONL) at FILE has assistant reply text naming ID since its last `devlog.sh review-next`
# call: prints seen, missing, or none (no review-next among its last entries, or unreadable). Each content block is
# its own transcript entry, so text written before a tool call precedes it in the file.
review_presented() { # FILE ID
  local out
  out=$(tail -n 400 "$1" 2>/dev/null | jq -R -r -s --arg id "$2" '
    ($id | gsub("\\."; "\\.")) as $re
    | [split("\n")[] | fromjson? | select(type == "object" and .type == "assistant" and (.isSidechain | not))
        | .message.content | arrays | .[] | objects] as $b
    | ([range($b | length) | select($b[.].type == "tool_use" and $b[.].name == "Bash"
        and (($b[.].input.command // "") | strings | test("devlog\\.sh\"?[ \t]+review-next")))] | last) as $i
    | if $i == null then "none"
      elif any($b[$i + 1:][]; .type == "text" and ((.text // "") | strings
        | test("(?<![0-9A-Za-z])" + $re + "(?![0-9])"))) then "seen"
      else "missing" end' 2>/dev/null)
  printf '%s\n' "${out:-none}"
}

# PreToolUse hook on AskUserQuestion: refuse a finding's dialog (header or question `R<n>.<m>`) when no reply text
# presenting that finding was written since the last review-next. Anything else, or anything unreadable, passes.
cmd_hook_pre_ask() {
  read_hook_input
  have_jq || return 0
  local id tp seen
  id=$(printf '%s' "$HOOK_INPUT" | jq -r '[.tool_input.questions[]? | objects | (.header, .question) | strings
    | capture("^(?<id>R[0-9]+\\.[0-9]+)(:|$)").id] | first // empty' 2>/dev/null)
  [ -n "$id" ] || return 0
  tp=$(hook_field transcript_path)
  [ -n "$tp" ] && [ -f "$tp" ] || return 0
  seen=$(review_presented "$tp" "$id")
  # The transcript may lag the reply by a moment: look once more before refusing.
  if [ "$seen" = missing ]; then sleep 1; seen=$(review_presented "$tp" "$id"); fi
  [ "$seen" = missing ] || return 0
  jq -n --arg r "Refused: devlog's review step-through presents each finding as reply text before its dialog, and no reply text presenting $id follows the last devlog.sh review-next. Write the presentation now as reply text (the header line; a synopsis paragraph; context; \"Recommendation: <resolution>. <why>\"; the batch line, last), then call AskUserQuestion for $id again in the same reply. Never put the presentation in the dialog." \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
}

# PostToolUse hook on Bash: after a review-next call that printed a finding, add the protocol card for it to the
# session's context. Any other command passes untouched.
cmd_hook_post_bash() {
  read_hook_input
  case "$HOOK_INPUT" in *review-next*) ;; *) return 0 ;; esac
  have_jq || return 0
  local cmd out id
  cmd=$(printf '%s' "$HOOK_INPUT" | jq -r '.tool_input.command // empty | strings' 2>/dev/null)
  printf '%s\n' "$cmd" | grep -qE 'devlog\.sh"?[[:space:]]+review-next' || return 0
  out=$(printf '%s' "$HOOK_INPUT" | jq -r '.tool_response | if type == "object" then (.stdout // "") else . end | strings' 2>/dev/null)
  id=$(printf '%s\n' "$out" | sed -nE 's/^header: (R[0-9]+\.[0-9]+)([ 	].*)?$/\1/p' | head -n 1)
  [ -n "$id" ] || id=$(printf '%s\n' "$out" | sed -nE 's/^### (R[0-9]+\.[0-9]+)([ 	].*)?$/\1/p' | head -n 1)
  [ -n "$id" ] || return 0
  jq -n --arg c "$(review_card "$id")" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $c}}'
}

cmd_review_next() {
  local key="" rn="" tdir f n file="" best="" bestn=-1 hi="" hin=-1 rollup closed any=""
  while [ $# -gt 0 ]; do
    if printf '%s\n' "$1" | grep -qxE "$KEY_RE"; then key=$(upper "$1")
    elif printf '%s\n' "$1" | grep -qxE '[rR][0-9]+'; then rn=${1#?}
    else echo "usage: devlog.sh review-next [KEY] [Rn]" >&2; return 2; fi
    shift
  done
  [ -n "$key" ] || key=$(ticket_from_path "$PWD")
  [ -n "$key" ] || { echo "No ticket key: name one (devlog.sh review-next KEY [Rn])."; return 1; }
  tdir="$(ws_dir "$(ws_for_key "$key")")/tickets/$key"
  [ -f "$tdir/ticket.md" ] || { echo "$key isn't tracked"; return 1; }
  closed=" $(review_closed "$tdir/ticket.md" | tr '\n' ' ')"
  for f in "$tdir"/reviews/R[0-9]*-*.md; do
    [ -f "$f" ] || continue
    n=$(review_num "$f")
    printf '%s\n' "$n" | grep -qxE '[0-9]+' || continue
    if [ -n "$rn" ]; then [ "$n" -eq "$rn" ] && file="$f"; continue; fi
    any=1
    case "$closed" in *" $((10#$n)) "*) continue ;; esac
    [ "$n" -gt "$hin" ] && { hin=$n; hi="$f"; }
    review_has_pending "$f" && [ "$n" -gt "$bestn" ] && { bestn=$n; best="$f"; }
  done
  if [ -n "$rn" ]; then
    [ -n "$file" ] || { echo "$key has no review R$rn"; return 1; }
  else
    file="${best:-$hi}"
    [ -n "$file" ] || { echo "$key has no ${any:+open }reviews"; return 1; }
  fi
  n=$(review_num "$file"); n=$((10#$n))
  rollup=$(section "$tdir/ticket.md" Reviews | grep -E "^- (\[[ xX]\] )?R$n([ 	]|$)" | head -n 1)
  render_review_next "$file" "R$n" "$rollup"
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
  review-next) cmd_review_next "$@" ;;
  output-style) cmd_output_style "$@" ;;
  hook-start) cmd_hook_start ;;
  hook-pre-ask) cmd_hook_pre_ask ;;
  hook-post-bash) cmd_hook_post_bash ;;
  *) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2 ;;
esac
