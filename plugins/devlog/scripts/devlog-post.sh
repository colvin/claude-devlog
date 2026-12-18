#!/usr/bin/env bash
# devlog-post.sh: post the approved replies of a ticket's PR review to GitHub, for /devlog:review post.
# Portable across macOS (bash 3.2, BSD userland) and Linux (GNU userland). Needs git, gh and jq.
#
# Usage: devlog-post.sh KEY Rn [--dry-run] [--resolve-bot-threads]
#
# The one place devlog writes to GitHub. It is kept out of the review skill's allowed tools, so every real run asks
# for the user's permission; only --dry-run is allowed without asking. It takes no IDs or text: it reads review Rn of
# ticket KEY (a review imported from a PR: its header says `source: import (PR #N …`) and posts what the file holds.
# Run it from the PR's code repo, with the user's own gh login (no dedicated token).
#
# Before posting anything (and in a dry run, to report):
#   - local HEAD must be the PR's head on GitHub (`gh pr view`, read-only; no fetch). Local ahead: push first; the
#     PR ahead or diverged: pull first. Nothing posts until they match.
#   - every hash listed in the `commit:` of a finding whose reply is about to post must be HEAD or an ancestor of it.
# It posts a finding's reply only when the finding has a `reply:` (never a `reply-draft:`), an empty or missing
# `posted:`, and a decided status: fixed, won't fix, answered, deferred (`deferred → F<n>[: reason]`) or dismissed.
# Open, queued and implemented (unverified) findings are held back, with the reason in the dry run. Only the current
# round is ever posted: earlier rounds of a thread (`round N:` records, kept once the reviewer replied or a commit was
# added after the reply was posted) are history. A finding reopened by a refresh (`open: reviewer replied …`) is held
# back until the user has seen the new comments and decided it again. `commit:` holds one hash or an ordered list
# (`commit: 875a5ac, 1f2e3d4`). `{commit}` in the reply is filled with the finding's commits that no earlier round
# covered (the hashes not in any of its `round N commit:` lines), or with all of them when every one was covered or no
# round lists any; several read "a and b", "a, b and c". A reply with `{commit}` and no `commit:` is held back. Right after each reply posts, its
# URL is written to the finding's `posted:` line in the review file. A "one pending review" error from GitHub (the
# user has an unsubmitted review on the PR) stops the run.
#
# Only three kinds of call write to GitHub:
#   - a reply in an inline thread (`ref: thread … · comment <id>`): POST pulls/N/comments/<id>/replies
#   - a PR conversation comment, for a review body or conversation comment (`ref: review <id>` / `ref: pr-comment
#     <id>`): POST issues/N/comments
#   - resolving a thread (GraphQL resolveReviewThread), only for review bots' threads (`by:` ending in [bot]) and only
#     with --resolve-bot-threads; a teammate's thread is never resolved, it's theirs to resolve.
#
# --dry-run runs the checks and lists every reply that would post, its full text and its target, plus what is held
# back, and posts nothing.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
KEY_RE='[A-Za-z][A-Za-z0-9]*-[0-9]+'
RS=$(printf '\036')
FS=$(printf '\037')
NL=$'\n'

usage() { echo "usage: devlog-post.sh KEY Rn [--dry-run] [--resolve-bot-threads]" >&2; exit 2; }
die() { printf '%s\n' "$@"; exit 1; }

