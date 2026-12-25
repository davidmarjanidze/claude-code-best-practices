#!/usr/bin/env bash
# Status line: shows model, session cost and (when available) context usage,
# so everyone sees spend in real time instead of at the end of the month.
# Colors turn yellow/red past CLAUDE_COST_WARN / CLAUDE_COST_ALERT (USD).
set -uo pipefail

WARN="${CLAUDE_COST_WARN:-2}"
ALERT="${CLAUDE_COST_ALERT:-10}"

input="$(cat)"
model="$(printf '%s' "$input" | jq -r '.model.display_name // "?"')"
cost="$(printf '%s' "$input" | jq -r '.cost.total_cost_usd // 0')"
ctx="$(printf '%s' "$input" | jq -r '
  if .context_window.used_percentage then (.context_window.used_percentage | floor | tostring) + "%"
  elif .exceeds_200k_tokens == true then ">200K"
  else empty end')"

# Log the running cost per session and task for claude/scripts/cost-by-task.sh.
# The task comes from the branch name (feat/T-012-slug) or CLAUDE_TASK_ID.
# Worktrees share the main checkout's log. Never breaks the status line.
log_cost() {
  local sid cwd common dir branch task type last
  sid="$(printf '%s' "$input" | jq -r '.session_id // empty')"
  [[ "$sid" =~ ^[A-Za-z0-9_-]+$ && "$cost" != 0 ]] || return 0
  cwd="$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd // "."')"
  common="$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir)" || return 0
  dir="$(dirname "$common")/.claude/cost-log"
  branch="$(git -C "$cwd" branch --show-current)"
  task="${CLAUDE_TASK_ID:-}"
  if [[ -z "$task" && "$branch" =~ (^|[^A-Za-z0-9])(T-[0-9]+) ]]; then task="${BASH_REMATCH[2]}"; fi
  type="-"; [[ "$branch" == */* ]] && type="${branch%%/*}"
  last="$(tail -n 1 "$dir/$sid.tsv" 2>/dev/null | cut -f 4)"
  [[ "$last" == "$cost" ]] && return 0
  mkdir -p "$dir"
  printf '%s\t%s\t%s\t%s\n' "$(date +%F)" "${task:-untracked}" "$type" "$cost" >> "$dir/$sid.tsv"
}
log_cost >/dev/null 2>&1 || true

color=$'\e[32m'
if awk "BEGIN{exit !($cost >= $ALERT)}"; then color=$'\e[31m'
elif awk "BEGIN{exit !($cost >= $WARN)}"; then color=$'\e[33m'; fi
reset=$'\e[0m'

line="$(printf '%s | %s$%.2f%s' "$model" "$color" "$cost" "$reset")"
[[ -n "$ctx" ]] && line="$line | ctx $ctx"
printf '%s\n' "$line"
