#!/usr/bin/env bash
set -u
root="$(cd "$(dirname "$0")/../../.." && pwd)"
bin="${PG_BIN:-/usr/lib/postgresql/16/bin}"
work="$(mktemp -d /tmp/ledger-dryrun.XXXXXX)"
port="${DRYRUN_PORT:-54340}"
only="${1:-}"
cleanup() { su postgres -c "$bin/pg_ctl -D $work/data -m immediate stop" >/dev/null 2>&1 || "$bin/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1; rm -rf "$work"; }
trap cleanup EXIT
chmod 755 "$work"
if [ "$(id -u)" = 0 ]; then
  chown postgres "$work"
  run() { su postgres -c "$*"; }
else
  run() { bash -c "$*"; }
fi
run "$bin/initdb -D $work/data -A trust >/dev/null" || exit 2
run "$bin/pg_ctl -D $work/data -o '-p $port -k $work -c fsync=off -c synchronous_commit=off -c full_page_writes=off' -l $work/log -w start >/dev/null" || exit 2
export PGHOST="$work" PGPORT="$port" PGUSER=postgres
export PGOPTIONS="-c client_min_messages=warning"
q() { psql -v ON_ERROR_STOP=1 -q "$@"; }
q -c "create database t" || exit 2
q -d t -f "$root/supabase/tests/bootstrap.sql" || exit 2
count=0
for f in "$root"/supabase/migrations/*.sql; do
  count=$((count + 1))
  q -1 -d t -f "$f" || { echo "MIGRATION FAILED: $(basename "$f")"; exit 1; }
done
echo "migrations applied: $count"
pass=0; fail=0; failed=""
for f in "$root"/supabase/tests/*.sql; do
  n=$(basename "$f" .sql)
  [ "$n" = bootstrap ] && continue
  [ -n "$only" ] && [ "$n" != "$only" ] && continue
  q -c "create database x_$n template t" || exit 2
  if q -1 -d "x_$n" -f "$f" >"$work/$n.out" 2>&1; then pass=$((pass + 1)); else fail=$((fail + 1)); failed="$failed $n"; echo "FAILED $n"; tail -5 "$work/$n.out"; fi
  q -c "drop database x_$n" >/dev/null
done
echo "SQL test files: $pass passed, $fail failed of $((pass + fail))"
[ -z "$failed" ] || { echo "failed:$failed"; exit 1; }
if [ -z "$only" ] && [ -f "$root/supabase/tests/upgrade/before_0108.sql" ]; then
  q -c "create database u" || exit 2
  q -d u -f "$root/supabase/tests/bootstrap.sql" || exit 2
  for f in "$root"/supabase/migrations/*.sql; do
    b=$(basename "$f" .sql)
    [ "$((10#${b%%_*}))" -gt 107 ] && break
    q -1 -d u -f "$f" || { echo "UPGRADE REHEARSAL: migration failed: $b"; exit 1; }
  done
  q -d u -f "$root/supabase/tests/upgrade/before_0108.sql" >/dev/null || { echo "UPGRADE REHEARSAL: setup failed"; exit 1; }
  for f in "$root"/supabase/migrations/*.sql; do
    b=$(basename "$f" .sql)
    [ "$((10#${b%%_*}))" -le 107 ] && continue
    q -1 -d u -f "$f" || { echo "UPGRADE REHEARSAL: migration failed: $b"; exit 1; }
  done
  q -1 -d u -f "$root/supabase/tests/upgrade/after_0108.sql" || { echo "UPGRADE REHEARSAL FAILED"; exit 1; }
  echo "upgrade rehearsal (old world with bots, then every new migration): passed"
fi
if [ -z "$only" ] && [ -f "$root/supabase/admin/2026-12-world-reset.sql" ]; then
  q -c "create database g template t" || exit 2
  q -d g -c "create table public.zz_unclassified (id int)" || exit 2
  out=$(psql -q -d g -f "$root/supabase/admin/2026-12-world-reset.sql" 2>&1)
  if echo "$out" | grep -q "tables nobody decided about"; then echo "reset guard (a new table nobody classified stops the reset): passed"; else echo "RESET GUARD FAILED"; exit 1; fi
fi
if [ -z "$only" ] && [ -x "$root/native/tools/ops/world_reset.sh" ]; then
  q -c "create database rt template t" || exit 2
  q -d rt -c "insert into auth.users (id, aud, role) values ('00000000-0000-0000-0000-00000000f001', 'authenticated', 'authenticated'); insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week) values ('00000000-0000-0000-0000-00000000f001', 'Keep Me', true, 'NO', 9, 50); insert into public.save_blobs (user_id, slot, payload, version) values ('00000000-0000-0000-0000-00000000f001', 0, 'save', 1);" || exit 2
  url="postgresql://postgres@/rt?host=$work&port=$port"
  export RESET_BACKUPS="$work/backups"
  "$root/native/tools/ops/world_reset.sh" "$url" --commit >"$work/reset.out" 2>&1 || { tail -5 "$work/reset.out"; echo "RESET ROUND TRIP FAILED (reset)"; exit 1; }
  [ "$(psql "$url" -qAt -c 'select count(*) from public.save_blobs')" = 0 ] || { echo "RESET ROUND TRIP FAILED (save still there)"; exit 1; }
  "$root/native/tools/ops/world_restore.sh" "$url" "$(cat "$work/backups/latest")" >"$work/restore.out" 2>&1 || { tail -5 "$work/restore.out"; echo "RESET ROUND TRIP FAILED (restore)"; exit 1; }
  [ "$(psql "$url" -qAt -c "select count(*) from public.save_blobs")" = 1 ] && [ "$(psql "$url" -qAt -c "select level from public.profiles where id = '00000000-0000-0000-0000-00000000f001'")" = 9 ] || { echo "RESET ROUND TRIP FAILED (data not back)"; exit 1; }
  echo "reset, then restore from the backup: passed"
fi
