# Review pages 14 to 18 (part "questions", branch claude/w-80-questions)

Checked: the Mac compile passed on 14577d35 (run 51931314905). On Linux the new engine tests `QuestionReadsTests` pass, and so do the golden, save, shareholder, contract talk and determinism suites apart from `GoldenSaveGenerator`, `MissionPaceTests` and `StoreOldSaveTests`, which also fail on claude/next-build without these changes. Nothing was seen on a screen: no pictures, films or UI tests were run, and the app unit tests were not run.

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
1. The Loans page opened from Money trouble has no door now. It and `testYourLoansKeepsTheMoneyPageUnderneath` are still in the code. Delete both?
2. Should the day's choice show a money figure per choice, as drawn?

## Engine changes
`Simulation/QuestionReads.swift` (pay figures, no-answer line), the "is sold" message now carries price, your money, your share and the reason, and two target words changed. Old saves need no migration.
