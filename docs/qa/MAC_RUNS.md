# Mac test runs

## Build 76 candidate 9f51607cf

- Compile: **9f51607cf does not compile as it is.** `native/App/Ledger/Features/Build/SupplyContractPage.swift:80` `cannot find 'Figures' in scope`. One line added: `import Countries` at the top of that file. With it the app and both test targets build. Everything below is 9f51607cf plus that line (commit "Candidate 9f51607cf: import for SupplyContractPage").

## Status, 25 Dec, about 11:00 (Mac clock)

- Engine suite on `1269ab0b0`: **not finished**. The earlier run had only reached 1,342 of 3,991 tests (one process per test, too slow). It was restarted in one process on the same binaries and is running. Group (b) follows.
- Group (a) on `1269ab0b0` (finished earlier): 205 tests, 1 red (`LateGameBalanceTests`, corrected in `17db01ebb`), no crashes.
- App test targets: `build-for-testing` of `next-build` + `mac-map` + `mac-films` **succeeds, unit and UI test targets included**, after two fixes in the app itself. No test file needed a change. Unit tests are running.

## App compile fixes (both were broken on `next-build` itself)

- `MB.Space.card` used by nine Group cards but never defined: added as 14.
- `NavRoute.cityStreet` missing from `homeTab`: added with the other city pages under Build.

## Decisions

- Only the two fix commits are on `claude/mac-fixes`, on top of `next-build`; the `mac-map` and `mac-films` merges stay in my local work branch.
- This session cannot send messages to the coordinator; this file is the report.
