# Map: day-loop-reports

Read-only map of the Next day loop, the daily and weekly popups, Reports, Stats, Goals and the Season pass.
Paths are relative to `native/App/Ledger` unless they start with `Engine/`. Nothing here was run: the app does not compile on Linux, so every statement is from reading the code. Items marked "check on device" are behaviour I could only infer.

Files read in full: `Features/Reports/*` (9), `Features/Stats/*` (3), `Features/Goals/*` (3), `Features/Season/*` (2), `Features/Home/NextDayDock.swift`, `Core/GameStore+Missions.swift`, and the advance-day path of `Core/GameStore.swift` (`:140-216`, `:448-592`). Read outside the slice to trace the loop: `Features/Root/GamePopups.swift`, `Core/GameStore+Popups.swift`, `Design/PopupHost.swift`, `PopupQueue.swift`, `PopupEntrance.swift`, `CenterSheet.swift`, `GamePopup.swift`, `Celebration.swift`, `UnlockKit.swift`, `Motion.swift`, `MotionFinance.swift`, `CountedFigure.swift`, `ArrowAmount.swift`, `HeldValue.swift`, `Haptics.swift`, `SoundCues.swift`, `OverviewKit.swift`, `SegmentPager.swift`, `Features/Paywall/AdOffers.swift`, `Core/Ads/AdCoordinator.swift` (week path), `Features/Companies/CompaniesView.swift` (dock host), `Features/Home/HomeView.swift` (net worth card), and in the engine `Simulation/GameEngine.swift:181-222`, `Reports.swift:62-73, 341-357`, `ReportDigest.swift`, `WeekStory.swift:116-277`.

## Overview

This slice is the heartbeat (tap Next day, see what happened, get control back) and the three places a player goes to read their progress: Reports, Stats, Goals with the Season pass.

Stated plainly:

- The day does not pass on screen. A 3 pt ring runs round the Next day pill for 0.35 s, the simulation runs on the main thread, and a text card covers the game. Home, with the companies and the net worth figure, is frozen behind a 60% black dim the whole time and only updates after the card is dismissed.
- Every day ends in a blocking modal. A week of play is six "Morning briefing" cards and one week report, each needing at least one tap to dismiss, the daily one after a forced 1.6 s wait.
- The number that matters never counts. `CountedFigure` shows the final value on first appearance and only counts on a later change (`Design/CountedFigure.swift:61-62`), so every `live: true` figure in the daily and weekly popups appears static. The code around them (a `countDone` haptic at 0.6 s, a reveal schedule called `barDuration`) is timed for a count that does not happen.
- Reports, Stats and Goals are lists: hairline rows, chevrons, caps labels, one stock Swift Charts bar chart. No company art, no people, no paper, no ledger. The annual report letter in a serif face is the only thing in the slice with a voice.
- Claiming a reward, the one tap in this slice that should feel good, opens a "Mission done" text modal with a "Done" button (`Core/GameStore+Missions.swift:46`).
- Several pieces are dead or do nothing: see "Dead, broken or unfinished" in Cross-cutting.

Counts for the slice files only (grep): 27 explicit animation calls plus 15 uses of the shared reveal modifiers, all opacity, offset, trim or scale on rectangles and text; 21 haptic call sites, 12 of them the same soft tap; 2 sound call sites in views (both `.record`) plus 3 in the advance path. Sounds are stock iOS system sound IDs and default to off (`Design/SoundCues.swift:9-15, 23`).

---

## The loop, step by step

The dock lives only on the Home root (`Features/Companies/CompaniesView.swift:36-38`). A day cannot be advanced from any other screen.

### Normal day (state.day 0 to 5 before the tap)

| t | What the player sees and feels | Source |
|---|---|---|
| 0 | Tap the pill. Soft haptic. Label "Next day" becomes "Running". A 3 pt accent stroke trims round the capsule, linear, 0.35 s. Pill disabled. Home figures are held at their old values. | `Features/Home/NextDayDock.swift:21-25, 48, 52-54, 67-72, 78`; `Design/HeldValue.swift:4-6` |
| 0.35 s | Fixed sleep ends. `advanceOneDay` runs synchronously on the main actor: the whole engine day, the report-pending check, the daily digest. The frame stalls for however long that takes. In that same instant: light impact (`Haptics.nextDay`), plus a success notification if a goal was reached, a warning if cash turned tight, a warning for a new owner message, an error for a red alert. Up to five haptics in one frame. Sound 1104 if sounds are on, with 1025 on top if a goal was reached. | `Core/GameStore.swift:448-456, 465-529` (haptics `:477, 478, 483, 484, 487`, `:594-598`) |
| +1 runloop hop | `isAdvancing` false, pill back to "Next day", ring trims out in 0.22 s. `dailySheet` is set, the popup registers asynchronously, the host layer fades it in over 0.2 s. Card springs up 28 pt from scale 0.97. Dim to 60% black. Another soft haptic (popup appear cue). | `GameStore.swift:522`; `Features/Root/GamePopups.swift:31-33`; `Design/PopupHost.swift:119, 195`; `Design/CenterSheet.swift:117-120, 131-133, 141`; `Design/PopupEntrance.swift:12-36` |
| +0 to 1.6 s | "Morning briefing". Headline, up to three bullet lines and one inset box fade in one after another (0.22 s each, 6 pt rise) on a 1.6 s schedule. Continue is invisible and not tappable. Tapping the text skips: everything shows in 0.12 s and Continue arrives 0.4 s later. | `Features/Reports/MorningBriefing.swift:69-108, 126, 128-133` |
| +1.6 s | Continue fades in. Tap: soft haptic, card fades out in 0.2 s with no exit motion. | `MorningBriefing.swift:97, 129`; `PopupHost.swift:116-119` |
| after | Home is released. Net worth rolls to the new value (0.7 s numeric text, colour flash fading over 1.6 s). No haptic or sound with it. The "profit today" line updates. | `Design/HeldValue.swift:53-67`; `Features/Home/HomeView.swift:147-153` |
| then, each a separate modal | Goal celebration (auto-dismisses after 1.5 s), trophy or milestone full screen (Claim hidden for 1.95 s), unlock popups with confetti, a Home decision popup, the quarterly review, the system rating prompt. | `GamePopups.swift:34-39`; `ReportPrompt.swift:131-144`; `Design/Celebration.swift:168-175`; `Design/UnlockKit.swift:79-82`; `GameStore+Popups.swift:8, 14-17`; `GroupReviewPopup.swift:6-9`; `GameStore.swift:555-587` |

