#!/usr/bin/env bash
# devlog helper. Portable across macOS (bash 3.2, BSD userland) and Linux (GNU userland):
# no associative arrays, no sed -i, no GNU-only flags, no jq.
#
# Usage: devlog.sh <command> [args]
#   config                   show effective settings and where each comes from
#   config get KEY           print one setting (DEVLOG_DIR or DEVLOG_SCRATCH)
#   config set KEY PATH      record a setting in the config file (does not move anything)
#   config unset KEY         remove a setting from the config file (back to the default)
#   dir                      print the devlog data directory
#   scratch [NAME]           create and print the scratch directory, or a NAME subdirectory of it
#   ticket [path]            print the ticket key for the repo at path (default: cwd): branch prefix,
#                            else `git config devlog.ticket`
#   init-ticket KEY [path]   create tickets/KEY from the template if missing; print its directory
#   commit MESSAGE           commit all devlog changes, if any
#   sync [MESSAGE]           commit, then pull (rebase) and push when origin exists and the network is up
#   snapshot KEY [path]      append the code repo's git state at path to tickets/KEY/log.md
#   resume [--nosync] [--key KEY] [path]
#                            sync (unless --nosync), then print resume context for KEY (default: branch ticket)
#   hook-start               SessionStart hook: resume, skipping sync after /clear or compaction
#   hook-end                 SessionEnd hook: snapshot, commit, push
#
# Settings, highest precedence first: environment variable, config file, default.
#   DEVLOG_DIR      devlog data repo           default: ~/devlog
#   DEVLOG_SCRATCH  scratch for temporary files default: ${XDG_CACHE_HOME:-~/.cache}/devlog
# Config file: $DEVLOG_CONFIG, else ${XDG_CONFIG_HOME:-~/.config}/devlog/config, with KEY=value lines.

set -u

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
CONFIG_FILE="${DEVLOG_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/devlog/config}"
CONFIG_KEYS="DEVLOG_DIR DEVLOG_SCRATCH"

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

r=$(resolve DEVLOG_DIR); DEVLOG_SRC="${r%%|*}"; DEVLOG="${r#*|}"
r=$(resolve DEVLOG_SCRATCH); SCRATCH_SRC="${r%%|*}"; SCRATCH="${r#*|}"
unset r

# Never let a hook hang on credential or host-key prompts.
export GIT_TERMINAL_PROMPT=0
: "${GIT_SSH_COMMAND:=ssh -o BatchMode=yes -o ConnectTimeout=5}"
export GIT_SSH_COMMAND

g() { git -C "$DEVLOG" "$@"; }

now() { date '+%Y-%m-%d %H:%M'; }

host() { hostname -s 2>/dev/null || hostname 2>/dev/null || echo unknown; }

# Read the hook's JSON stdin (if any) and pull out a top-level string field without jq.
HOOK_INPUT=""
read_hook_input() {
  if [ ! -t 0 ]; then HOOK_INPUT=$(cat); fi
}
hook_field() {
  printf '%s' "$HOOK_INPUT" | tr -d '\n' | sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p"
}

# Ticket key for the repo at path: a KEY-123 prefix on the branch name, else the repo's `devlog.ticket` git config.
ticket_from_path() {
  local path="${1:-$PWD}" branch key
  branch=$(git -C "$path" rev-parse --abbrev-ref HEAD 2>/dev/null) || return 0
  key=$(printf '%s\n' "$branch" | grep -oE '^[A-Za-z][A-Za-z0-9]*-[0-9]+')
  if [ -z "$key" ]; then
    key=$(git -C "$path" config --get devlog.ticket 2>/dev/null | grep -xE '[A-Za-z][A-Za-z0-9]*-[0-9]+')
  fi
  [ -n "$key" ] && printf '%s\n' "$key" | tr '[:lower:]' '[:upper:]'
  return 0
}

online() {
  command -v ping >/dev/null 2>&1 || return 1
  case "$(uname -s)" in
    Darwin | *BSD) ping -c 1 -t 2 1.1.1.1 >/dev/null 2>&1 ;; # -t: overall timeout in seconds
    *) ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1 ;;              # -W: reply timeout in seconds
  esac
}