key="" rn="" dry="" resolve=""
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=1 ;;
    --resolve-bot-threads) resolve=1 ;;
    -*) usage ;;
    *)
      if printf '%s\n' "$arg" | grep -qxE "$KEY_RE"; then [ -z "$key" ] || usage; key=$(printf '%s' "$arg" | tr '[:lower:]' '[:upper:]')
      elif printf '%s\n' "$arg" | grep -qxE '[rR][0-9]+'; then [ -z "$rn" ] || usage; rn=$((10#${arg#?}))
      else usage; fi ;;
  esac
done
[ -n "$key" ] && [ -n "$rn" ] || usage

command -v jq >/dev/null 2>&1 || die "devlog-post.sh needs jq, and it isn't installed."
command -v gh >/dev/null 2>&1 || die "devlog-post.sh needs the GitHub CLI (gh), and it isn't installed."
git rev-parse --git-dir >/dev/null 2>&1 || die "Not in a git repository: run devlog-post.sh from the PR's code repo."

# The review file.
ws=$(bash "$HERE/devlog.sh" dir --key "$key") || die "Can't find $key's workspace."
tdir="$ws/tickets/$key"
[ -f "$tdir/ticket.md" ] || die "$key isn't tracked"
file=""
for f in "$tdir"/reviews/R[0-9]*-*.md; do
  [ -f "$f" ] || continue
  b=$(basename "$f"); b=${b#R}; b=${b%%-*}
  printf '%s\n' "$b" | grep -qxE '[0-9]+' || continue
  [ "$((10#$b))" -eq "$rn" ] || continue
  [ -z "$file" ] || die "$key has more than one file for R$rn in reviews/; nothing posted."
  file="$f"
done
[ -n "$file" ] || die "$key has no review R$rn"
pr=$(sed -n 2p "$file" | sed -nE 's/.*source:[ 	]*import[ 	]*\(PR #([0-9]+).*/\1/p')
[ -n "$pr" ] || die "R$rn wasn't imported from a GitHub PR (its header has no \`source: import (PR #N\`); nothing to post."

# gh's stderr goes to this file, never into output that is parsed (gh prints hints there); shown only on failure.
errf=$(mktemp "${TMPDIR:-/tmp}/devlog-post.XXXXXX") || die "Can't create a temp file."
trap 'rm -f "$errf"' EXIT
# gh's stderr from the last call, on one line (STDOUT, the call's output, when stderr was empty), cut to N characters.
gherr() { # N STDOUT
  local e
  e=$(cat "$errf" 2>/dev/null)
  [ -n "$e" ] || e=$2
  printf '%s' "$e" | tr '\n' ' ' | cut -c1-"$1"
}

# The PR (read-only).
prjson=$(gh pr view "$pr" --json number,url,headRefOid,state 2>"$errf") || die "Couldn't read PR #$pr with gh:" "$(cat "$errf")"
prurl=$(printf '%s' "$prjson" | jq -r '.url // empty')
remote=$(printf '%s' "$prjson" | jq -r '.headRefOid // empty')
repo=$(printf '%s\n' "$prurl" | sed -nE 's#^https?://[^/]+/([^/]+/[^/]+)/pull/[0-9]+.*#\1#p')
[ -n "$repo" ] && [ -n "$remote" ] || die "Couldn't read PR #$pr's URL and head commit from gh."

# The findings, as records: ID, by, ref, commits (space-separated, in order), the commits earlier rounds covered
# (space-separated), status, has reply, posted, reply text (line breaks kept). Round records (`round N: …` through
# `round N posted: …`, and `round N commit: …`) are earlier rounds, already posted: skipped, but for their commits.
records() {
  awk -v FS_="$FS" -v RS_="$RS" '
    function flush() {
      if (id != "") printf "%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s%s", id, FS_, by, FS_, ref, FS_, commit, FS_, prior, FS_, st, FS_, hasr, FS_, posted, FS_, reply, RS_
      id = by = ref = commit = prior = st = posted = reply = ""; hasr = 0; inr = 0; inround = 0
    }
    function hashes(s) { gsub(/,/, " ", s); gsub(/[ \t]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s); return s }
    /^## / { flush(); sec = substr($0, 4); next }
    sec != "Findings" { next }
    /^### / { flush(); id = $2; next }
    id == "" { next }
    /^round [0-9]+ commit:/ { inround = 0; s = $0; sub(/^round [0-9]+ commit:[ \t]*/, "", s); s = hashes(s); if (s != "") prior = prior (prior == "" ? "" : " ") s; next }
    /^round [0-9]+ posted:/ { inround = 0; next }
    /^round [0-9]+:/ { inr = 0; inround = 1; next }
    /^status:/ { inround = 0 }
    inround { next }
    /^posted:/ { inr = 0; posted = $0; sub(/^posted:[ \t]*/, "", posted); sub(/[ \t]+$/, "", posted); next }
    /^status:/ { inr = 0; st = $0; sub(/^status:[ \t]*/, "", st); next }
    inr { reply = reply "\n" $0; next }
    /^reply:/ { hasr = 1; inr = 1; reply = $0; sub(/^reply:[ \t]?/, "", reply); next }
    /^where:/ { if (match($0, /by: @[^ \t]+/)) by = substr($0, RSTART + 5, RLENGTH - 5); next }
    /^ref:/ { ref = $0; sub(/^ref:[ \t]*/, "", ref); next }
    /^commit:/ { commit = $0; sub(/^commit:[ \t]*/, "", commit); commit = hashes(commit); next }
    END { flush() }
  ' "$file"
}

# Write URL into finding ID's posted: line (replacing it, or added before status:), through a temp file in the
# same directory.
set_posted() { # ID URL
  local tmp="$file.posting.$$"
  awk -v id="$1" -v url="$2" '
    /^## / { cur = 0 }
    /^### / { cur = ($2 == id) }
    cur && /^posted:/ { print "posted: " url; wrote = 1; next }
    cur && /^status:/ && !wrote { print "posted: " url; wrote = 1 }
    { print }
    END { exit wrote ? 0 : 1 }
  ' "$file" >"$tmp" && mv "$tmp" "$file" || { rm -f "$tmp"; return 1; }
}

# --- Checks ------------------------------------------------------------------------------------------------------

blocked=""
head=$(git rev-parse HEAD 2>/dev/null) || die "Can't read HEAD in $(pwd)."
short() { printf '%s' "$1" | cut -c1-7; }
# The hashes of LIST (space-separated) as prose: "a", "a and b", "a, b and c".
prose() { # LIST
  local out="" last="" h
  for h in $1; do
    [ -z "$last" ] || out="$out${out:+, }$last"
    last=$h
  done
  printf '%s' "$out${out:+ and }$last"
}
# The hashes of LIST not in PRIOR (both space-separated), in LIST's order; all of LIST when that leaves none.
cited() { # LIST PRIOR
  local out="" h
  for h in $1; do case " $2 " in *" $h "*) ;; *) out="$out${out:+ }$h" ;; esac; done
  printf '%s' "${out:-$1}"
}
if [ "$head" = "$remote" ]; then
  headline="HEAD: ok, local HEAD $(short "$head") is the PR's head"
elif git cat-file -e "$remote^{commit}" 2>/dev/null && git merge-base --is-ancestor "$remote" HEAD 2>/dev/null; then
  headline="HEAD: local HEAD $(short "$head") is ahead of the PR's head $(short "$remote"): push first"; blocked=1
elif git cat-file -e "$remote^{commit}" 2>/dev/null && git merge-base --is-ancestor HEAD "$remote" 2>/dev/null; then
  headline="HEAD: the PR's head $(short "$remote") is ahead of local HEAD $(short "$head"): pull first"; blocked=1
elif git cat-file -e "$remote^{commit}" 2>/dev/null; then
  headline="HEAD: local HEAD $(short "$head") and the PR's head $(short "$remote") have diverged: pull first"; blocked=1
else
  headline="HEAD: the PR's head $(short "$remote") isn't in this clone (local HEAD $(short "$head")): pull first"; blocked=1
fi

# Sort the findings into: to post, held back, already posted.
post_ids="" held="" nposted=0 commitlines="" n=0
while IFS= read -r -d "$RS" rec; do
  id=${rec%%"$FS"*}; rest=${rec#*"$FS"}
  by=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  ref=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  commit=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  prior=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  st=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  hasr=${rest%%"$FS"*}; rest=${rest#*"$FS"}
  posted=${rest%%"$FS"*}; reply=${rest#*"$FS"}
  [ "$hasr" = 1 ] || continue
  if [ -n "$posted" ]; then nposted=$((nposted + 1)); continue; fi
  case "$st" in
    "open: reviewer replied"*)
      case "$reply" in
        *[![:space:]]*) held="$held${held:+; }$id: reopened, ${st#open: }; decide it again (next) before its reply posts" ;;
      esac
      continue ;;
  esac
  why=""
  case "$st" in
    fixed|fixed[:\ ]*|"won't fix"|"won't fix"[:\ ]*|answered|answered[:\ ]*|deferred|deferred[:\ ]*|dismissed|dismissed[:\ ]*) ;;
    open|open[:\ ]*) why="open, not decided yet" ;;
    queued|queued[:\ ]*) why="queued, not fixed yet" ;;
    implemented*) why="implemented (unverified), not fixed until you've checked it" ;;
    "") why="no status" ;;
    *) why="status \"$st\" isn't a decision" ;;
  esac
  [ -z "$why" ] || { held="$held${held:+; }$id: $why"; continue; }
  case "$reply" in *[![:space:]]*) ;; *) held="$held${held:+; }$id: empty reply"; continue ;; esac
  case "$reply" in *"{commit}"*) [ -n "$commit" ] || { held="$held${held:+; }$id: {commit} in the reply but no commit:"; continue; } ;; esac
  kind="" target=""
  if printf '%s\n' "$ref" | grep -qE '^thread [^ ]+ · comment [0-9]+'; then
    kind=thread
    thread=$(printf '%s\n' "$ref" | sed -E 's/^thread ([^ ]+) · comment.*/\1/')
    cid=$(printf '%s\n' "$ref" | sed -E 's/^thread [^ ]+ · comment ([0-9]+).*/\1/')
    target="reply in the inline thread of comment $cid by @${by:-unknown}"
    case "$by" in
      *"[bot]") if [ -n "$resolve" ]; then target="$target, then resolve it (review bot)"; else target="$target (bot thread left unresolved: no --resolve-bot-threads)"; fi ;;
      *) target="$target (not resolved: a teammate's thread)" ;;
    esac
  elif printf '%s\n' "$ref" | grep -qE '^review [0-9]+'; then
    kind=comment; thread="" cid=""
    target="PR comment, answering review $(printf '%s\n' "$ref" | sed -E 's/^review ([0-9]+).*/\1/') by @${by:-unknown}"
  elif printf '%s\n' "$ref" | grep -qE '^pr-comment [0-9]+'; then
    kind=comment; thread="" cid=""
    target="PR comment, answering comment $(printf '%s\n' "$ref" | sed -E 's/^pr-comment ([0-9]+).*/\1/') by @${by:-unknown}"
  else
    held="$held${held:+; }$id: no usable ref: line"; continue
  fi
  for c in $commit; do
    if ! git cat-file -e "$c^{commit}" 2>/dev/null; then
      commitlines="$commitlines  $id: commit $c isn't in this clone$NL"; blocked=1
    elif ! git merge-base --is-ancestor "$c" HEAD 2>/dev/null; then
      commitlines="$commitlines  $id: commit $c isn't in HEAD's history$NL"; blocked=1
    fi
  done
  cites=$(prose "$(cited "$commit" "$prior")")
  n=$((n + 1))
  eval "p_id_$n=\$id p_kind_$n=\$kind p_thread_$n=\$thread p_cid_$n=\$cid p_by_$n=\$by p_target_$n=\$target"
  eval "p_body_$n=\${reply//\{commit\}/\$cites}"
  post_ids="$post_ids${post_ids:+, }$id"