Cost of one ordinary day with nothing special: 2 taps and about 2.2 s of forced wait, or 3 taps and about 1.0 s. A red alert or a notice outranks the briefing (`Design/PopupQueue.swift:3-10, 43-50`: lower priority value wins) and shows before it.

### Week end (state.day 6 before the tap)

1. The pill says "Next day / Day 7 of 7", the same as any other day. Nothing announces that this tap closes the week.
2. Same 0.35 s ring. The engine closes report periods, opens the week report and rolls the week (`Engine/Sources/Simulation/GameEngine.swift:194-202`). Sound 1057 instead of 1104 (`GameStore.swift:484`). A backup save is queued every fourth week (`:486`). Unlocks are queued (`:490`).
3. `reportSheet` is set and `dailySheet` is forced to nil (`:491, 522`): there is no morning briefing on the day the week closes. `dayChip` is cleared (`:527`), so Home's "profit today" falls back to "in 30 days" (`HomeView.swift:179`).
4. The week report card slides in 90 pt from the right (detail entrance, `PopupEntrance.swift:21, 33`), up to 92% of screen height. Its content is built in a `.task` after the first frame (`WeekReportShell.swift:28, 313-316`), so the card first lays out with an empty body and then jumps to full height. Check on device.
5. Reveal, all on fixed delays (`WeekReportShell.swift:323-345`): date range fades in; the profit figure scales 0.9 to 1 over 0.6 s (the digits themselves do not count); three bars Sales, Costs, Profit grow over 0.6 s, 0.08 s apart; medium haptic at 0.6 s; the story sentence fades in at 0.7 s; the "One thing to do" card rises 24 pt at 1.0 s. If the week is a record: at 1.1 s a success haptic, sound 1111, the SF Symbol trophy scales 0.5 to 1 and twelve 5 pt gold dots drop 80 pt.
6. Continue is live from the first frame (pinned footer, `:101-108`). The daily card gates Continue for 1.6 s; the weekly one, which has more to show, does not gate at all.
7. Above Continue on week reports only: a purple text link "Watch an ad: double this week's grant, +X" (`Features/Paywall/AdOffers.swift:10-23`).
8. Continue: goal celebrations that were folded into the report are dismissed, the report is marked seen, and on week reports an interstitial ad may open immediately (`WeekReportShell.swift:110-118`; `Core/Ads/AdCoordinator.swift:62-74`). Then the same queue as a normal day, plus the notification permission ask (`GameStore.swift:551, 583-586`).

### Month end and year end

`pendingReportPrompt` returns the largest closed period first and dismissing it marks the smaller ones seen (`Engine/Sources/Simulation/Reports.swift:341-357`). So a week that also closes a month shows one popup, the month's; a year end shows one, the year's. Same shell, with extra blocks: movers, best and slowest period, and for a year a 12-bar month strip, tax paid, net worth change and the personal tax table, then a "More" rule and the full digest sections (`WeekReportShell.swift:188-221, 301-311`). The ad link and interstitial are skipped (`:103, 117`). A year closing gets no different entrance, sound or haptic from a week.

### What the loop is missing as a game beat

- No anticipation: the pill does not change on day 7, before a payroll day, or when a decision will expire.
- No passage of time: nothing on Home moves during the 0.35 s. No clock, no light, no customers, no till.
- No payoff on the object: the money arrives in a card over a dimmed screen, and the real net worth figure rolls only after the card is gone, unaccompanied.
- No difference in weight: day, week, month and year use one card, one curve, one of two system beeps.

---

## Surfaces

### 1. NextDayDock
`Features/Home/NextDayDock.swift:4` · component

- **Reach and use:** bottom-right of Home root. Two controls: a 44 pt circle that opens the Store, and the Next day pill.
- **Looks like:** flat translucent capsule (`glassCapsule` is a fill at 88% with a 1 pt white edge, `Design/Glass.swift:5-18`), 1.5 pt accent border, SF Symbol `play.fill`, "Next day" over "Day N of 7", drop shadow. 56 pt tall.
- **Motion and feedback:** `Haptics.tap` (`:30, 52`); ring trim linear 0.35 s (`:24`) and its 0.22 s reset (`:71`); `PressableStyle` dims to 60% on press (`:40, 76`). No scale on press, no sound.
- **States:** "Running", "Answer first" (tap opens the blocking message, `:53`), "Game over" (disabled). The icon stays `play.fill` in all four. Coach anchor `.nextDay` (`:77`). No state for last day of the week, payroll day or cash tight.
- **Why it reads as a web control:** it is a button with a border-progress effect. The most pressed control in the game is the same size and weight as the Store shortcut beside it.
- **Signature moment:** the pill is the shop's day. Press and hold-weight: the play glyph becomes a clock hand that sweeps once while Home's sky tint runs dawn to dusk behind the net worth card and the takings tick into the figure live; on day 7 the pill reads "Close the week" with a ledger-book glyph and a heavier press.
- **Performance:** fine. The fixed 0.35 s sleep (`GameStore.swift:452`) is not tied to the work; the stall comes after the ring has finished.
- **Effort:** M for the control. Staging the day on Home instead of behind a modal is L and spans this slice and Home.

