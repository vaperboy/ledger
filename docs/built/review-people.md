# Review build 79, part "people"

Nothing here has been looked at on a phone. Compile and test results are at the end.

## Page 54, all hiring
- One search page, one candidate page and one offer page for workers, managers, a leaving manager's successor, head office seats and the data analyst. Group open posts open the manager page.
- A tap on a pay card sends the offer. After a counter offer a "Pay ..." button takes it.
- "Terms and extras" holds the exact amount, chance of a yes, costs, contract terms, staff flat, promises, "Hear their ask" and what you know about the person.
- Differs: "Search again" sits under the candidate; workers also have "Show first" (the old sorting) when more than one applied.
- Differs: the manager's search text also says goods are ordered by themselves only with a manager.
- Not changed: the hidden assistant manager still has its own applicant list.

## Page 45, hiring a worker
- First page keeps the customer chart, shows the jobs still needed, and puts other jobs, another job by name, free places and the hour card behind "More". Then "Find a ..." opens the shared pages.
- Posting an ad and an agency still ask before charging.
- The starts page says "starts today", because a hire starts at once.

## Page 46, one worker
- Status headline, mood bar gone, four rows with a value on the right, the same layout when a raise is asked for.
- No message button: Talk is the one way in.
- People are lifted from their photo background on the phone itself (Apple's person segmentation). If that fails the photo is shown with soft edges. Not seen on a device or simulator.

## Page 48, course or extra duty
- Result screen with banner, headline, role line and three figures. Too little money shows the box and greys Pay before you tap.
- Engine fix found on the way: a course you could not pay for took the money and gave nothing. Test: testACourseYouCannotPayForTakesNoMoney.
- Differs: a "Done" button stays on the result screen.

## Page 49, how a person is doing
- Underpaid version with "Pay and skill", "look again in N weeks", new worker headline, shorter "How the work goes" value, three figures on the leading page.

## Page 55, your manager
- Cut-out with the manager's line, headline, question line, three figures, "Talk to ...", five rows.
- Talk to holds pending questions, help choices, what to go for, the meeting and the assistant row. `managerDecidesRow` in ManagerPage.swift is empty and waits for the "Let the manager decide" row.
- Differs: the headline is "... is on target / behind target", not "Sales are ...", because the game has no sales target. Mood says "Fine" where the drawing says "Content", as an existing test asks.
- Differs: a leaving manager adds a "Find who comes after" button.

## Page 44 and 52
- Team: the pay under "Who you need" no longer shrinks, which should stop the pound sign being cut. Not seen on a picture.
- Staffing plan: the gone state has a building picture.

## Pages 47, 51, 53
- Matched already. 

## Page 50, perks (D133)
- Same five perks and rules. Picture runs behind the title bar, each perk has a name, one short line and its switch, price and effect are in the totals box.
- Differs: the third figure stays "pay applicants ask"; the game has no "more applicants" figure.
- A perk nobody can get yet shows when it starts to matter, once switched on. Company cars in use still list who drives them.
- Not seen on a device: whether the picture sits right behind the title bar.
- Perk, staff and text suites after the change: 144 tests, 2 failures, in testNoProbabilitiesOrScoresInPlayerVisibleEngineText and testCardTextHasASeparateLinePerRule.

## Open questions
- Page 55: should the headline name sales even though the targets are profit, team and rating?
- Page 46: is the photo cut-out good enough, or should the new characters replace the photos here?

## Removed
See native/plans/REMOVALS.md, the last four lines.

## Checks
- Engine, golden, save and determinism suites: 218 tests, 1 skipped, 5 failures. The same 5 failures appear with the course change removed: testTheCurrentFormatGoldenSaveIsWhatTheGeneratorWrites, testAGoalSavedBeforeTakingsCountedDailyKeepsItsOldCount, testOldSavesEarnWhatTheyEarnedBeforeStoresHadTheirOwnTeams (two saves), testStoresFromBeforeKeepSellingAsTheyDid.
- StaffFactsTests and EmploymentTests: 39 tests, 1 failure (testNoProbabilitiesOrScoresInPlayerVisibleEngineText), which also fails without the change.
- Mac app compile (run 51926308351, which=build): passed. Later commits change only this file.
- The build compiles the app only. The changed unit tests, UI tours and films were not compiled or run.

## After the coordinator's look at real pictures (claude/mac-films, shots79)
- Pound sign: the cause was the tap-to-zoom wrapper clipping every button label to rounded corners, which cut the bottom left of flush text. The Team label now has room inside the button. Other flush button labels elsewhere in the app can be cut the same way.
- Hire: the grey button says "Pick a job first". The first page now shows only the jobs Team lists under "Who you need" (all jobs if it lists none).
- Photos: no box. A person who cannot be cut out is a round portrait, and nobody is black and white.
- Perks: one icon column, a stronger shade behind the title.
- Header: title and subtitle are centred on each other on every page with a centred title block, not only mine.
- None of these has been seen in a picture yet.
- Mac app compile after these fixes (run 51948961323, which=build): passed. Unit tests and UI tours were not run.

## Second look at the pictures (SHOTS79_FAULTS.md)
- Team: sold-out stock is no longer the line under the headline.
- Perks: picture is shorter and clipped, so the shade covers all of it. The third figure says "pay new people ask": the number is how much less pay applicants ask, not more applicants. Whether Save now fits the first screen is not seen.
- Worker: the red notice line is gone. The portrait stays a round photo, because the cut-outs are missing.
- Hire: customers who found it sold out are red on the hour chart, beside those who gave up waiting. More room above the chart.
- Manager: the pay talk lists only what can be talked about (workers too). "Manager" instead of the trade title. "They" replaced with names or the person's pronoun on the staff pages. "Put it to the vote" only when you own less than half; with most of the shares it says "Dismiss". The page fades under the header instead of cutting the bubble.
- Marketing agency row ("CP", outside the margin): not my part, not changed. For the coder who owns marketing.
- Film: testP10_HireTalk now goes on to the starts page. Not run. The game's hire starts today, so the page says "starts today", not "starts on Monday".
- Compile of the second-look fixes (run 51974809944, code 408dbd32): not compiled. Four attempts on 26 Dec got no hosted Mac runner. Parse check and design guard pass.
- The second-look fixes compiled in the joined build 79 code: commit 40864514, which contains 408dbd32 (run 52013567483, app build passed). Unit tests, UI tours and films were not run by this part.