done < <(records)

# --- Report the plan ---------------------------------------------------------------------------------------------

echo "PR #$pr · $repo · $prurl"
echo "review: R$rn ($file)"
echo "$headline"
if [ -n "$commitlines" ]; then printf 'commits: not all in HEAD: pull or push first, or correct commit:\n%s' "$commitlines"
elif [ $n -gt 0 ]; then echo "commits: ok"; fi
echo
echo "to post: $n${post_ids:+ ($post_ids)}"
i=1
while [ $i -le $n ]; do
  eval "id=\$p_id_$i target=\$p_target_$i body=\$p_body_$i"
  echo
  echo "$id → $target"
  printf '%s\n' "$body" | sed 's/^/  | /'
  i=$((i + 1))
done
[ $n -eq 0 ] || echo
[ -z "$held" ] || echo "held back: $held"
[ $nposted -eq 0 ] || echo "already posted: $nposted"

if [ -n "$dry" ]; then
  if [ -n "$blocked" ]; then echo "dry run: nothing posted; a real run would post nothing until the checks pass"
  else echo "dry run: nothing posted"; fi
  exit 0
fi
[ -z "$blocked" ] || die "nothing posted: the checks above must pass first"
[ $n -gt 0 ] || { echo "nothing to post"; exit 0; }

