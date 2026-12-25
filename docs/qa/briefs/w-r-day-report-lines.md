# Brief: day-report-lines

YOUR JOB "day-report-lines": every line of the day report can be opened and explains itself. Push ONLY to claude/w-r-day-report-lines.

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine with a double-entry ledger (native/Engine), and a Supabase server (supabase/). Read CLAUDE.md first, then look your feature up in native/plans/GAME_MAP.md and FILE_MAP.md. You work on a copy of the branch claude/next-build and push ONLY to the branch named below (no force, no other branch, no pull request).
THE OWNER tested the game on an iPhone and sent screenshots; readers traced each fault to the code. Your faults are GAME-RULE faults: the game simulates or says something that makes no sense. The owner's words about these screens: "proffesional and rich not like a cheap knock off", a ten-year-old must understand every screen, and "I want a fully working economy in the game just like in real life". Earlier decisions are in docs/DESIGN_DECISIONS.md (newest first): read the ones about your area before changing a rule, and never go against one.
HOW TO WORK
- Find the real cause in the engine first. Fix the rule there, then make the screens say the truth. Never patch a sentence on a screen to hide a rule that is wrong.
- The owner's rule: every bug they report gets a test that FAILS before the fix. Write the engine test first, run it and see it fail, then fix, then see it pass: cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite> (install with native/tools/install-swift.sh if missing; never the whole suite in one go: run the suites of the files you touched, and the money suites LedgerInvariantTests and any *Balance* suite your change can move). Books must stay balanced: every krone booked twice.
- Old saved games must still load and play: when you change stored state, read old saves with a safe default and add a test that loads a save made before your change (see how GoldenSave tests do it).
- You cannot compile the app here (no Mac). For app code: check every call against its real declaration, add an accessibility identifier to every new control, and list anything you are unsure of.
- NOTHING IS REMOVED: no feature, rule, choice, test or identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). If a fault can only be cured by removing something, do not: write it down for the coordinator.
- Another team is fixing layout and wording faults from the same screenshots on branches named claude/w-o-<something> (git ls-remote --heads origin 'refs/heads/claude/w-o-*'). Before your last push, look at what each changes (git diff --stat origin/claude/next-build...<branch>); if one changes a file you also changed, merge that branch into yours and settle conflicts keeping both changes. Say which you merged.
- Before pushing: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). Add one line per fault to native/plans/OWNER_REQUESTS.md under a heading "25 Dec: game-rule faults from the owner's screenshots". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each fault is dealt with.
- Nobody will answer questions. Where a rule needs a number or a choice, pick the one closest to real life that a ten-year-old can follow, write it and your reason in docs/qa/RULE_CHOICES.md (one line each), and carry on.
YOUR FINAL MESSAGE: for each fault: the cause in one sentence, the rule as it is now, the test (name; failed before and passes after: yes or no), what the screen now says; the choices you made; anything left and why; compile doubts.

RULING for this job: every money line on the day report opens to the things it is made of (who, what, how much), "Running costs" above all; a second card has a heading that says what it is and whether it is part of the day's result; a loss says why in one sentence (the owner decided this in D107: check what the payoff work already added on next-build and build on it, never twice).

THE FAULTS (3):
1. [IMG_3893] 'Running costs -2 733 kr' is the biggest line (over 4 times the revenue). Opening it explains nothing: it shows the company name and the same number again.
   where: DayReportLines.swift:62-80 (lineItems, default returns []); DayReportScreen.swift:256-277 (businessBlock)
   cause found by the reader: Items exist only for revenue, supplies and wages, and a reason only for revenue. This breaks D006 ('expanded rows show the numbers and the reason').
   their proposed fix (check it, improve it): Needs new engine data: keep the labelled payments behind 'oth', 'acc' and 'fin' (software plan, upkeep, fuel, filings, repairs, fees) and return them as items. Add a one-line plain reason.
2. [IMG_3893] The split between Wages, Rent, Running costs and the rest is an estimate, so 'Running costs' can be inflated by one-off spending such as job ads, applications or setup fees.
   where: DayReportLines.swift:43-58; DayAccrual.swift:131 and 167
   cause found by the reader: The day's single fixed-cost figure, plus the leftover, is shared out by each book's share of this year's (or all-time) spending. One-off 'oth' payments raise that share. This is from reading the code; it was not reproduced with the owner's save.
   their proposed fix (check it, improve it): Engine rule: split daily fixed costs by the recurring weekly amounts per book (what noteWeek measures), not by year-to-date totals. Show one-offs on their own line.
3. [IMG_3893] 'Cash after 1 348 351 kr' cannot be reconciled: the profit is -3 153 and contracts are -6 429, but the report never says how much cash changed.
   where: DayReportScreen.swift:112-118
   cause found by the reader: DayReport.cashChange is computed by the engine but not shown.
   their proposed fix (check it, improve it): Show the change next to it with the existing MBMoney(kind: .change) and r.cashChange.
