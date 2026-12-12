#!/usr/bin/env bash
# Undo a committed fresh-world reset from the backup folder it printed. Usage: world_restore.sh <database-url> <backup-folder>
# Brings back saves, marketplace, supply, startups, ventures, exchange, elections, news, the leaderboard and every player's level and week.
# The old fake players and bots are not brought back on purpose.
set -u
url="${1:-}"
dir="${2:-}"
[ -n "$url" ] && [ -f "$dir/world-tables.sql" ] && [ -f "$dir/progress.csv" ] || { echo "Usage: world_restore.sh <database-url> <backup-folder>"; exit 2; }
root="$(cd "$(dirname "$0")/../../.." && pwd)"
script="$root/supabase/admin/2026-12-world-reset.sql"
export PGOPTIONS="-c client_min_messages=warning"
order=$(sed -n "/^-- WIPE/,/^delete from private.save_history/p" "$script" | grep "^delete from public\." | sed 's/delete from //; s/;//')
{
  echo "begin;"
  echo "delete from auth.users where id in (select user_id from private.computer_players);"
  echo "delete from private.computer_players;"
  for t in $order; do echo "delete from $t;"; done
  echo "delete from private.save_history; delete from private.supply_calls; delete from private.supply_wanted; delete from public.association_clubs;"
  echo "\\i $dir/world-tables.sql"
  echo "create temp table old_progress (id uuid, level int, game_week int, trades_completed int);"
  echo "\\copy old_progress from '$dir/progress.csv' csv"
  echo "update public.profiles p set level = o.level, game_week = o.game_week, trades_completed = o.trades_completed from old_progress o where o.id = p.id;"
  echo "delete from public.world_flags where key = 'world_reset';"
  echo "commit;"
} > "$dir/restore.sql"
psql "$url" -v ON_ERROR_STOP=1 -q -f "$dir/restore.sql" && echo "Restored from $dir" || { echo "Restore stopped; nothing was changed."; exit 1; }
