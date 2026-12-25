#!/usr/bin/env bash
# Tests for the cost log, codebase map, repeat finder and screenshot check.
# Works in a throwaway repository. Runs in CI.
set -euo pipefail

SRC="$(git rev-parse --show-toplevel)"
TMP="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$TMP"' EXIT
unset CLAUDE_TASK_ID CLAUDE_SESSION_ID

fails=0
ok() { # name, then a command that must succeed
  local name="$1"; shift
  if "$@"; then echo "ok   - $name"; else echo "FAIL - $name"; fails=$(( fails + 1 )); fi
}
contains() { [[ "$1" == *"$2"* ]]; }
refuses() { ! "$@" >/dev/null 2>&1; }

REPO="$TMP/repo"
git init -q "$REPO"; cd "$REPO"
git config user.email test@example.com; git config user.name test
git config core.hooksPath /dev/null
echo '# Demo' > README.md
git add -A; git commit -qm init
base="$(git rev-parse HEAD)"

# Cost per task
status() { # session cost [cwd]
  jq -n --arg s "$1" --argjson c "$2" --arg d "${3:-$REPO}" \
    '{session_id:$s, cost:{total_cost_usd:$c}, workspace:{current_dir:$d}}' | "$SRC/.claude/statusline.sh" >/dev/null
}
mkdir -p specs/active
printf -- '---\nid: T-012\ntype: refactor\nsize: M # note\n---\n' > specs/active/T-012-login.md
printf '### T-015 · Fix it\n\n- **Type:** bug\n- **Size:** S\n' > specs/backlog.md
git checkout -qb feat/T-012-login
status s1 1.5; status s1 1.5; status s1 2
git worktree add -q -b fix/T-015-bug "$TMP/wt"
status s1 5 "$TMP/wt"       # same session moves to another task: +3
status s2 1 "$TMP/wt"
status s2 0.5 "$TMP/wt"     # counter restarted: +0.5
git checkout -qb chat-2
status s3 0.25
report="$("$SRC/claude/scripts/cost-by-task.sh")"
row() { grep -Eq "$1" <<< "$report"; }
ok "skips unchanged cost" test "$(wc -l < .claude/cost-log/s1.tsv)" -eq 3
ok "cost and spec fields for T-012" row '^T-012 +refactor +M +\$2\.00 +1$'
ok "splits a session, reads backlog for T-015" row '^T-015 +bug +S +\$4\.50 +2$'
ok "other branches are untracked" row '^untracked +- +- +\$0\.25 +1$'
ok "averages by type" row '^type bug +1 tasks +\$4\.50 avg$'
rm -rf .claude

# Codebase map
MAP="$SRC/claude/scripts/codebase-map.sh"
ok "map check passes without a map" "$MAP" --check
mkdir -p src/auth src/api docs/guide
printf '// Login, sessions and tokens. More text.\n' > src/auth/index.ts
printf '# API\n\nHTTP routes for\nthe [app](x.md).\n' > src/api/README.md
touch src/api/a.ts docs/guide/a.md
git add -A; "$MAP" >/dev/null; git add -A
map="$(cat claude/docs/codebase-map.md)"
ok "purpose from entry comment" contains "$map" '- `src/auth/`: Login, sessions and tokens (entry: `index.ts`)'
ok "purpose from README" contains "$map" '- `src/api/`: HTTP routes for the app'
ok "lists files without a purpose" contains "$map" '- `docs/guide/`: a.md'
ok "fresh map passes" "$MAP" --check
mkdir lib; touch lib/x.ts; git add -A
ok "stale map fails" refuses "$MAP" --check
for i in $(seq 1 30); do mkdir -p "many/d$i/sub"; touch "many/d$i/sub/f"; done
git add -A; MAP_MAX_LINES=20 "$MAP" >/dev/null
ok "map respects the line cap" test "$(wc -l < claude/docs/codebase-map.md)" -le 20
git rm -rqf --cached many; rm -rf many

# Repeated work
logs="$TMP/logs"; mkdir "$logs"
say() { jq -cn --arg c "$1" '{type:"assistant", message:{content:[{type:"tool_use", name:"Bash", input:{command:$c}}]}}'; }
for i in 1 2 3; do
  { say "npm run build && ls dist"; say "docker build -t x$i ."; say "docker push x$i"
    say "git commit -m 'a; terraform apply'"; } > "$logs/$i.jsonl"
done
say "terraform plan" >> "$logs/1.jsonl"
out="$("$SRC/.claude/skills/retro/repeats.sh" 30 "$logs")"
ok "finds the full repeated sequence" contains "$out" "3         3  npm run build  >  docker build  >  docker push  >  git commit"
ok "omits its sub-sequences and one-offs" test "$(wc -l <<< "$out")" -eq 2

# Screenshot check
CHECK="$SRC/claude/scripts/check-ui-evidence.sh"
git add -A; git commit -qm "no ui"
evidence() { PR_BODY="$1" "$CHECK" "$base" >/dev/null 2>&1; }
ok "passes without UI files" evidence ""
echo 'a{}' > src/app.css; git add -A; git commit -qm ui
ok "fails with no description" refuses evidence ""
ok "fails on the untouched template" refuses evidence "$(cat "$SRC/.github/pull_request_template.md")"
ok "fails with images outside the section" refuses evidence $'Before ![](a) After ![](b)\n## Screenshots\n'
ok "passes with before and after" evidence $'## Screenshots\r\nBefore ![](a.png)\r\nAfter ![](b.png)\r\n'
ok "passes with a reason" evidence $'## Screenshots\n\nN/A: renamed a class'
ok "fails with N/A and no reason" refuses evidence $'## Screenshots\n\nN/A:'

echo ""
(( fails == 0 )) && echo "All script tests passed." || { echo "$fails script test(s) failed."; exit 1; }
