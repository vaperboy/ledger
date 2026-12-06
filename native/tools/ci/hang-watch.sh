#!/usr/bin/env bash
LOG=${1:?log file}
OUT=${2:?out dir}
QUIET=${3:-60}
MAX=${4:-3}
mkdir -p "$OUT" 2>/dev/null || exit 0
n=0
last_size=-1
last_change=$(date +%s)
sampled_at=0
until grep -qE "Test Suite|Test Case" "$LOG" 2>/dev/null; do sleep 5; done
last_change=$(date +%s)
while [ "$n" -lt "$MAX" ]; do
  sleep 5
  size=$(stat -f %z "$LOG" 2>/dev/null || stat -c %s "$LOG" 2>/dev/null || echo 0)
  now=$(date +%s)
  if [ "$size" != "$last_size" ]; then
    last_size=$size
    last_change=$now
    continue
  fi
  [ $((now - last_change)) -lt "$QUIET" ] && continue
  [ $((now - sampled_at)) -lt "$QUIET" ] && continue
  pid=$(pgrep -n -f 'Ledger.app/Ledger' 2>/dev/null || true)
  [ -z "$pid" ] && continue
  n=$((n + 1))
  sampled_at=$now
  {
    echo "== hang sample $n: pid $pid, log quiet for $((now - last_change))s at $(date -u +%H:%M:%S)"
    tail -n 5 "$LOG" 2>/dev/null
  } > "$OUT/hang-$n.head.txt" 2>/dev/null
  perl -e 'alarm shift; exec @ARGV' 60 sample "$pid" 5 -file "$OUT/hang-$n.txt" > /dev/null 2>&1 || true
  echo "hang-watch: sampled pid $pid into $OUT/hang-$n.txt"
done
exit 0
