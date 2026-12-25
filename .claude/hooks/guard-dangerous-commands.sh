#!/usr/bin/env bash
# PreToolUse hook (matcher: Bash)
# Denies force pushes and destructive database commands aimed at production.
# Asks the user before commands that discard local work.
# Production is defined in .claude/production-patterns.txt.
#
# This catches accidents. It cannot see inside scripts, git aliases or SQL
# files, so keep branch protection and read-only production credentials too.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PATTERNS="${CLAUDE_PRODUCTION_PATTERNS:-$HERE/../production-patterns.txt}"
US=$'\037'
RS=$'\036'

cmd="$(jq -r '.tool_input.command // empty')"
[[ -n "$cmd" ]] || exit 0

deny="" ask="" db_client="" db_write=""

matches() { printf '%s' "$2" | tr '\n' ' ' | LC_ALL=C grep -Eiq -- "$1"; }

DB_CLIENTS=' psql mysql mariadb mongosh mongo sqlcmd cockroach clickhouse-client '
SQL_DESTRUCTIVE='(^|[^a-z0-9_])(drop[[:space:]]+(table|database|schema|view|index|column|materialized|role|user|type)|truncate[[:space:]]|delete[[:space:]]+from[[:space:]])|dropDatabase\(|\.drop\('
MIGRATIONS='(^| |/)(prisma (migrate (deploy|reset|dev)|db push)|(rails|rake) db:(migrate|drop|reset|rollback|setup|schema:load)|manage\.py (migrate|flush)|artisan migrate|alembic (upgrade|downgrade)|knex migrate:|sequelize(-cli)? db:(migrate|drop)|typeorm migration:(run|revert)|drizzle-kit (push|migrate)|flyway .*(migrate|clean|undo)|liquibase .*(update|rollback|drop-all)|supabase (db (push|reset)|migration up)|goose .*(up|down|reset)|(npm|pnpm|yarn|bun) (run )?(db:)?migrat[a-z]*)'

check_git() { # args after `git`
  while (( $# )); do
    case "$1" in
      -C|-c|--git-dir|--work-tree|--namespace) shift; (( $# )) && shift ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  local sub="${1:-}" a hard="" force="" dry=""
  (( $# )) && shift
  for a in ${1+"$@"}; do
    case "$sub:$a" in
      push:--force-with-lease*)
        ask="This rewrites the remote branch. Confirm that nobody else has pushed to it." ;;
      push:--force|push:--mirror|push:+?*) force=1 ;;
      reset:--hard) hard=1 ;;
      clean:--force) force=1 ;;
      clean:--dry-run) dry=1 ;;
      *:--*) ;;
      push:-*f*|clean:-*f*) force=1; [[ "$sub" == clean && "$a" == *n* ]] && dry=1 ;;
      clean:-*n*) dry=1 ;;
    esac
  done
  if [[ "$sub" == push && -n "$force" ]]; then
    deny="Force pushing can destroy other people's commits. Push a new commit or a new branch. If history must be rewritten, use --force-with-lease, which asks the user first."
  elif [[ "$sub" == reset && -n "$hard" ]]; then
    ask="git reset --hard discards uncommitted work. 'git stash -u' first keeps a copy."
  elif [[ "$sub" == clean && -n "$force" && -z "$dry" ]]; then
    ask="git clean permanently deletes untracked files. 'git clean -n' lists them first."
  fi
}

check_simple() { # words of one simple command
  local a name plain="" file=""
  # Look past env assignments and wrappers to find the real program.
  while (( $# )); do
    case "$1" in
      [A-Za-z_]*=*|sudo|command|env|time|nohup|exec|xargs|then|do|else|if|'!'|'{'|'$') shift ;;
      *) break ;;
    esac
  done
  (( $# )) || return 0
  name="${1##*/}"
  [[ "$name" == git ]] && check_git "${@:2}"

  for a in "$@"; do
    # A nested shell: check the quoted command as well.
    case "$name:$a" in
      bash:*[[:space:]$RS]*|sh:*[[:space:]$RS]*|zsh:*[[:space:]$RS]*|eval:*[[:space:]$RS]*|ssh:*[[:space:]$RS]*)
        check_command "$(printf '%s' "$a" | tr "$RS" '\n')" ;;
    esac
    [[ "$DB_CLIENTS" == *" ${a##*/} "* ]] && db_client=1
    case "$a" in -f|--file|--file=*|'<'*) file=1 ;; esac
    [[ "$a" == *[[:space:]$RS]* ]] || plain="$plain $a"
  done
  [[ "$name" == dropdb ]] && db_write="drops a database"
  if matches "$MIGRATIONS" "$plain"; then db_write="${db_write:-changes the schema}"; fi
  if [[ -n "$db_client" && -n "$file" ]]; then db_write="${db_write:-file}"; fi
  return 0
}

check_command() {
  local line words
  while IFS= read -r line; do
    IFS="$US" read -r -a words <<< "$line"
    check_simple ${words[@]+"${words[@]}"}
  done < <(printf '%s\n' "$1" | LC_ALL=C awk -f "$HERE/split-command.awk")
}

is_production() {
  local re="" p v
  [[ -f "$PATTERNS" ]] || return 1
  while IFS= read -r p || [[ -n "$p" ]]; do
    [[ -z "$p" || "$p" == \#* ]] || re="${re:+$re|}($p)"
  done < "$PATTERNS"
  [[ -n "$re" ]] || return 1
  matches "$re" "$cmd" && return 0
  # Nothing in the command: it may still inherit a production environment.
  matches 'localhost|127\.0\.0\.1' "$cmd" && return 1
  for v in DATABASE_URL PGHOST MYSQL_HOST NODE_ENV RAILS_ENV APP_ENV; do
    [[ "$cmd" == *"$v="* ]] && continue
    [[ -n "${!v:-}" ]] && matches "$re" "${!v}" && return 0
  done
  return 1
}

check_command "$cmd"

if [[ -n "$db_client" ]] && matches "$SQL_DESTRUCTIVE" "$cmd"; then
  db_write="deletes data or schema"
fi
if [[ -n "$db_write" ]] && is_production; then
  if [[ "$db_write" == file ]]; then
    ask="This runs an SQL file against production. Check its contents first."
  else
    deny="This $db_write in production. Run it against a local or staging database, or give the user the command to run themselves."
  fi
fi

if [[ -n "$deny" ]]; then decision=deny reason="$deny"
elif [[ -n "$ask" ]]; then decision=ask reason="$ask"
else exit 0; fi

jq -n --arg d "$decision" --arg r "$reason" '{
  hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: $d,
    permissionDecisionReason: $r
  }
}'
