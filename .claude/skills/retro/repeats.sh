#!/usr/bin/env bash
# Finds command sequences that recur across the last N Claude Code sessions:
# candidates for a script, skill or hook.
# Usage: repeats.sh [N=30] [project_dir]
# Prints "count  sessions  sequence", longest and most frequent first. Commands
# are reduced to program + subcommand; read-only ones (ls, grep, ...) are skipped.
set -euo pipefail

n="${1:-30}"
min="${MIN_REPEATS:-3}"
# The main checkout, even when run from a worktree.
common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && repo="$(dirname "$common")" || repo="$(pwd)"
dir="${2:-$HOME/.claude/projects/$(printf '%s' "$repo" | sed 's|[^A-Za-z0-9]|-|g')}"
current="${CLAUDE_SESSION_ID:-}"

shopt -s nullglob
logs=("$dir"/*.jsonl "$dir"--claude-worktrees-*/*.jsonl)
(( ${#logs[@]} )) || { echo "No transcripts at $dir" >&2; exit 1; }

ls -t "${logs[@]}" | grep -v "${current:-^$}" | head -n "$n" | while IFS= read -r f; do
  echo "=== $f"
  jq -r '
    select(.isSidechain != true and .type == "assistant") | .message.content[]?
    | select(.type? == "tool_use" and .name == "Bash") | .input.command // empty
    | sub("<<(.|\n)*"; "") | gsub("\\\\\n"; " ")
    | gsub("\"(\\\\.|[^\"\\\\])*\""; "S") | gsub("'\''[^'\'']*'\''"; "S")
    | splits("&&|\\|\\||[;|\n]")
  ' "$f" 2>/dev/null || true
done | LC_ALL=C awk -v min="$min" '
  BEGIN {
    split("cd ls cat head tail grep rg find sed awk echo printf pwd wc which test [ [[ sort uniq cut tr jq sleep true false export set for do done if then else fi while diff stat file tree", s, " ")
    for (i in s) skip[s[i]] = 1
    split("status log diff show branch rev-parse", g, " ")
    for (i in g) gitskip[g[i]] = 1
  }
  /^===/ { sess++; next }
  {
    i = 1
    while ($i ~ /^[A-Za-z_][A-Za-z0-9_]*=/ || $i == "sudo") i++
    if ($i !~ /^[A-Za-z.\/~][A-Za-z0-9_.\/~-]*$/ || $i in skip) next
    prog = $i; sub(/^.*\//, "", prog); sub1 = $(i + 1)
    if (prog == "git" && sub1 in gitskip) next
    sig = prog
    if (sub1 ~ /^[A-Za-z][A-Za-z0-9:_.\/-]*$/ && sub1 != "S") {
      sig = sig " " sub1
      if ((sub1 == "run" || prog == "gh") && $(i + 2) ~ /^[a-z][a-z:_-]*$/) sig = sig " " $(i + 2)
    }
    if (sig == last[sess]) next   # collapse immediate retries
    last[sess] = sig
    cmd[sess, ++len[sess]] = sig
  }
  END {
    for (k = 6; k >= 2; k--) for (x = 1; x <= sess; x++) for (i = 1; i + k - 1 <= len[x]; i++) {
      seq = cmd[x, i]
      for (j = 1; j < k; j++) seq = seq "  >  " cmd[x, i + j]
      if (((x, seq) in end) && end[x, seq] >= i) continue   # overlaps itself
      end[x, seq] = i + k - 1
      count[seq]++; size[seq] = k
      if (!((x, seq) in seen)) { seen[x, seq] = 1; insess[seq]++ }
    }
    # Report longest first; drop a sequence contained in one just as frequent.
    for (k = 6; k >= 2; k--) for (seq in count) if (size[seq] == k && count[seq] >= min) {
      dup = 0
      for (o = 1; o <= kept; o++)
        if (count[keep[o]] >= count[seq] && index("  >  " keep[o] "  >  ", "  >  " seq "  >  ")) dup = 1
      if (dup) continue
      keep[++kept] = seq
      printf "%d\t%d\t%d\t%s\n", count[seq] * k, count[seq], insess[seq], seq
    }
  }' | sort -rn | head -n 15 | cut -f 2- |
  awk -F '\t' 'BEGIN { print "count  sessions  sequence" } { printf "%5d  %8d  %s\n", $1, $2, $3; n++ } END { if (!n) print "(none)" }'