### 2. DailyReportPopup ("Morning briefing")
`Features/Reports/MorningBriefing.swift:21` · popup

- **Reach and use:** automatic after every non-week-end day. Read, tap Continue; or tap the one insight button to jump to a suggestion.
- **Looks like:** medium card, title is the date, grey caps "Morning briefing". "Net worth today" with a triangle and a serif figure, a small "Cash" delta, the 7-segment day bar, "Profit today". Then up to three lines each led by a 5 pt coloured dot, then an inset rounded box with a caps label ("Opportunity", "Needs your attention", "Biggest mover", "Coming up"), a sentence and an optional text link ending in "›". One Continue button.
- **Motion and feedback:** step reveal `BriefingStep` opacity plus 6 pt offset (`:196-201`) on the schedule in `run` (`:82-98`); skip (`:100-108`); `Haptics.tap` on the insight link (`:182`) and on Continue via `PopupOptionButton`. No sound of its own.
- **States:** quiet day copy "A quiet day: nothing sold yet." (`:177`). No loading or error. No first-day variant. With Reduce Motion everything shows at once. In Low Power Mode the 1.6 s gate still runs (`:83` checks only Reduce Motion) while the root strips all animation, so the player waits 1.6 s watching nothing move.
- **Why it reads as a web page:** it is a notification digest: label, number, bullets, callout box, button. It also covers the thing it reports on.
- **Signature moment:** the day's takings print as a till receipt out of the top of the card, one line per company with a soft tick each, the total line rolls up from zero, the receipt tears off and drops into the net worth figure on Home, which rolls as it lands.
- **Unfinished or odd:** the title says "Morning briefing" while every label says "today" for the day that just ended. `digest.newInboxTitle` and `digest.bestDayOfWeek` are computed (`Engine/Sources/Simulation/ReportDigest.swift:102-103`) and passed to `DayCloseView` with `showsPriority: false` (`:141-142`), so "Best day this week" is never shown. `barDuration` and the inverse-smoothstep `timeFor` (`:69-80`) time the reveals against a bar that no longer exists.
- **Performance:** the fit-size popup frame builds its content twice, one hidden for measuring (`Design/CenterSheet.swift:241-254`), so every figure task and `onAppear` here runs twice.
- **Effort:** L. This is the heartbeat and wants a redesign, not a restyle.

### 3. DayCloseView
`Features/Reports/DayCloseView.swift:3` · component

- **Reach:** inside the briefing only (one call site).
- **Looks like:** seven 3 pt capsules in a row, filled up to days done, the seventh outlined; then "Profit today" and an arrow amount.
- **Motion:** the newest segment changes colour over 0.22 s (`:30-33`). The amount is `live: true` and does not count.
- **States:** the seventh segment can never be seen filled, because the briefing is not shown on the day the week closes.
- **Why it reads flat:** a 3 pt progress strip is the only representation of the week anywhere in the loop.
- **Signature moment:** a desk calendar: seven day leaves, today's leaf tears off with a paper haptic and the seventh is marked as report day in red ink.
- **Dead:** `priorityLine`, `newInboxTitle`, `bestDay`, `briefing` (`:8-12, 36-42`) are never rendered.
- **Effort:** S.

### 4. WeekReportShell (week, month and year report)
`Features/Reports/WeekReportShell.swift:6` · popup

- **Reach and use:** automatic when a period closes; also raised by `refreshPending` when Home appears with an unseen report (`GameStore.swift:531-533`). Read, optionally tap "One thing to do", tap Continue.
- **Looks like:** tall dark card titled "Week N". Date range, caps "Profit", one serif figure with a triangle, "up 12% on last week", one sentence of story, three labelled horizontal bars 6 pt tall (Sales, Costs, Profit), an inset "One thing to do" box with a secondary button, optionally a trophy symbol with "Best week so far", optionally "Goals reached" with check glyphs. Footer: ad link and Continue.
- **Motion and feedback:** all in `start()` (`:313-346`): title fade (`:324`), number scale (`:325`), `Haptics.countDone` (`:328`), bars (`:331`), month strip (`:333`, per-bar delay `:246`), story (`:334`), card rise (`:335`), record: `Haptics.goalDone`, `SoundCues.play(.record)`, trophy scale, dot burst (`:338-345`). `Haptics.tap` on the next-step button (`:260`).
- **States:** before the recap exists the body is `EmptyView` (`:31-35`); if the recap is nil it falls back to the plain digest (`:63-68`). No error state. First-ever week has no comparison line.
- **Why it reads as a web page:** three progress bars and a callout box is a dashboard widget. The week closing, the biggest recurring beat in the game, has no object: no book, no page, no stamp.
- **Signature moment:** the ledger page for the week. Sales and Costs are written down the page as two columns, a pen rules the double underline that bookkeeping puts under a final total, and the profit is written in black ink or red. A record week gets a brass "BEST WEEK" stamp that thumps on with a heavy haptic. Month end turns the page; year end closes the book.
- **Likely broken:** the "confetti" (`:287-299`) is twelve dots in a straight line whose opacity is 1 only while `burst == 1`, which lasts 60 ms of a 0.6 s ease (`:341-343`); they are fading out again before they are visible. Check on device.
- **Performance:** nine `AnyView` wrappers and `@inline(never)` helpers (`:37-68`) erase the view types, so nothing in the card diffs; a `GeometryReader` per bar row (`:177`); `weekRecap` decodes the stored reports several times on the main thread (see Cross-cutting, performance).
- **Effort:** L.