has_origin() { g remote get-url origin >/dev/null 2>&1; }

# Print why sync is not possible, or nothing if it is.
sync_blocker() {
  if ! has_origin; then echo "no origin remote"
  elif ! online; then echo "offline (1.1.1.1 unreachable)"
  fi
}

commit_all() {
  local msg="${1:-devlog: update ($(host))}"
  g add -A >/dev/null 2>&1 || return 1
  if ! g diff --cached --quiet 2>/dev/null; then
    g commit -q -m "$msg" >/dev/null 2>&1 || { echo "commit failed in $DEVLOG"; return 1; }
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

# Prints a one-line sync status.
cmd_sync() {
  local blocker err
  commit_all "${1:-}" || return 1
  blocker=$(sync_blocker)
  if [ -n "$blocker" ]; then echo "sync skipped: $blocker"; return 0; fi
  err=$(pull) || { echo "sync: $err"; return 1; }
  err=$(push) || { echo "sync: pulled, $err"; return 1; }
  echo "sync: up to date with origin"
}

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

cmd_init_ticket() {
  local key="$1" path="${2:-$PWD}" dir branch
  dir="$DEVLOG/tickets/$key"
  if [ ! -f "$dir/ticket.md" ]; then
    mkdir -p "$dir"
    branch=$(git -C "$path" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
    sed -e "s|{{KEY}}|$key|g" -e "s|{{BRANCH}}|$branch|g" -e "s|{{DATE}}|$(now)|g" \
      "$PLUGIN_ROOT/templates/ticket.md" >"$dir/ticket.md"
    printf '# %s log\n\n## %s — created (%s)\n' "$key" "$(now)" "$(host)" >"$dir/log.md"
  fi
  echo "$dir"
}

cmd_snapshot() {
  local key="$1" path="${2:-$PWD}" log line branch head dirty last
  log="$DEVLOG/tickets/$key/log.md"
  [ -f "$log" ] || return 0
  git -C "$path" rev-parse --git-dir >/dev/null 2>&1 || return 0
  branch=$(git -C "$path" rev-parse --abbrev-ref HEAD 2>/dev/null)
  head=$(git -C "$path" rev-parse --short HEAD 2>/dev/null)
  dirty=$(git -C "$path" status --porcelain 2>/dev/null | grep -c . || true)
  line="git: $branch @ $head, $dirty uncommitted path(s)"
  # Skip if the code repo has not changed since the last snapshot.
  last=$(grep '^git: ' "$log" | tail -n 1)
  [ "$line" = "$last" ] && return 0
  printf '\n## %s — session end (%s)\n%s\n' "$(now)" "$(host)" "$line" >>"$log"
}

valid_key() {
  case " $CONFIG_KEYS " in *" $1 "*) return 0 ;; esac
  echo "unknown setting: $1 (expected one of: $CONFIG_KEYS)" >&2
  return 1
}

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

cmd_config() {
  local sub="${1:-show}" key value env_val mroot settings
  case "$sub" in
    show)
      echo "Config file:    $CONFIG_FILE$([ -f "$CONFIG_FILE" ] || echo ' (not present)')"
      printf 'DEVLOG_DIR:     %s (%s)' "$DEVLOG" "$DEVLOG_SRC"
      if [ -d "$DEVLOG/.git" ]; then
        if has_origin; then printf ', git repo, origin %s\n' "$(g remote get-url origin)"
        else echo ", git repo, no origin"; fi
      else echo ", NOT a git repo"; fi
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
      case "$key" in DEVLOG_DIR) echo "$DEVLOG" ;; DEVLOG_SCRATCH) echo "$SCRATCH" ;; esac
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

cmd_scratch() {
  local name="${1:-}" dir="$SCRATCH"
  case "$name" in *..*) echo "invalid scratch name: $name" >&2; return 2 ;; esac
  [ -n "$name" ] && dir="$SCRATCH/$name"
  mkdir -p "$dir" || return 1
  echo "$dir"
}

