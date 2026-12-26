#!/bin/bash
cd $HOME/ledger-films/native/App
while pgrep -f actions-runner/bin/Runner.Worker >/dev/null; do sleep 60; done
echo "runner free $(date +%H:%M)"
xcodegen generate >/dev/null
nice -n 10 xcodebuild build-for-testing -project Ledger.xcodeproj -scheme Ledger -destination "platform=iOS Simulator,id=C88C7C0D-F2EA-4DBF-80F8-8B3E304C3109" -derivedDataPath $HOME/ledger-films-dd -jobs 4 CODE_SIGNING_ALLOWED=NO > $HOME/ledger-films-build.log 2>&1 || { grep "^/.*error:" $HOME/ledger-films-build.log | sort -u | head; exit 1; }
echo "built $(date +%H:%M)"
G=()
for t in A_FirstLaunch G2_SeasonAndBox C_Company C2_Management C3_ManagementEmpty H_PlayerCustomise R_Build F_AppsDailyAndYou E_AppsShopsAndWorld D_AppsMoneyAndMarket J_Empire B_HomeAndTabs Z_States; do G+=("ScreenShotsTests/test$t"); done
TEST_RUNNER_SCREENS_FIRST_RUN=1 bash $HOME/ledger-films-shots.sh C88C7C0D-F2EA-4DBF-80F8-8B3E304C3109 normal "${G[@]}"