### 5. ReportDigestSheet (digest sections)
`Features/Reports/ReportPrompt.swift:7` · popup content

- **Reach:** shown under "More" on month and year reports, or as the whole body when no recap can be built. Never shown on an ordinary week.
- **Looks like:** caps "Month report", range, a sentence headline; a six-figure grid (Revenue, Profit, Cash, Debt, Payroll, Taxes paid) and a Net worth row; "Major changes" and "Risks" as dot bullets; "Decisions" as one line. `Card` inside a popup collapses to a hairline (`Design/Components.swift:24-29`), so the grid is not a card.
- **Motion:** `staggerReveal(0...4)` (`:17-21`). Under "More" it sits below the fold in a non-lazy stack, so the stagger has finished before the player scrolls to it.
- **States:** empty lists are simply omitted.
- **Why it reads as a web page:** a KPI grid and two bullet lists.
- **Signature moment:** a bank statement sheet for the month: the six figures are statement lines, risks are red-flagged in the margin, and the sheet is filed behind the week pages.
- **Effort:** M.

### 6. CelebrationPopup
`Features/Reports/ReportPrompt.swift:109` · popup (compact) or full-screen overlay

- **Reach:** queued by the engine during a day; shown after the briefing or report is dismissed (priority 5, `GamePopups.swift:34`).
- **Looks like, by kind:**
  - goal: compact reward card. A 72 pt ring with an SF Symbol trophy in the header and, below it, a second mark, a green circled check. Title, detail, reward text, a "Nice" button. Card confetti (46 pieces).
  - trophy, and the net worth milestone: full-screen 82% black, gold confetti (110 pieces), caps kicker, trophy art 168 pt in a gold ring (or a drawn ring with a glyph), serif title, reward, Claim.
  - other milestones, and all kinds under Reduce Motion: the compact card with a 64 to 96 pt gold ring and Claim.
- **Motion and feedback:** check stroke draws over 0.6 s (`:134`), reward line fades (`:133`), goal auto-dismiss after 1.5 s by sliding up 900 pt (`:136-142`); full screen: ring scale-in, `Haptics.play(.success)` at 0.45 s, text fade, Claim after a further 1.5 s (`Design/Celebration.swift:168-175`). Card entrance is the bouncy "confirmation" spring with a success haptic (`PopupEntrance.swift:17, 35`; `CenterSheet.swift:118`).
- **States:** none beyond kind.
- **Why it still reads generic:** the trophy is a thumbnail in a ring over black. Nothing is specific to what was achieved.
- **Signature moment:** the trophy plaque is engraved: the title and the game date are cut letter by letter into brass with a fine haptic per letter, then it drops onto the shelf it will live on in the cabinet. For the net worth milestone the figure is an odometer that rolls over the round number.
- **Unfinished:** the goal sound and success haptic fire in `advanceOneDay` (`GameStore.swift:477`), seconds before this popup appears, on top of the day-close sound. The full-screen reward figure is a `CountedFigure` with `delay: 0.5` (`Celebration.swift:182-183`): `delay` is never read and the first-appearance rule means it does not roll. `@State shown` (`ReportPrompt.swift:113`) is unused.
- **Effort:** M.

### 7. GroupReviewPopup (quarterly review)
`Features/Stats/GroupReviewPopup.swift:57` · popup

- **Reach:** automatic when a quarter closes and nothing else is open, from week 52 on (`:6-9`; `Engine/Sources/Businesses/Gates.swift:89`). Pick one or two targets, or defer, or skip.
- **Looks like:** tall card "Quarterly review". A grey box of seven label and value rows with small triangles and percentages; a second grey box grading last quarter's targets with the word "Beat", "Met" or "Missed" in 13.5 pt; then target options as grey boxes with an SF Symbol circle or filled check; then three full-width buttons stacked in the scroll body.
- **Motion and feedback:** `Haptics.tap` on toggle (`:171`), `Haptics.success` on set (`:16`). Selection swaps fill with no animation. Setting targets opens a second modal, "Done / You chose: ..." (`:17`).
- **States:** first review has no graded block. "Set these targets" is tappable with nothing picked and silently does nothing (`:72-74`).
- **Why it reads as a form:** it is a checklist with a submit button. Being graded on your own targets, the one exam in the game, is one word of text.
- **Signature moment:** a boardroom table: last quarter's target cards are turned over one at a time and stamped BEAT, MET or MISSED with a rubber-stamp thud, then the player pins one or two new target cards to the board.
- **Effort:** M.

### 8. ReportsContent and ReportsPage (Reports, Week / Month / Year)
`Features/Reports/ReportsView.swift:6`, `:31` · screen with three tabs

