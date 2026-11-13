#!/usr/bin/env bash
# devlog helper. Portable across macOS (bash 3.2, BSD userland) and Linux (GNU userland):
# no associative arrays, no sed -i, no GNU-only flags, no jq.
#
# Usage: devlog.sh <command> [args]
#   dir                      print the devlog data directory
#   ticket [path]            print the ticket key parsed from the git branch at path (default: cwd)
#   init-ticket KEY [path]   create tickets/KEY from the template if missing; print its directory
#   commit MESSAGE           commit all devlog changes, if any
#   sync [MESSAGE]           commit, then pull (rebase) and push when origin exists and the network is up
#   snapshot KEY [path]      append the code repo's git state at path to tickets/KEY/log.md
#   resume [--nosync] [--key KEY] [path]
#                            sync (unless --nosync), then print resume context for KEY (default: branch ticket)
#   hook-start               SessionStart hook: resume, skipping sync after /clear or compaction
#   hook-end                 SessionEnd hook: snapshot, commit, push

set -u

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
DEVLOG="${DEVLOG_DIR:-$HOME/devlog}"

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

ticket_from_path() {
  local path="${1:-$PWD}" branch
  branch=$(git -C "$path" rev-parse --abbrev-ref HEAD 2>/dev/null) || return 0
  printf '%s\n' "$branch" | grep -oE '^[A-Za-z][A-Za-z0-9]*-[0-9]+' | tr '[:lower:]' '[:upper:]'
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

  [ -n "$nosync" ] || cmd_sync "devlog: leftover changes ($(host))"

  [ -n "$key" ] || key=$(ticket_from_path "$cwd")
  if [ -z "$key" ]; then
    echo "Current ticket: none (branch has no ticket key; items go to inbox.md)."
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
  dir) echo "$DEVLOG" ;;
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
  *) sed -n '2,16p' "$0" >&2; exit 2 ;;
esac
