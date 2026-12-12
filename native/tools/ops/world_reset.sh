#!/usr/bin/env bash
# Fresh-world reset. Usage: world_reset.sh <database-url> [--commit]
# Without --commit nothing changes: the reset runs, every check runs, then it rolls back.
set -u
url="${1:-}"
mode="${2:-}"
root="$(cd "$(dirname "$0")/../../.." && pwd)"
script="$root/supabase/admin/2026-12-world-reset.sql"
[ -n "$url" ] || { echo "Give the database address as the first argument."; exit 2; }
backups="${RESET_BACKUPS:-$HOME/ledger-reset-backups}"
stamp="$(date +%Y%m%d-%H%M%S)"
dir="$backups/$stamp"
mkdir -p "$dir" || exit 2
export PGOPTIONS="-c client_min_messages=warning"
q() { psql "$url" -v ON_ERROR_STOP=1 -q "$@"; }

echo "1. Checking the connection"
q -At -c "select 'connected to ' || current_database()" || exit 2

echo "2. Saving a backup of everything the reset touches in $dir"
args=""
for t in $(sed -n "/insert into reset_wiped values/,/;/p" "$script" | grep -o "'[a-z_.]*'" | tr -d "'"); do args="$args -t $t"; done
for t in public.association_clubs; do args="$args -t $t"; done
pg_dump "$url" --data-only --no-owner $args -f "$dir/world-tables.sql" || { echo "Backup failed, nothing was changed."; exit 1; }
q -At -c "\copy (select id, level, game_week, trades_completed from public.profiles) to '$dir/progress.csv' csv" || { echo "Backup failed, nothing was changed."; exit 1; }
[ -s "$dir/world-tables.sql" ] || { echo "Backup is empty, nothing was changed."; exit 1; }
echo "   backup saved: $dir"

if [ "$mode" = "--commit" ]; then
  echo "3. Running the reset for real"
  psql "$url" -v ON_ERROR_STOP=1 -v do_commit=1 -f "$script" || { echo "The reset stopped. Nothing was changed (the whole reset is one step)."; exit 1; }
  echo "$dir" > "$backups/latest"
  echo "Done. To undo before players come back: world_restore.sh <database-url> $dir"
else
  echo "3. Dry run (nothing will change)"
  psql "$url" -v ON_ERROR_STOP=1 -f "$script" || { echo "The dry run failed. Nothing was changed."; exit 1; }
fi