- **Reach:** Phone, Stats app, Money section, "Reports" row (`Features/Stats/StatsApp.swift:98-104`). Three taps from Home. Swipe or tap between Week, Month, Year; step earlier and later with chevrons; tap any row for detail.
- **Looks like:** underlined text tabs. A period picker (chevron, title and range, chevron). Hero: caps "Profit after tax", a 40 pt figure with a triangle, a change note, a Net worth line. Then a chart card, "IN SHORT" story rows, a "Profit and loss" table of glyph, title, value, change, chevron rows, and a "Behind the figures" table of links.
- **Motion and feedback:** `staggerReveal(0...4)` on the five blocks (`:94-98`); the chart card also wipes in left to right (`:95`); `Haptics.choose` on the step buttons (`:116`); tab change via `SegmentPager`. Stepping to another period swaps content with no transition, but because the figures already exist they do count to the new values: this is the one place the count-up runs.
- **States:** empty: a glyph, "No report yet" and two sentences (`:68-70`). Partial first period note (`:145-148`). No loading.
- **Why it reads as a web page:** it is an accounting dashboard: KPI, chart, table, link list. Periods are steps on a control, not pages of a book.
- **Signature moment:** the reports are the bound ledger. Earlier and later turn the page with a paper curl and a soft thump, the hero figure is written in ink, and a red ribbon marks the current period.
- **Dead branch:** `companyID` is always nil (the only constructor call is `StatsApp.swift:100`), so every company-scoped path in this file and `ReportLedger.swift` ("Your share", `companyPeople`, the per-company `ReportFormat`) is unreachable.
- **Performance:** `SegmentPager` is a paging `TabView`, so all three kind pages, each with a chart, are built. Reports are memoised per kind (`:48-54`).
- **Effort:** L with its detail pages.

### 9. ReportChartCard and ReportHistoryChart
`Features/Reports/ReportOverview.swift:118`, `:62` · component

- **Looks like:** caps "LAST WEEKS", a two-option pill (Profit after tax, Net worth), a 150 pt Swift Charts bar chart of up to 12 periods, the selected bar solid gold and the rest at 32%, a zero rule, trailing axis labels.
- **Motion:** a mask wipe when the metric changes (`:131-132`, 0.9 s, `Design/HeldValue.swift:73-87`). No bar growth, no selection animation.
- **States:** fewer than two reports: one caption line (`:112`).
- **Interaction gap:** bars cannot be tapped or scrubbed to change period, although the picker above does exactly that.
- **Signature moment:** bars rise in order like stacks of coins being counted out, and dragging a finger along them scrubs the period with a detent haptic per bar.
- **Effort:** S to M.

### 10. ReportStoryRows
`Features/Reports/ReportOverview.swift:138` · component

- Up to five engine sentences, each in its own small card with a 32 pt glyph circle chosen by matching words in the sentence (`:141-148`). No motion. Reads as a feed of system messages.
- **Signature moment:** margin notes in the owner's handwriting beside the page, each appearing as if written.
- **Effort:** S.

### 11. ReportLineDetail
`Features/Reports/ReportOverview.swift:168` · screen (pushed)

- **Reach:** tap a profit and loss row. Stock push onto a `SettingsPage` (`ReportsView.swift:64-66`).
- **Looks like:** a figure card, a 120 pt bar chart with the x axis hidden, a "BY COMPANY" list.
- **Motion:** chart mask wipe (`:222`). The change note uses unicode arrows "↑ ↓" (`:54`), unlike the drawn triangles everywhere else.
- **States:** "Nothing earlier to compare with." No chart below two periods; no company list for one company.
- **Signature moment:** the line splits: the total bar breaks into one segment per company, each sliding to its row.
- **Effort:** S.

### 12. Report detail tables: net worth, cash, people, tax, companies
`Features/Reports/ReportsView.swift:212-363`; rows in `Features/Reports/ReportParts.swift:23, 67, 86` · screens (pushed)

- **Looks like:** one `CardSection` each: a Start, End, Change table; a flow list from "At start" to "At end"; label and value rows such as "Staff hired / left   3 / 1"; a ranking with "Best" and "Weakest" chips.
- **Motion:** none on entry beyond the push. Figures are `live` and static.
- **States:** "No company has figures for this period." (`:220`).
- **Why it reads as a form:** these are spreadsheet rows on a settings page.
- **Signature moment (one, for the cash page):** a waterfall: the opening balance, then each flow drops in as a green or red block, landing on the closing balance.
- **Effort:** M for the set.

### 13. ReportMovements (Transactions)
`Features/Reports/ReportLedger.swift:17` · screen (pushed)

- **Looks like:** three figures (Money in, Money out, Movements), a wrap row of filter buttons with counts, a list of label, company and date, amount. "Show 60 more" at the bottom.
- **Motion and feedback:** none. Filter buttons have no haptic and the list swaps instantly.
- **States:** two empty captions (`:54`); a footnote when the 40-movement cap makes the period incomplete (`:68`).
- **Signature moment:** a bank statement printing: lines feed in from the top with a running balance in the margin, money in on the right in black, money out in red.
- **Performance:** movements are rebuilt and sorted on every body, and counted once per kind for the chips (`:27, 45`). Bounded by 40 per company (`Engine/Sources/Simulation/InboxAndReportReads.swift:94`). Not lazy.
- **Effort:** M.

### 14. ReportBills (Bills and payroll)
`Features/Reports/ReportLedger.swift:101` · screen (pushed)

- **Looks like:** three figures (Due in 30 days, Your cash, Short by), "Coming due" list with "Tomorrow" or a date in amber inside 7 days, "Paid in this week" list.
- **Motion:** none.
- **States:** two empty captions (`:119, 145`). A shortfall is one red number.
- **Signature moment:** a bill spike: invoices stacked on a desk spike in due order, the overdue ones curling red, and each paid one stamped PAID as the list loads.
- **Performance:** `financeOverview` and `companyMovements` recomputed every body (`:109-110`).
- **Effort:** M.

### 15. TaxTable and YearTaxBlock
`Features/Reports/TaxViews.swift:42`, `:78` · component

