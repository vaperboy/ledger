#!/bin/bash
SIM=$1
SET=$2
shift 2
OUT=$HOME/ledger-films-shots79/$SET
DD=$HOME/ledger-films-dd
mkdir -p $OUT
RUN=$(ls $DD/Build/Products/*.xctestrun | head -1)
[ "$SET" = small ] && export TEST_RUNNER_SHOTS_LARGE=1
export TEST_RUNNER_SHOTS_FULL=1
xcrun simctl boot $SIM 2>/dev/null
xcrun simctl bootstatus $SIM >/dev/null
for t in "$@"; do
  [[ $t =~ ^[A-Za-z0-9_]+(/[A-Za-z0-9_]+)?$ ]] || { echo "bad name: $t"; exit 2; }
  n=${t//\//-}
  [ -f "$OUT/$n.done" ] && continue
  while (( $(sysctl -n vm.loadavg | awk '{printf "%d", $2}') > 30 )); do sleep 60; done
  while pgrep -f actions-runner/bin/Runner.Worker >/dev/null; do sleep 60; done
  rm -rf "$OUT/$n.xcresult" "$OUT/$n"
  nice -n 10 xcodebuild test-without-building -xctestrun "$RUN" -destination "platform=iOS Simulator,id=$SIM" -only-testing:LedgerUITests/$t -resultBundlePath "$OUT/$n.xcresult" -parallel-testing-enabled NO -collect-test-diagnostics never > "$OUT/$n.log" 2>&1
  echo "$t exit $?" >> "$OUT/status.txt"
  xcrun xcresulttool export attachments --path "$OUT/$n.xcresult" --output-path "$OUT/$n" >/dev/null 2>&1 && rm -rf "$OUT/$n.xcresult" && touch "$OUT/$n.done"
done