cmd_hook_start() {
  read_hook_input
  local source cwd
  source=$(hook_field source)
  cwd=$(hook_field cwd)
  cwd="${cwd:-${CLAUDE_PROJECT_DIR:-$PWD}}"
  case "$source" in
    clear | compact) cmd_resume --nosync "$cwd" ;; # mid-session: no network
    *) cmd_resume "$cwd" ;;
  esac
}

cmd_resume() {
  local cwd="$PWD" nosync="" key="" file
  while [ $# -gt 0 ]; do
    case "$1" in
      --nosync) nosync=1 ;;
      --key) shift; key=$(printf '%s' "${1:-}" | tr '[:lower:]' '[:upper:]') ;;
      *) cwd="$1" ;;
    esac
    shift
  done

  echo "# devlog"
  if [ ! -d "$DEVLOG/.git" ]; then
    echo "Devlog repo not found at $DEVLOG (set DEVLOG_DIR, or create it). Tracking is unavailable this session."
    return 0
  fi
  echo "Devlog dir: $DEVLOG"
  echo "Scratch dir: $SCRATCH"

  [ -n "$nosync" ] || cmd_sync "devlog: leftover changes ($(host))"

  [ -n "$key" ] || key=$(ticket_from_path "$cwd")
  if [ -z "$key" ]; then
    echo "Current ticket: none (no ticket key in the branch or devlog.ticket git config; items go to inbox.md)."
  else
    file="$DEVLOG/tickets/$key/ticket.md"
    if [ ! -f "$file" ]; then
      echo "Current ticket: $key (not tracked yet; /devlog:ticket starts it)."
    else
      echo "Current ticket: $key ($file)"
      echo
      echo "## $key — Where I am"
      section "$file" "Where I am" | grep -v '^<!--.*-->$' | trim_blank
      echo
      printf 'Open items: todo %s, questions %s, follow-ups %s, ideas %s.\n' \
        "$(count '^- \[ \] T[0-9]+' "$file")" "$(count '^- \[ \] Q[0-9]+' "$file")" \
        "$(count '^- \[ \] F[0-9]+' "$file")" "$(count '^- I[0-9]+' "$file")"
    fi
  fi

  if grep -qE '^- \[' "$DEVLOG/index.md" 2>/dev/null; then
    echo
    echo "## Tracked tickets"
    grep -E '^- \[' "$DEVLOG/index.md" | head -n 20
  fi
}

cmd_hook_end() {
  read_hook_input
  local cwd key status
  [ -d "$DEVLOG/.git" ] || return 0
  cwd=$(hook_field cwd)
  cwd="${cwd:-${CLAUDE_PROJECT_DIR:-$PWD}}"
  key=$(ticket_from_path "$cwd")
  [ -n "$key" ] && cmd_snapshot "$key" "$cwd"
  status=$(cmd_sync "devlog: session end ($(host))")
  # Record skipped or failed pushes so they are visible later. "No origin" is the normal local-only setup, not news.
  case "$status" in
    "sync: up to date"* | *"no origin"*) ;;
    *) [ -n "$key" ] && [ -f "$DEVLOG/tickets/$key/log.md" ] && {
         echo "$status" >>"$DEVLOG/tickets/$key/log.md"
         commit_all "devlog: session end ($(host))"
       } ;;
  esac
  return 0
}

cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  config) cmd_config "$@" ;;
  dir) echo "$DEVLOG" ;;
  scratch) cmd_scratch "${1:-}" ;;
  ticket) ticket_from_path "${1:-$PWD}" ;;
  init-ticket) [ -n "${1:-}" ] || { echo "usage: devlog.sh init-ticket KEY [path]" >&2; exit 2; }
    cmd_init_ticket "$@" ;;
  commit) commit_all "${1:-}" ;;
  sync) cmd_sync "${1:-}" ;;
  snapshot) [ -n "${1:-}" ] || { echo "usage: devlog.sh snapshot KEY [path]" >&2; exit 2; }
    cmd_snapshot "$@" ;;
  resume) cmd_resume "$@" ;;
  hook-start) cmd_hook_start ;;
  hook-end) cmd_hook_end ;;
  *) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2; exit 2 ;;
esac