- **Reach:** in the year report within 8 weeks of an assessment (`:82`).
- **Looks like:** caps title, rows of tax name, amount and a rule sentence, "Still to settle" total. No motion.
- **Signature moment:** a tax return form whose boxes fill in order and whose total is stamped by the tax office.
- **Effort:** S.

### 16. TaxEstimateCard
`Features/Reports/TaxViews.swift:88` · component, dead

- No call site anywhere in the app. Contains a grammar slip: "Your cash of X are Y short" (`:133`). Decide: wire it into Bank or the year report, or delete it.
- **Effort:** S.

### 17. StatsApp and StatsOverview
`Features/Stats/StatsApp.swift:6`, `:19` · screen

- **Reach:** Phone, Stats. Scroll; tap a company to open its finances; three links out (Reports, Where the money went, Annual reports).
- **Looks like:** four hairline sections, You, Companies, Money, Records, each a stack of compact rows with a line glyph, a title and a right-aligned value. At most 15 fixed rows plus one per company. No chart, no picture, no player card.
- **Motion and feedback:** none of its own; `Haptics.tap` comes from `LedgerRow`.
- **States:** two caption-only empties (`:68, 136`). Annual reports row is absent before week 52 with no locked teaser (`:112`).
- **Why it reads as a web page:** it is a settings list of numbers. A game's stats screen is where a player admires their run.
- **Signature moment:** the owner's office wall: best week as an engraved plaque that is re-cut when beaten, days in business on a flip counter, each company a framed certificate with its trade picture.
- **Wrong copy:** "Week, month, quarter and year" (`:102`): there is no quarter report (`Engine/Sources/Simulation/ReportModels.swift:5`).
- **Performance:** `e.reports(.week).last` in body, not memoised (`:87`), plus `milestoneProgress`, `playerLevel`, `careerStatus` each render.
- **Effort:** M.

### 18. AnnualReportsScreen (Reviews and reports)
`Features/Stats/AnnualReportView.swift:169` · screen

- **Reach:** Stats, Money, "Annual reports", from week 52.
- **Looks like:** a "Quarterly review" section (standing sentence with a triangle, running targets in a glass box, up to eight past quarters with a grade word), a row of year capsules, the report page in a 60% surface box, two share buttons with SF Symbols.
- **Motion and feedback:** `Haptics.tap` on share (`:270`). The year capsules use `.buttonStyle(.plain)`: no press state, no haptic, no transition between years (`:245-250`).
- **States:** before the first year closes: one caption (`:186-189`). Export failure raises a warning popup (`:272`).
- **Performance:** a share tap renders both the PDF and a 3x PNG synchronously on the main thread whichever was asked for (`:131-155`), with no progress indication.
- **Signature moment:** the reports stand on a shelf as bound volumes with the year on the spine; tapping one pulls it out and opens it.
- **Effort:** M.

### 19. AnnualReportPage
`Features/Stats/AnnualReportView.swift:15` · component (also the exported page)

- **Looks like:** masthead "ANNUAL REPORT", the year in display type, a profit figure in green or red, four figure tiles, a company list, quarter grades, then "A LETTER FROM THE OWNER" in a serif face ending in an italic accent-coloured closing line.
- **Motion:** none.
- **Fixed sizes:** 13.5, 16 and 20 pt fonts ignore Dynamic Type (`:11, 119, 121, 124`).
- **Why it falls short:** it is the best-written thing in the slice and it is drawn as a dark rounded box in a scroll list. The exported image is the same dark box.
- **Signature moment:** cream paper, a letterpress masthead, and the owner's name signed at the end with a pen stroke drawn live; the shared image is that page.
- **Effort:** M.

### 20. GoalsApp and GoalsContent (Goals: Daily / Weekly / Season / Long-term)
`Features/Goals/GoalsApp.swift:7`, `:59` · screen with four tabs

- **Reach:** Phone, Goals; the Home goal strip; reward links. Arrives on a requested tab and row.
- **Looks like:** the pass strip pinned on top, underlined text tabs with red count bubbles, then a page of cards.
- **Motion and feedback:** pager slide; scroll to the focused row after 0.35 s (`:119-121`); focus outline pulses five times at 0.45 s then stays lit until it snaps off at 2.8 s (`:55, 110-113`).
- **States:** before the first company: one card of text per mission list (`:369`).
- **Why it reads as a web page:** a tabbed to-do list of identical cards. Nothing says these are jobs in a business.
- **Signature moment:** the owner's clipboard: each tab is a sheet, a finished job is struck through in pen, and switching tabs flips the sheet over the clip.
- **Performance:** all four pages are built; each render calls `missionsReady` three times for badges and `openGoalClaims` once (`:68, 124-133`); `syncMissions` copies the whole engine to test for change on appear and every day tick (`Core/GameStore+Missions.swift:8-15`), and Home's strip does the same.
- **Effort:** M for the shell.

### 21. GoalsPassStrip
`Features/Goals/GoalsApp.swift:142` · component

- **Looks like:** gold-tinted gradient card: "Battle pass", "Season 3", days left or a green "N rewards ready" tag, "Level 7 of 50", XP, a 5 pt gold bar, a 30 pt thumbnail of the next reward.
- **Motion:** the bar animates 0.22 s when the fraction changes (`Design/SystemKit.swift:235`). Press dims.
- **Signature moment:** when a mission is claimed below it, XP motes fly up into the bar, the bar fills and on a level-up the number flips and the next reward thumbnail swaps with a flash.
- **Effort:** S.

### 22. MissionRowView and GoalRowView, and the claim
`Features/Goals/GoalsApp.swift:311`, `:227`; `Core/GameStore+Missions.swift:43-48` · component and flow step

