#!/bin/bash
SIM=C88C7C0D-F2EA-4DBF-80F8-8B3E304C3109
OUT=$HOME/ledger-films-shots79/swipe
DD=$HOME/ledger-films-dd
mkdir -p "$OUT"
RUN=$(ls $DD/Build/Products/*.xctestrun | head -1)
while pgrep -f actions-runner/bin/Runner.Worker >/dev/null; do sleep 60; done
xcrun simctl boot $SIM 2>/dev/null
xcrun simctl bootstatus $SIM >/dev/null
xcrun simctl io $SIM recordVideo --codec h264 --force "$OUT/swipe.mov" &
REC=$!
nice -n 10 xcodebuild test-without-building -xctestrun "$RUN" -destination "platform=iOS Simulator,id=$SIM" -only-testing:LedgerUITests/TabSwipeTests -parallel-testing-enabled NO -collect-test-diagnostics never > "$OUT/swipe.log" 2>&1
echo "tests exit $?"
kill -INT $REC
wait $REC
grep -E "Test Case .*(passed|failed)|error:" "$OUT/swipe.log" | cut -c1-220
ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/swipe.mov"
