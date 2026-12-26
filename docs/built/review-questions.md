# Review pages 14 to 18 (part "questions", branch claude/w-80-questions)

Checked: the Mac compile passed on 450a5f13 (run 51951703094), with the tab swipe and claude/next-build merged in. On Linux the new engine tests `QuestionReadsTests` pass, and so do the golden, save, shareholder, contract talk and determinism suites apart from `GoldenSaveGenerator`, `MissionPaceTests` and `StoreOldSaveTests`, which also fail on claude/next-build without these changes. Nothing was seen on a screen: no pictures, films or UI tests were run, and the app unit tests were not run.

## 14 · A question or offer
Built: a question opened from the Inbox is the drawn Message page (sender, days left, title, text, company picture, pay figure rows, manager's quote, choices, the real no-answer line). After Next day the pop-up stays: sender on the picture, "Today's choice" with Back and ? for the day's choice, the next question shown on the result. Pay requests: choices on the card, "Open the message", one after another.
Differs:
- No "Hold to buy": a plain Pay button with "You have" and "Left after you pay" (owner: no holds).
- "You have", not "The café has": all companies share one wallet.
- Offer pages (cheaper rent, its confirm, landlord row) not built: those offers are being hidden on claude/w-79-hide. The old offer pop-up is unchanged here.
- The result's heading is the choice's name, not a written sentence such as "New machine bought".
- The day's choice shows its effect as a sentence, with no separate "+390 kr today" figure, and says "It waits in your Inbox".

## 15 · Alarm
Built: money alarm with "You are short" and "Time left", the four-week bar and "Last warning"; board vote with days left and your share, what can be chosen and what happens without a vote; company sold with your money, what the buyer paid and two rows; "Choose one to go on."; paid choices ask with "You have / Left after you pay".
Differs: no hold button. A company sold before this version keeps the old text without the money rows (the message did not carry the sums).

## 16 · Money trouble
Built as drawn: heading, sells-first list and "Your loans" removed, footnote added ("your businesses last", not "your shops").
Not built: "Pause new hiring" (D132).

## 17 · Big moments and rewards
Built: large character, Close, "Already added" rows, "Wear it now", "Which company?" list, level-up rows with descriptions, "Well done, NAME", start-to-end line for a contract.
Differs: feature unlocks show an icon, not a painted picture (there is no art for them). The level headline is made from the first unlock's name.

## 18 · Quarterly review
Built as drawn. "Reduce costs" is now "Spend less", "Cash not below" is "Never end below".

## Open questions
1. Answered by the coordinator: the Loans page and its test are deleted (REMOVALS.md).
2. Answered: a figure only when the engine knows it. The engine has only an estimate ("About ... profit"), so it stays inside the sentence.

## Engine changes
`Simulation/QuestionReads.swift` (pay figures, no-answer line), the "is sold" message now carries price, your money, your share and the reason, and two target words changed. Old saves need no migration.

## D134 · Small tabs can be swiped
Built once in `Design/Components/MBTabPages.swift`: the page follows the finger beside its neighbour, the highlight follows, Reduce Motion switches without sliding, VoiceOver gets a three-finger swipe. The left 32 points stay for Back. A sideways row, chart scrub, slider or map keeps its own swipe.

Swipes: company Today, Manage, Results; Group company page; Work; Club; projects; Used cars; Store Looks and Boxes; Company look; My home repairs; Garage; Museum; sell picker; worker course or duty; founder look; price details; Inbox All and Needs you; Auctions. Pages that already swiped (News, Profile, Goals, Market, Marketplace, AirStay, World, partners, groups) now move their highlight with the finger too.

Does not swipe, and why:
- My look, the clothes and card tabs, Plot look and the home room tabs: under the tabs there is only a sideways row, which keeps its own swipe.
- Battle Pass inside Goals, and any tabs inside another swiped page: the outer tabs take the swipe.
- Inbox to News: News is a separate Phone page.
- Filters, sorts and choices (statement period, discount, price tier and the like) are not tabs.

The design check's `drag-dismiss` rule blocks custom pan gestures. `MBTabPages.swift` is added to its allow list: the gesture only changes tabs and ignores the left edge.

Tests written and not run: `LedgerUITests/TabSwipeTests.swift` (swipe, edge back, sideways row), `LedgerTests/TabSwipeRulesTests.swift`.