- **Looks like:** a card with a 38 pt progress ring, a title, a word for progress ("About halfway"), three small reward chips (XP, cash, gold), and when ready an accent "Claim" capsule and an accent border.
- **Motion and feedback:** ring arc animates 0.22 s (`Features/Goals/GoalsFeed.swift:118`). `goldPulse` on a finished ring is an empty modifier (`:126`; `Design/MotionFinance.swift:27-30`). Claim: `Haptics.success`, then a blocking "Mission done" popup listing "+40 XP  +$500  +2 gold" with a Done button; goal claims open "Reward claimed" the same way or the reward reveal popup (`GameStore.swift:625-640`).
- **States:** claimed rows grey their title and hide chips. No locked state.
- **Why it reads as a form:** tap a button, get a dialog, tap Done. The reward never moves.
- **Signature moment:** the ring snaps shut, the row's coins and XP lift off the card and fly to the wallet and the pass bar, and the card stamps "PAID" and slides to the bottom. No dialog.
- **Effort:** M.

### 23. GoalsDailyTab streaks
`Features/Goals/GoalsApp.swift:378` · tab

- "Today's missions" plus a Streaks card of three rows: Mission streak, Login streak, Play streak, each an SF Symbol tinted amber when active and "N days". No motion.
- **Signature moment:** one flame that grows with the streak and visibly gutters on the day it is at risk.
- **Effort:** S.

### 24. GoalsWeeklyTab and GoalsSeasonTab
`Features/Goals/GoalsApp.swift:412`, `:420` · tabs

- A mission list each. The Season tab adds a text card with pass progress and days left and titles its list "This month's missions". No motion of their own. The pass progress repeats, as plain text, what the pinned strip above already shows.
- **Signature moment:** a week planner strip across the top of the Weekly sheet: each day played inks in, so a mission that "takes a few sittings" shows the sittings.
- **Effort:** S (inherits the row work).

### 25. GoalsLongTab
`Features/Goals/GoalsApp.swift:447` · tab

- **Looks like:** "Your level" card (level, XP, gold bar, next unlock line) that opens the level ladder popup; "Missions" (the tutorial ladder) as goal rows; "Career" with a 52 pt ring and rank title, then open career goals, then "N career goals finished."
- **Motion:** `Haptics.tap` on the level card (`:476`), ring and bar fills.
- **States:** finished career goals collapse to one caption line; there is no record of what was achieved.
- **Performance:** `Career.goals` and the ladder are recomputed in body (`:456-457`); not lazy.
- **Signature moment:** promotion: the nameplate with the rank title slides out of its holder and the new one slots in with a click.
- **Effort:** M.

### 26. HomeGoalStrip
`Features/Goals/HomeGoalStrip.swift:6` · component (on Home)

- **Looks like:** one hairline row: a glyph, a caps label and a title with a chevron; or green "Rewards ready (3)" with a Claim capsule; or for 1.3 s "Rewards claimed" with a check.
- **Motion and feedback:** `Haptics.tap` (`:36, 74`); the three states swap with no transition; the check's `goldPulse` does nothing (`:64`).
- **Claim all:** pays every mission then every goal, raising one popup for the missions and one per goal reward, each needing Done (`Core/GameStore+Missions.swift:51-63`). The "Rewards claimed" state plays underneath them, unseen.
- **Performance:** every Home redraw reads mission entries for three periods, `claimableGoals(now:)`, and runs `GoalsFeed.next` (`:13-17`), none memoised. Home redraws on every store change.
- **Signature moment:** Claim sends cash chips up into the net worth figure and XP into the pass card, then the strip flips over to the next goal.
- **Effort:** S to M.

### 27. SeasonView (Season Pass: Rewards and Collection)
`Features/Season/SeasonView.swift:5` · screen with two tabs

- **Reach:** the pass strip in Goals, the Home pass card, the Store, reward links.
- **Looks like:** a summary card (season, days left, progress sentence, bar, "Claim N rewards"); a two-option capsule tab bar; Rewards: 50 rows, each a Free cell, a 34 pt numbered circle and a Premium cell, every cell a 44 pt thumbnail with a title and a status word. Collection: a list of owned items with "Use" or "In use". A pinned "Unlock battle pass" bar while premium is closed.
- **Motion and feedback:** auto-scroll to the first claimable or current tier 0.15 s after appear (`:37-43`); tab pill slides with `matchedGeometryEffect` and content cross-fades with a 10 pt rise (`:29-30, 86, 92`); `Haptics.tap` on tabs and the unlock bar (`:85, 112`); `Haptics.success` on a claim, then the reward reveal popup (`:203-206`). No per-row motion: a claimed cell just greys.
- **States:** locked premium cells show a lock and "Premium" and a tap opens the Store (`:192`). Unreached tiers at 72% opacity. Collection empty: one line (`:212`). Offline claim: the model sets a store problem and returns nothing (`Features/Season/SeasonModel.swift:63`); this view shows no feedback for the tap.
- **Why it reads as a web page:** a 50-row, two-column table. There is no track, no position marker, no sense of travelling along a pass.
- **Signature moment:** a real track: a rail runs down the middle with the player's marker on it, reaching a tier breaks its seal, and a claimed reward lifts out of its cell and flies to the Collection tab or onto the avatar.
- **Performance:** 50 rows and 100 thumbnails in a plain `VStack` (`:134`), each thumbnail possibly rendering an avatar wearing the item (`Design/RewardThumb.swift:194-213`); `collection` filters the whole catalogue each body (`:208`).
- **Effort:** L.

---

## Cross-cutting

