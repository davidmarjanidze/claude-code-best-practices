#!/usr/bin/env bash
# Shows what each spec task cost, then totals by type and by size.
# Reads .claude/cost-log/, which the status line writes (interactive sessions
# on this machine only).
# Usage: cost-by-task.sh [log_dir]
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
common="$(git rev-parse --path-format=absolute --git-common-dir)"
dir="${1:-$(dirname "$common")/.claude/cost-log}"

ls "$dir"/*.tsv >/dev/null 2>&1 || { echo "No cost data yet in $dir"; exit 0; }

# type|size of a task, from its spec front matter or its backlog item.
field() {
  local f
  for f in "$ROOT"/specs/active/"$1"-*.md "$ROOT"/specs/completed/"$1"-*.md; do
    [[ -f "$f" ]] && { sed -n "s/^$2:[[:space:]]*\([A-Za-z]*\).*/\1/p" "$f" | head -n 1; return; }
  done
  awk -v id="$1" -v key="$2" '
    /^### / { on = ($2 == id) }
    on && tolower($0) ~ "^- \\*\\*" key ":\\*\\*" { print $3; exit }
  ' "$ROOT/specs/backlog.md" 2>/dev/null || true
}

# Costs in the log are running totals, so charge each increase to the task that
# was active. A total that goes down means the counter restarted.
totals="$(awk -F '\t' '
  FNR == 1 { prev = 0 }
  {
    d = ($4 >= prev) ? $4 - prev : $4; prev = $4
    cost[$2] += d
    if (!seen[$2, FILENAME]++) sessions[$2]++
    if ($3 != "-") type[$2] = $3
  }
  END { for (t in cost) printf "%s\t%s\t%.4f\t%d\n", t, (t in type ? type[t] : "-"), cost[t], sessions[t] }
' "$dir"/*.tsv | sort -t "$(printf '\t')" -k3,3nr)"

rows="$(while IFS=$'\t' read -r task type cost n; do
  size="-"
  if [[ "$task" == untracked ]]; then type="-"; else
    t="$(field "$task" type)"; s="$(field "$task" size)"
    case "$type" in (feat) type=feature ;; (fix) type=bug ;; esac
    type="${t:-$type}"; size="${s:--}"
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$task" "$type" "$size" "$cost" "$n"
done <<< "$totals")"

printf '%s\n' "$rows" | awk -F '\t' '
  BEGIN { printf "%-12s %-10s %-5s %9s %9s\n", "TASK", "TYPE", "SIZE", "COST", "SESSIONS" }
  { printf "%-12s %-10s %-5s %9s %9d\n", $1, $2, $3, sprintf("$%.2f", $4), $5 }'

group() { # column, label
  echo
  printf '%s\n' "$rows" | awk -F '\t' -v c="$1" -v label="$2" '
    $1 != "untracked" { sum[$c] += $4; n[$c]++ }
    END { for (k in sum) printf "%-12s %5d tasks %9s avg\n", label " " k, n[k], sprintf("$%.2f", sum[k] / n[k]) }' | sort
}
group 2 type
group 3 size