# --- Post --------------------------------------------------------------------------------------------------------

echo "posting:"
ok=0 failed=""
i=1
while [ $i -le $n ]; do
  eval "id=\$p_id_$i kind=\$p_kind_$i thread=\$p_thread_$i cid=\$p_cid_$i by=\$p_by_$i body=\$p_body_$i"
  if [ "$kind" = thread ]; then
    out=$(jq -n --arg b "$body" '{body: $b}' | gh api -X POST "repos/$repo/pulls/$pr/comments/$cid/replies" --input - 2>"$errf")
  else
    out=$(jq -n --arg b "$body" '{body: $b}' | gh api -X POST "repos/$repo/issues/$pr/comments" --input - 2>"$errf")
  fi
  rc=$?
  url=""
  [ $rc -eq 0 ] && url=$(printf '%s' "$out" | jq -r '.html_url // empty' 2>/dev/null)
  if [ -z "$url" ]; then
    case "$out$(cat "$errf" 2>/dev/null)" in
      *"one pending review"*)
        echo "  $id: not posted: you have a pending (unsubmitted) review on PR #$pr. Submit or discard it on GitHub, then run again."
        echo "stopped: posted $ok of $n; the rest wait for the next run"
        exit 1 ;;
    esac
    echo "  $id: not posted: $(gherr 300 "$out")"
    failed="$failed${failed:+, }$id"
    i=$((i + 1)); continue
  fi
  if ! set_posted "$id" "$url"; then
    echo "  $id: POSTED at $url, but writing posted: to the review file failed. Add \`posted: $url\` to $id by hand before running again, or it will post twice."
    echo "stopped: posted $ok of $n before this one"
    exit 1
  fi
  ok=$((ok + 1))
  echo "  $id: posted $url"
  if [ "$kind" = thread ] && [ -n "$resolve" ]; then
    case "$by" in
      *"[bot]")
        # shellcheck disable=SC2016 # GraphQL variable
        if r=$(gh api graphql -f id="$thread" -f query='mutation($id:ID!){ resolveReviewThread(input:{threadId:$id}){ thread{ isResolved } } }' --jq '.data.resolveReviewThread.thread.isResolved' 2>"$errf") && [ "$r" = true ]; then
          echo "  $id: resolved the thread (@$by)"
        else
          echo "  $id: couldn't resolve the thread: $(gherr 200 "$r")"
        fi ;;
    esac
  fi
  i=$((i + 1))
done
echo "posted $ok of $n${failed:+; not posted: $failed}"
[ -z "$failed" ]