### Patterns repeated across these files
- **Modal after every action.** Day end, week end, goal reached, unlock, mission claimed, goal claimed, targets set: each is a centred card with a button. There is no non-blocking feedback in the slice.
- **Reveal by fixed delay.** `Task.sleep` chains and `.delay()` drive every sequence (`MorningBriefing.swift:82-98`, `WeekReportShell.swift:323-345`, `ReportPrompt.swift:136-142`). Nothing is tied to what is being shown, and none of it respects Low Power Mode's own 1.6 s wait.
- **Figures that claim to be live.** `ArrowAmount(live: true)` and `CountedFigure` appear on 21 lines of this slice. They count only when a value changes while on screen, and then by a 33 ms sleep loop over at most 0.35 s, about ten updates, not display-linked (`Design/CountedFigure.swift:65-72`).
- **Text as status.** Grades, progress ("About halfway"), streaks and tier state are words in caption type.
- **Haptics.** One soft tap for almost everything; the day turning over is a single light impact, weaker than a button press.

### Shared components this slice leans on
`GamePopup` and `CenterSheetFrame` (all popups), `PopupOptionButton`, `ArrowAmount`, `CountedFigure`, `ChangeNote`, `Card`, `CardSection`, `OverviewTable`, `LedgerRow`, `LedgerSection`, `SectionTabs`, `SegmentPager`, `ProgressLine`, `RewardThumb`, `ConfettiBurst`, `FullScreenCelebration`, `staggerReveal`, `drawsItself`. Polishing `CountedFigure`, the popup frame and `ProgressLine` once pays off across every surface above.

### Inconsistencies between sibling screens
- **Four segmented controls:** `SectionTabs` (Reports, Goals), `SegmentedPill` (chart metric), a hand-built capsule bar (Season), plain capsule chips with no press state (annual years).
- **Six card treatments:** `Card`, `GoalsCard`, `LedgerSection` hairlines, `liquidGlass`, `glassSurface`, `StoreSurface`, plus raw `Theme.surface` boxes in the review popup and annual tiles.
- **Continue gating:** daily gated 1.6 s, weekly not at all, full-screen celebration 1.95 s, goal celebration auto-dismisses.
- **Names:** "Battle pass", "Season Pass" and "pass" for one thing; "Level" in the strip and "Tier" in the cells of the same pass (`GoalsApp.swift:172`, `SeasonView.swift:162, 187`); "Missions" for both the rotating missions and the tutorial ladder; a Season tab whose list is "This month's missions"; the Goals app is `PhoneApp.season` in code.
- **Arrows:** drawn triangles nearly everywhere, unicode "↑ ↓" in line detail notes.
- **Fonts:** fixed point sizes in `GradeWord` and the annual letter; text styles elsewhere.

### Dead, broken or unfinished
- `GoldPulse` is an empty modifier (`Design/MotionFinance.swift:27-30`); its two call sites (every goal ring, the Home claimed check) expect a pulse.
- `DrawInOnce` ignores its `duration` argument (`MotionFinance.swift:4, 17`); `drawsItself(duration: 0.7)` in `ReportsView.swift:95` has no effect.
- `CountedFigure.delay` is never read; the first-appearance rule makes every popup figure static.
- Published by the advance path and read by no view: `paymentNotice`, `lastDayChanges`, `homeEvents`, `homeCliffhanger` (`GameStore.swift:143, 193, 194, 205`). `DayChip` keeps five fields; only `profit` is read (`HomeView.swift:153`). These look like the remains of a removed day-result animation on Home.
- `TaxEstimateCard`, `GameStore.rewardsReadyCount`, `GameStore.dailyGoal()`, `ReportPage.summary`, `CelebrationPopup.shown`: no users.
- `DayCloseView`'s priority line and the engine's "best day this week" never reach the screen.
- All `companyID` branches of Reports are unreachable.
- Week report record "confetti" is probably invisible; the report card probably jumps in height on its first frames. Both need a device check.
- Stats copy promises a quarter report that does not exist.

### Performance, in order of how much the loop feels it
1. **The whole day runs on the main actor** (`GameStore.swift:465-529`) after a fixed sleep. `engine = e` clears the memo box and republishes to every screen; nine more `@Published` writes follow in the same turn, four of them unread.
2. **Stored reports are decoded by a JSON encode then decode round trip per report, per call** (`Engine/Sources/Simulation/Reports.swift:62-73`): up to 26 weeks, 36 months and 10 years. `pendingReportPrompt` reads all three kinds and is called on every Next day (`GameStore.swift:479`), on every Home appear (`:533`) and on report dismiss (`:547`). `weekRecap` reads the same lists four or more times as the week report opens (`WeekStory.swift:185-269`). `StatsOverview` reads the week list every render.
3. **Popup bodies are built twice** by the fit-size frame, doubling every task and `onAppear` inside the daily card.
4. **Type erasure in the week report** (nine `AnyView`s) and a `GeometryReader` per bar.
5. **Non-lazy long content:** 50 pass rows with 100 thumbnails; four Goals pages and three Reports pages all built behind a paging `TabView`.
6. **Unmemoised engine reads in bodies:** Home goal strip, Goals badges, Long-term tab, Bills, Transactions.
7. **Synchronous export** of the annual report at 3x on the main thread.

### What a plan should take from this
The loop needs one decision before any screen work: whether the day plays out on Home (figures and companies animating in place, a light summary that does not block) or stays a modal. Everything in surfaces 1 to 6 follows from that. Reports, Stats and Goals then need a shared material (the ledger: paper, ink, stamps, ruled totals) so they stop being four differently styled lists, and a single working number roll and reward flight that every surface reuses.
