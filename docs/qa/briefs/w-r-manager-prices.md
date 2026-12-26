# Brief: manager-prices

YOUR JOB "manager-prices": a manager who is behind target gives the player something to do; price and marketing facts are right. Push ONLY to claude/w-r-manager-prices.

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

RULING for this job: when a company is behind its target, the manager page gives the player real things to do, taken from what the approved manager design shows (targets, what the manager did, how free they are): for example give more budget, more time, a different target, or step in for a week; each with an honest effect in the engine. A price page shows "Use this price" only when the price was changed, and says in one plain sentence why the company loses money when each sale covers its goods but not wages and rent. A running campaign counts its weeks correctly, and stopping anything that costs or loses something asks once before it does it.

THE FAULTS (5):
1. [IMG_3904] The company loses 15 042 kr a week and the page offers nothing to do about it. 'I need support or time' has no way to give either, and the only big button is Dismiss.
   where: Middle and bottom of the page
   cause found by the reader: mainPage/manage() (lines 143-176) shows a talk row only when desk.asks is not empty. Targets, budget and direction are hidden behind 'How free'.
   their proposed fix (check it, improve it): When off track, add one primary button that opens what exists: 'Change the plan' (page = .free, direction, targets, budget) or 'Meet Piotr' (page = .meeting). Rename the 'How free' row to 'Targets and budget' so targets can be found. A real 'give support' action would need a new engine rule.
2. [IMG_3905] 'Use this price' is a big filled button although nothing changed. While the manager sets the price, pressing it only closes the page.
   where: Bottom button above the tab bar
   cause found by the reader: ItemPriceSheet.swift:110 always attaches the footer; footer (416-421) has no changed check; finish (423-429) with owner == false just calls onClose().
   their proposed fix (check it, improve it): Show the footer only when the rounded draft differs from the current price, or in the setPrice tutorial step. Apply the modifier conditionally, because an empty footer still draws its bar and line. The tours that close the page with item-price-done (FeatureToursCompany, ScreenShotsTests) must use Back.
3. [IMG_3905] The page gives no reason for the loss. 'Why it loses money' never appears when each sale covers its supplies but not the wages and rent.
   where: Whole page; nothing under More
   cause found by the reader: lossBlock (ItemPriceSheet.swift:351-371) shows only when pg.live.outcome == .loss, which compares price with supplies alone.
   their proposed fix (check it, improve it): Use priceParts(...).keep < 0 (with hasWeek) as the condition and name the largest part (staff or rent) in one short sentence. Uses existing engine data.
4. [IMG_3911] Stop ends the advertising at once with no confirmation, while stopping an agency campaign asks 'Stop this campaign?'.
   where: Stop button
   cause found by the reader: MarketingPage.swift:268 calls stopChannel(r) directly (function at line 370); stop(_:) uses PendingAction.
   their proposed fix (check it, improve it): Wrap stopChannel in the same PendingAction and mbConfirm used by stop(c).
5. [IMG_3907] The week counter is wrong: it says 'Week 1 of 2' both before and after the first week's results, so the second week is only labelled after its numbers are in.
   where: native/App/Ledger/Features/Marketing/CampaignViews.swift:85; Engine/Sources/Businesses/Agencies.swift (Campaign.start/end) and Marketing.swift:171-236
   cause found by the reader: The text is max(1, week - start). At launch week - start is 0 (shown as 1). After the first week closes it is 1 (still shown as 1).
   their proposed fix (check it, improve it): Show min(week - start + 1, end - start). Add a test that fails first.
