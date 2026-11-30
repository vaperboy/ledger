# Stage 5. Events

## What the player gets (five lines at most)

- Every engine message, report line, celebration and store notice lands at one of four levels: a gold-edged toast at the top, a card in the Home grid, a full-screen moment, or a red-and-gold alarm. Nothing is silently dropped.
- Money events are the figure itself: the amount shows large, the cash or worth figure rolls where it is, the haptic ticks and the tone deepens with the size; cash running low turns the balance amber, then red.
- People events lead with the person's face; deals and milestones rise as the black-glass gold card with crests, a gold thread and a seal, and the biggest carry one of the 30 paintings.
- Crises drain the colour from the game and must be answered, each with its own title, glyph and rolling cost; an answered decision tells its real result, good or bad.
- Game over powers the dashboard down card by card, rolls the final net worth to rest, then opens a scrollable career summary with New career.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 5.1 How loud each kind of event is. Chosen: **Four levels**. Toast (gold-edged pill at the top, about 2 s, never blocks, at most two stacked) for routine results; Card (in the Home grid, in its family style) for notable events; Moment (full screen with one of the 30 paintings, choreography, sound, haptic) for milestones; Alarm (full-screen red and gold, must be answered) for crises. Assign every event in `map/game-events.md` one level; build the toast (none exists today) and make `store.show` route to it instead of dropping messages.
- 5.2 Money events. Chosen: **The figure is the event**. The amount appears large, then the figure it changes (cash, net worth, a company's profit) flashes and rolls wherever it is on screen, with tick haptics and a tone that deepens with the size of the sum. Large payments get a gold-edged card. Cash running low turns the cash figure amber, then red (today the warning is invisible).
- 5.3 People events. Chosen: **Faces first**. Every people event leads with the person's portrait, large. A hire: the portrait slides into the team strip while headcount and wage cost roll. A leaver: the portrait fades to grey and slides out. A poaching offer: the rival's crest pulls at the portrait. Uses existing portraits; none of the 30 paintings go to people events.
- 5.4 Deals and milestones. Chosen: **The gold card moment** (`board/world-brass.html`, moment screen). A black glass card edged in glowing gold rises over the dimmed grid; the figure is huge and rolls; the two parties' crests are joined by a gold thread that draws in; a seal pill (Signed, Sold, Listed, Won) lands with a thud; gold dust and faint rays. One template, about eight layouts (contract, tender, sale, listing, exit, trophy, net-worth threshold, level or rank). The biggest milestones (company sold, listed, first million, rich list, awards, first year) add one of the 30 paintings behind the card.
- 5.5 Crises and the end of a career. Chosen: **Red and gold alarm**. The grid loses its colour, the affected card pulses red and moves to the top, then a full-screen alarm shows what happened, what it costs (figure rolling down) and the choices, with a heavy double-thud haptic and a low tone. Each crisis has its own title and glyph (no shared hard-coded title). Game over: the dashboard powers down card by card, the final net worth rolls to rest, a scrollable career summary follows, then New career. Bankruptcy and game over each take one painting.

Also carried out here, because stage 5 lists the families the paintings belong to:

- 1.3 How much new painted art. Chosen: **Moments only**: about 30 new paintings, one key image per family of game event (stage 5 lists the families). Screens keep code-drawn glow, charts and cards plus the best existing art inside cards. New paintings must match one style (the painted gold-trim props) and are generated only after the owner confirms the cost.

## Depends on, and what depends on it (stage and package ids)

Depends on (merged on the polish branch before the named package starts). Before 5-B, run from `native/App/Ledger` and stop the stage, reporting the names, if any line prints `MISSING` (do not build a local stand-in):

```sh
for n in "final class MBEventCenter" "struct MBEvent:" "enum MBEventLevel" "enum MBEventFamily" "struct MBEventChoice" "struct MBToastHost" "struct MBEventCard" "struct MBDecisionCard" "struct DecisionCardSummary" "final class DecisionBoard" "struct MBCardGrid" "struct MBPortrait" "struct MBCrestWell" "struct HomeSummary" "final class MBDayTurn" "func finishDayTurn" "struct MorningCardHost" "struct RecapHost" "enum MBFeel" "enum MBHaptics" "enum MBSoundCue" "enum MBSound" "enum MBMoneySize" "struct MBRollingFigure" "struct MBHoldButton" "struct MBSeal" "struct MBTag" "struct MBPill" "struct MBTermCapsules" "struct MBRingGauge" "struct MBGoldDust" "struct MBRays" "func mbGlassCard" "func mbCard" "func mbWell" "struct MBPictureBand" "struct MBArt" "enum MBArtKey" "enum MBIcon" "enum MBMotion" "class TestHooks" "enum TestHookRunner" "enum GalleryCatalog" "func sleep(_ seconds"; do grep -rq "$n" . || echo "MISSING $n"; done
```

- Stage 0: 0-C2 (`TestHooks`, `TestHookRunner` with `TestEvent`, `-ui-event`, `-ui-slow`, `-ui-reduce-motion`, `ledger://test/event?name=`, `Motion.sleep(_:)`), 0-D (`GalleryCatalog`, `GalleryScreen`), 0-E (`FilmTests.swift`, `film-list.txt`, `native/tools/filmstrip.sh`), the engine toolchain on Linux.
- Stage 1: tokens `MB.*` including `MB.alarm`, `MB.alarmHi`, `MB.alarmInk`, `MB.alarmGround`, `MB.alarmGlow`, `MB.groundDeep`, `MB.brassEdge`, `MB.caution`, `MB.info`; `mbText` roles; `MBMoneyFormat`; `MBMoney`; surfaces `mbCard`, `mbGlassCard(edge:)`, `mbWell`, `MBPictureBand`, `MBGoldDust`, `MBRays`; `MBIcon` with every glyph named in DESIGN.md 10.3 and 10.4; 1-R's paintings (the code works without them, see 5-B step 3).
- Stage 2: `MBMotion` (7.1) with `MBMotion.resolved(_:context:)`, `\.mbMotion`, the 7.2 animations, `MBRollingFigure`, `MBDeltaLabel`, `MBFeel`, `MBHaptics`, `MBMoneySize.of(change:netWorthBefore:)`, `MBSoundCue`, `MBSound`, `MBSeal`, `MBTag`, `MBPill`, `MBChip`, `MBPrimaryButtonStyle`, `MBSecondaryButtonStyle`, `MBQuietButtonStyle`, `MBHoldButton`, `MBTermCapsules`, `mbSheet`, `mbConfirm`, `MBTabBar(selection:badges:locked:onSelect:onReselect:)`.
- Stage 3: `@Observable GameStore` read with `@Environment(GameStore.self)`, `DayCompute`, `DayResult`, `GameStore.applyDay(_:)`, `isAdvancing`, `whenIdle`, `MBArtLoader` with `prewarm`.
- Stage 4: 4-B (`MBCardGrid`, `MBGridItem`, `MBPortrait`, `MBCrestWell`), 4-C (`MBEvent`, `MBEvent.Tone`, `MBEventChoice`, `MBEventCenter` with `post`, `hold`, `releaseCards`, `takeHeldToasts`, `endHold`, `setCovered`, `dismissToast`, `dismissCard`, `toastDuration`; `MBToast`, `MBToastHost`, `MBEventCard`; `GameStore.events`; `EventCenterTests`), 4-D (`DecisionAnswer.good`, `DecisionAnswer.cashChange`), 4-E (`MBDayTurn`, `GameStore+DayTurn.swift`, `finishDayTurn`), 4-F (`DecisionCards.swift`, `MBDecisionCard`, `DecisionBoard`), 4-G (`MorningCardHost`), 4-H (`HomeSummary`, `HomeCards.swift`, grid ids `networth`, `event.<id>`, `company.<id>`), 4-J (`RecapHost`), 4-O.

What depends on this stage:

- Stage 6 (6-D founding, 6-O hooks): `MBEventCenter.beginTask(_:)` and `endTask(_:)` (5-B step 5), `MBEventCenter.post`, `MBMomentStage` pieces (5-E). 6-B rewrites `RootView.swift`: it must keep the game-over condition `store.showsGameOverPage` that 5-K puts there.
- Stage 7 (7b-C hire card, 7c-C Sold moment): post `MBEvent` with the fields 5-B keeps compatible; 7c-C's id `"sold-<companyID>-<week>"` is matched by 5-5 and the 10 s id rule (5-B step 5).
- Stage 8 (8a loan moment, 8a cash tint, 8c ticker divert): post `.moment` with `layout: .contract`; keep `.mbCashTint(rest:)` (5-2) on the rebuilt balance; 8c adds `divert` to `MBEventCenter` itself.
- Stage 9: the box stage calls `beginTask("box")` and `endTask("box")`; the season claim posts nothing.
- Stage 10: its CI guard forbids `RedAlertPopup`, `HomeAlertPopup`, `NoticePopup`, `CelebrationPopup`, `UnlockPopup`, `FullScreenCelebration`, `ErrorPopup`, `DecisionPopup` (all deleted by 5-X).

## Work packages

Rules for every package:

- Paths are under `native/App/Ledger/` unless they start with `native/`. Engine paths start with `native/Engine/`.
- Code comments say what and why in one or two lines. Never name a stage, a package, a plan, a decision or a request in code.
- The app compiles only on macOS CI. Before every push run `swiftc -parse` on each changed app file. Engine packages (5-A1, 5-A2) run their tests on Linux: `cd native/Engine && swift test --filter <Suite>`.
- Local commits only; the lead integrates and pushes to the polish branch. One `native-ios.yml` run with `which=launch` per package; proof clips are batched per wave (5-Q).
- Line numbers marked "(30 Nov)" are from the code as it stood when this was written; stages 2 to 4 move them. Find the place by the function or type name given beside the number.
- "Cue" means one `MBFeel` played with `MBHaptics.play` and one `MBSoundCue` played with `MBSound.play` in the same run-loop turn. One cue per event (DESIGN.md 10.2, last line). A container plays the event's cue; it never adds one of its own.
- Shared append-only files: `Features/Gallery/GalleryCatalog.swift`, `Core/TestHookRunner.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`. Only 5-Q edits them; other packages list their gallery rows as `samples` in their own file.
- A view's `body` never calls the engine (DESIGN.md 14.1). Everything a container draws is in the `MBEvent` value.

---

### 5-A1. Engine: a journal of what happened

- Goal: the app learns of every message and every report line the engine writes, including those that never become a message today (rich list, tender won, storm damage, strike, company sold).
- Files:
  - Create: `native/Engine/Sources/Simulation/EventJournalActions.swift`, `native/Engine/Tests/LedgerTests/EventJournalTests.swift`
  - Change: `native/Engine/Sources/GameCore/Notices.swift`
  - Delete: none
- Build:
  1. Baseline before any edit: `cd native/Engine && swift test --skip BalanceProbe 2>&1 | tee /tmp/ledger-engine-before-5.log` in the background (about 30 min). Keep the failing tests: `grep -E "error: -\[|failed" /tmp/ledger-engine-before-5.log | sort -u > /tmp/ledger-engine-before-5-failures.txt`.
  2. `Notices.swift`, directly below `public struct FeedLine` (line 34), add:
     ```swift
     /// One thing the engine said since the app last looked: a message (any route but drop) or a weekly-report line.
     public struct JournalEntry: Equatable, Sendable {
         public enum Kind: String, Sendable { case message, note }
         public var kind: Kind
         public var messageID: Int      // 0 for a note
         public var from: String        // "" for a note
         public var title: String       // the line itself for a note
         public var body: String
         public var tone: String
         public var companyID: Int
         public var route: MessageRoute // .report for a note
         public var week: Int
         public init(kind: Kind, messageID: Int, from: String, title: String, body: String, tone: String, companyID: Int, route: MessageRoute, week: Int) {
             self.kind = kind; self.messageID = messageID; self.from = from; self.title = title; self.body = body
             self.tone = tone; self.companyID = companyID; self.route = route; self.week = week
         }
     }
     ```
  3. In `extension GameState` (line 96), next to `feedKey`, add:
     ```swift
     static let journalKey = "evj"
     static let journalKeep = 200

     private mutating func journal(_ e: JournalEntry) {
         var list: [JSONValue] = rest[Self.journalKey]?.array ?? []
         list.append(.object(["k": .string(e.kind.rawValue), "id": .number(Double(e.messageID)), "f": .string(e.from), "t": .string(e.title),
                              "b": .string(e.body), "tone": .string(e.tone), "co": .number(Double(e.companyID)), "rt": .string(e.route.rawValue),
                              "w": .number(Double(e.week))]))
         if list.count > Self.journalKeep { list.removeFirst(list.count - Self.journalKeep) }
         rest[Self.journalKey] = .array(list)
     }

     /// True when nothing has been journalled since the last take.
     public var journalIsEmpty: Bool { rest[Self.journalKey] == nil }

     /// Everything journalled since the last call, oldest first; clears the journal.
     public mutating func takeJournal() -> [JournalEntry] {
         let list: [JSONValue] = rest[Self.journalKey]?.array ?? []
         rest[Self.journalKey] = nil
         return list.map { (x: JSONValue) -> JournalEntry in
             JournalEntry(kind: JournalEntry.Kind(rawValue: x["k"].string) ?? .note, messageID: x["id"].int, from: x["f"].string, title: x["t"].string,
                          body: x["b"].string, tone: x["tone"].string, companyID: x["co"].int, route: MessageRoute(rawValue: x["rt"].string) ?? .report,
                          week: x["w"].int)
         }
     }
     ```
  4. `note(_:tone:companyID:)` (line 97): after the duplicate check (`if ev.contains(...) { return }`, line 100) and before `if ev.count < 300`, add `journal(JournalEntry(kind: .note, messageID: 0, from: "", title: text, body: "", tone: tone, companyID: companyID, route: .report, week: week))`. A duplicate line in the same week is not journalled (the early return stays first).
  5. `addMessage` (line 144): in `case .report:` after the `feedLine` call add `journal(JournalEntry(kind: .message, messageID: id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: .report, week: week))`. After `inbox.insert(m, at: 0)` (line 183) add `journal(JournalEntry(kind: .message, messageID: m.id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: r, week: week))`. `case .drop` journals nothing.
  6. `EventJournalActions.swift` (NEW):
     ```swift
     import GameCore
     import Finance

     public extension GameEngine {
         /// What happened since the app last asked: messages and report lines, oldest first. Clears the journal.
         mutating func takeJournal() -> [JournalEntry] {
             var out: [JournalEntry] = []
             update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in out = s.takeJournal() }
             return out
         }

         /// True when the journal holds nothing; lets the app skip a write when nothing happened.
         var journalIsEmpty: Bool { state.journalIsEmpty }
     }
     ```
     Match the imports to `native/Engine/Sources/Simulation/DecisionAnswers.swift` (it uses `update` with `FinanceContext`).
  7. `EventJournalTests.swift` (NEW, `final class EventJournalTests: XCTestCase`, `@testable import Simulation`, setup as in `DecisionChoiceTests.swift`), each test on `var e = try GameEngine.showcase(days: 45)` after `_ = e.takeJournal()`:
     - `testReportRouteMessageIsJournalledNotInboxed`: `e.update { s, _, _ in s.addMessage(from: "Market", title: "Rival opens next to Test", body: "b") }`; inbox count unchanged; `takeJournal()` returns one entry with `kind == .message`, `route == .report`, `from == "Market"`.
     - `testInboxMessageIsJournalledWithItsID`: the id `addMessage(from: "Bank", title: "Loan back on track at X", body: "", tone: "good")` returns is the one entry's `messageID`, with `route == .inbox`.
     - `testNoteIsJournalledOnceAWeek`: two `s.note("Same line", tone: "bad")` give one entry.
     - `testDropIsNotJournalled`: `addMessage(from: "Trophy wall", title: "T", body: "")` gives no entry.
     - `testTakeClears`: a second `takeJournal()` is empty and `journalIsEmpty` is true.
     - `testJournalIsCapped`: 250 distinct notes give 200 entries; the last is note 250.
  8. Run `swift test --filter EventJournalTests`, then the full suite in the background; its failure list must equal the baseline file.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: journal `.drop` messages; change `MessageRoutes.classify`, `note`'s duplicate rule or any rule of the game; read the journal anywhere in the engine (it is for the app only).
- Bugs to fix in passing (each was invisible to the app; the journal makes it routable): `Events/EventEngine.swift:354, 359` (expiry note), `Events/CompanySale.swift:157` (sale note), `Events/Startups.swift:456` (exit note), `Businesses/WeatherEvents.swift:90` (storm damage note), `Events/StrategicDecisions.swift:357` (strike note), `GameCore/Notices.swift:47, 51, 53` (tender award, rich list and sender "Market" routed to report only).
- Proof: `swift test --filter EventJournalTests` passes on Linux; the full suite's failure list equals the baseline (paste both line counts in the commit body).
- Size: M

---

### 5-A2. Engine: one classifier from message to event row

- Goal: every message, report line and celebration the engine produces is recognised as one exact kind of event, so the right presentation plays for it; the rules are tested on Linux.
- Files:
  - Create: `native/Engine/Sources/Simulation/EventRows.swift`, `native/Engine/Tests/LedgerTests/EventRowsTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-A1 (`JournalEntry`).
  2. `EventRows.swift`: `public enum EventRow: String, CaseIterable, Sendable` with exactly these cases in this order (raw value = case name). The group label names the DESIGN.md 10.4 section.
     - Decisions (B1): `decisionCompany`, `decisionPack`, `decisionFiller`, `decisionStrategic`, `decisionMisconduct`, `decisionFollowUp`, `decisionAnswered`, `decisionExpired`, `managerHandled` (a question a manager answered).
     - Money in (B2): `daySales`, `bigPayment`, `goodAutoEvent`, `dividendIn`, `quarterlyResults`, `companySold`, `startupExit`, `fundClosed`, `deferredSaleMoney`, `prizeClaimed`.
     - Money out (B3): `badAutoEvent`, `taxAudit`, `inspectionFine`, `deliveryTrouble`, `stockLoss`, `supplierChange`, `supplierEnded`, `payrollShort`.
     - Debt (B4): `loanTrouble`, `loanOnTrack`, `lendersWantCash`, `overdraftExceeded`, `aboutToBeSold`, `companyBankrupt`, `creditRatingCut`, `yearEndTax`, `accountFrozen`, `gameOver`.
     - People (B5): `workerQuit`, `poachAttempt`, `managerResigns`, `appointed`, `serviceStory`, `retirement`, `strike`, `partnerJoins`, `partnerLeaves`.
     - Deals (B6): `offerReceived`, `buyerWalked`, `bigMeetingOffer`, `stakeBought`, `contractOffer`, `contractSigned`, `contractRenewed`, `contractPenalty`, `contractLost`, `tenderWon`, `tenderLost`, `listed`.
     - Breakage (B7): `breakdown`, `ransomware`, `fire`, `healthScare`, `dataLeak`, `premisesDamage`.
     - Law (B8): `lawsuit`, `courtWon`, `courtLost`, `suedByParty`, `investigation`, `scandal`, `rulesFavour`, `competitionAuthority`, `antitrust`, `licenceReview`, `dirtyTrick`, `tradeAssociation`.
     - Rivals (B9): `rivalOpens`, `rivalPriceCut`, `rivalBust`, `rivalGroupMove`, `outvotedSold`, `marketEvent`, `marketCrashWarning`.
     - Weather and economy (B10): `stormComing`, `stormDamage`, `weatherForecast`, `bigWeatherWarning`, `countryEvent`, `inflation`, `macroShock`.
     - Reward (B11): `trophy`, `netWorthThreshold`, `profitStreak`, `levelUp`, `featureUnlocked`, `companyFeatureUnlocked`, `newRank`, `careerGoal`, `ladderGoal`, `ambition`, `richList`, `richListTopTen`, `businessAwards`, `top50`, `firstYear`, `weeklyRecord`, `annualReport`, `startupFounded`.
     - Board (B12): `emergencyBoard`, `meetingItem`, `meetingResult`, `shareholderQuestion`.
     - Added by the plan (10.4, last table): `cashLow`, `firstCompanyFounded`, `laterCompanyFounded`, `hireSigned`, `loanApproved`, `luxuryAcquired`, `purchasePaid`, `orderFilled`, `seasonClaimed`, `boxOpened`, `actionRefused`, `saveError`.
     - App plumbing (see "Needed from DESIGN.md", item 3): `playerNotice` (a line from `store.show` or `store.tell`), `returnRecap` (back after 15 minutes away), `lockedNotice` (an app or tab is locked), `otherNews` (a message no rule names), `silent` (shown elsewhere already), `alsoToday` (the folded moments page), `moreUpdates` (the "N more updates" toast).
  3. `public var isAppSourced: Bool` on `EventRow`: true for `daySales`, `bigPayment`, `decisionAnswered`, `prizeClaimed`, `gameOver`, `contractSigned`, `featureUnlocked`, `companyFeatureUnlocked`, `weeklyRecord`, `bigWeatherWarning`, every case of the "Added by the plan" group, and every app plumbing case except `otherNews` and `silent`. `row(_:state:)` never returns these.
  4. `public struct EventFacts: Equatable, Sendable` with `source: Source` (`public enum Source: Sendable { case message, report, note }`), `from: String`, `title: String`, `body: String`, `kind: String`, `tone: String`, `status: String`, `hasOptions: Bool`, `ev: String` (`m.str("ev")`), `did: String` (`m.value("data")["id"].string`), `sev: Int` (`m.int("sev")`), `companyID: Int`, `filler: Bool` (`m.flag("filler")`), `pack: Bool` (`m.int("pk") == 1`). Initialisers: `public init(message m: Message)` (source `.message`); `public init(journal j: JournalEntry)` (source `.note` for a note, `.report` for a message entry with route `.report`; `kind` "info", `status` "done", `hasOptions` false, `ev` and `did` empty, `sev` 0, `filler` and `pack` false); a memberwise `public init(...)` with every field, for tests.
  5. `public enum EventRows`:
     - `public static func row(_ f: EventFacts, state s: GameState) -> EventRow`. Source `.note`: only the note rules N1 to N13 below, first match wins; none matches gives `.silent` (a report line that is not an event stays a report line). Sources `.message` and `.report`: rules 0 to 80 below, first match wins; none matches gives `.otherNews`. In the rules, `company` is `s.company(f.companyID)` and `name` is its `name`; `t` is the title (or the note text); `fr` the sender; `open` is `f.status == "open"`.
     - `public static func row(celebration c: Celebration) -> EventRow`: `c.kind == "trophy"` gives `.trophy`; `c.art == "milestone.networth"` `.netWorthThreshold`; `c.art == "milestone.streak"` `.profitStreak`; `c.title.hasPrefix("Level ")` `.levelUp`; `c.title.hasPrefix("New rank: ")` `.newRank`; `c.kind == "goal" && c.art == "goal.career"` `.careerGoal`; `c.kind == "goal"` `.ladderGoal`; else `.ambition`.
     - `public static func expiredTitle(_ note: String) -> String?`: for a note starting with `No answer in time on "`, the text between the first and the second `"`; else nil.
  6. Note rules (source `.note`):

     | # | Row | Rule | Engine source |
     |---|---|---|---|
     | N1 | `strike` | `t.hasPrefix("Staff at ") && t.hasSuffix(" went on strike for two weeks.")` | `Events/StrategicDecisions.swift:357` |
     | N2 | `stormDamage` | `f.tone == "bad" && t.contains(" damaged ") && t.contains(": about ")` | `Businesses/WeatherEvents.swift:90` |
     | N3 | `decisionExpired` | `t.hasPrefix("No answer in time on \"")` | `Events/EventEngine.swift:354, 359` |
     | N4 | `workerQuit` | `f.tone == "bad" && company != nil && t.hasSuffix(" left " + name + ".")` | `Events/EventEffects.swift:85` |
     | N5 | `companySold` | `f.tone == "good" && t.hasPrefix("Sold ") && t.contains(" for ") && t.contains(" to ")` | `Events/CompanySale.swift:157` |
     | N6 | `deferredSaleMoney` | `t.hasPrefix("The money still owed for ")` | `Events/CompanySale.swift:296` |
     | N7 | `startupExit` | `t.hasPrefix("Exit: ")` | `Events/Startups.swift:456` |
     | N8 | `startupFounded` | `t.hasSuffix(" is founded as a company of yours.") \|\| t.hasSuffix(" is launched.")` | `Events/Startups.swift:159, 170` |
     | N9 | `stakeBought` | `f.companyID == 0 && (t.hasPrefix("You bought ") \|\| t.hasPrefix("You now own "))` | `Events/BigMeeting.swift:63`, `Events/GroupDeals.swift:70` |
     | N10 | `buyerWalked` | `t.hasSuffix(" walked away.") \|\| t.hasSuffix(" walked away from the deal.") \|\| t.hasPrefix("Another bidder won the stake in ") \|\| t.hasPrefix("You could not raise ")` | `Events/CompanySale.swift:98, 231`, `Events/BigMeeting.swift:77`, `Events/GroupDeals.swift:66-67` |
     | N11 | `dividendIn` | `t.contains(" paid a dividend of ")` | `Events/Shareholders.swift:110, 213` |
     | N12 | `courtWon` | `t.hasSuffix(" won the case.")` | `Events/StrategicDecisions.swift:415` |
     | N13 | `shareholderQuestion` | `t.hasPrefix("The other owners of ")` | `Events/Shareholders.swift:270, 284` |

  7. Message and report rules (sources `.message` and `.report`):

     | # | Row | Rule | Engine source |
     |---|---|---|---|
     | 0 | `managerHandled` | `f.hasOptions && !open` | `Events/EventPack.swift:276` |
     | 1 | `aboutToBeSold` | `fr == "Creditors" && t.hasSuffix(" is about to be sold")` | `Simulation/FailureWarnings.swift:25` |
     | 2 | `companyBankrupt` | `(t.hasSuffix(" has gone bankrupt") && fr != "Market") \|\| (fr == "Bank" && t.hasSuffix(" was sold by creditors"))` | `Simulation/Failure.swift:69, 121, 138, 150` |
     | 3 | `rivalBust` | `fr == "Market" && (t.hasSuffix(" has gone bankrupt") \|\| t.hasSuffix(" has run out of money"))` | `Businesses/RivalGroups.swift:523`, `Businesses/Rivals.swift:627` |
     | 4 | `overdraftExceeded` | `fr == "Bank" && (t == "Overdraft limit exceeded" \|\| t == "Final warning: forced sale in 3 weeks")` | `Simulation/Failure.swift:174, 178` |
     | 5 | `loanTrouble` | `fr == "Bank" && (t.hasPrefix("Missed loan payment at ") \|\| t.hasPrefix("Loan covenant breached at ") \|\| t.hasPrefix("Bank calls the loan at "))` | `Finance/Banking.swift:317, 322, 328` |
     | 6 | `loanOnTrack` | `fr == "Bank" && t.hasPrefix("Loan back on track at ")` | `Finance/Banking.swift:345` |
     | 7 | `lendersWantCash` | `fr == "Your lenders"` | `Simulation/CreditorPressure.swift:27` |
     | 8 | `yearEndTax` | `fr == "Tax office" && (t == "Your year-end tax settlement may be more than your cash" \|\| t.hasPrefix("Tax bill of "))` | `Simulation/TaxSettlement.swift:39`, `Finance/PersonalFinance.swift:158` |
     | 9 | `accountFrozen` | `fr == "Your bank" && t.hasPrefix("Account frozen at ")` | `Businesses/FirstYear.swift:74` |
     | 10 | `payrollShort` | `t.hasPrefix("Payroll short at ")` | `Simulation/Payday.swift:141` |
     | 11 | `creditRatingCut` | `t == "Your credit rating has been cut"` | `Events/StrategicDecisions.swift:378` |
     | 12 | `marketCrashWarning` | `fr == "Your broker"` | `Investments/Markets.swift:79, 84` |
     | 13 | `investigation` | `t.hasPrefix("Investigation at ")` | `Events/Misconduct.swift:157` |
     | 14 | `scandal` | `fr == "News" && t.hasPrefix("Scandal: ")` | `Events/Misconduct.swift:194` |
     | 15 | `dataLeak` | `t.hasPrefix("Customer data has leaked from ") \|\| (fr == "News" && t.hasSuffix(" hid a data leak"))` | `Businesses/Cyber.swift:107, 269` |
     | 16 | `ransomware` | `f.ev == "p_ransomware" \|\| t.hasPrefix("Ransomware has locked the systems at ")` | `events_pack.json p_ransomware`, `Businesses/Cyber.swift:91` |
     | 17 | `fire` | `f.ev == "p_fire_small"` | `events_pack.json` |
     | 18 | `healthScare` | `f.ev == "p_covid_style"` | `events_pack.json` |
     | 19 | `premisesDamage` | `["w_cold_pipes", "w_rain_leak", "s_cold_chain"].contains(f.ev)` | `events_pack.json` |
     | 20 | `breakdown` | `["g_break", "l_break", "pr_machine", "aft_relapse"].contains(f.ev)` | `events.json`, `Events/Aftermath.swift:52` |
     | 21 | `competitionAuthority` | `["Competition authority", "Consumer authority"].contains(fr) && !f.hasOptions` | `Businesses/Rivals.swift:416, 552`, `Businesses/PriceMoves.swift:51` |
     | 22 | `antitrust` | `f.did == "t_antitrust"` | `Events/StrategicDecisionsCorporate.swift:169` |
     | 23 | `licenceReview` | `["r_licence_review", "chainlicwarn", "chainlicreview"].contains(f.ev)` | `events_pack.json`, `events.json` |
     | 24 | `dirtyTrick` | `fr == "Authorities" && (t == "Dirty trick traced" \|\| t.hasPrefix("Audit at "))` | `Simulation/GovernmentBridge.swift:228, 309` |
     | 25 | `courtLost` | `(fr == "District court" && t.hasPrefix("You lost against ")) \|\| t.hasPrefix("Lost by default: ") \|\| ((t.hasPrefix("Court ruling: ") \|\| t.hasPrefix("Lawsuit: ")) && f.tone == "bad")` | `Businesses/Lawsuits.swift:147, 164, 181` |
     | 26 | `courtWon` | `(fr == "District court" && t.hasPrefix("You won against ")) \|\| t.hasPrefix("Court ruling: ") \|\| t.hasPrefix("Lawsuit: ")` | `Businesses/Lawsuits.swift:147, 177` |
     | 27 | `lawsuit` | `t.hasPrefix("A customer is suing ") && f.hasOptions` | `Businesses/Lawsuits.swift:97` |
     | 28 | `suedByParty` | `f.did == "x_claim"` | `Events/StrategicDecisions.swift:402` |
     | 29 | `rulesFavour` | `t.hasPrefix("The rules shift a little in ")` | `Events/Misconduct.swift:202` |
     | 30 | `tradeAssociation` | `(t.hasPrefix("Warning from ") \|\| t.hasPrefix("Fine from ") \|\| t.hasPrefix("Removed from ")) && t.hasSuffix(fr)` | `Businesses/TradeAssociations.swift:293, 298, 302` |
     | 31 | `taxAudit` | `t.hasPrefix("Audit finished for ")` | `Events/SpecialEvents.swift:38, 41` |
     | 32 | `inspectionFine` | `t.hasPrefix("Inspection at ") \|\| (fr == "Lawyer for the staff" && t.hasPrefix("Wage claim against "))` | `Events/SpecialEvents.swift:58, 70`, `Simulation/Payday.swift:301` |
     | 33 | `stockLoss` | `fr == "Your insurer" && (["Fire in the stock room", "Water damage to stock", "Stock stolen"].contains(t) \|\| t.hasSuffix(" was stolen") \|\| t.hasPrefix("Damage to "))` | `Events/StockInsurance.swift:82`, `Businesses/Luxury.swift:252, 255` |
     | 34 | `stormComing` | `fr == "Weather service" && f.hasOptions` | `Businesses/WeatherEvents.swift:103` |
     | 35 | `weatherForecast` | `fr == "Weather service" \|\| fr == "Tourism board"` | `Businesses/WeatherEvents.swift:123, 144` |
     | 36 | `inflation` | `fr == "Economy" && t == "Prices are rising faster than expected"` | `Events/StrategicDecisions.swift:384` |
     | 37 | `macroShock` | `["m_recession", "m_energy_crisis", "m_trade_war", "m_stock_crash", "m_housing_slump"].contains(f.ev)` | `events_pack.json` |
     | 38 | `countryEvent` | `fr == "Economy" \|\| f.did.hasPrefix("c_") \|\| f.ev.hasPrefix("m_")` | `Events/StrategicDecisions.swift:473-494`, `events_pack.json m_*` |
     | 39 | `outvotedSold` | `fr.hasPrefix("Shareholders of ") && (t.hasPrefix("Outvoted: ") \|\| t.hasSuffix(" is sold"))` | `Events/RivalBids.swift:30`, `Events/Shareholders.swift:331` |
     | 40 | `emergencyBoard` | `fr == "Emergency board meeting" \|\| (fr.hasSuffix(" board") && f.sev >= 3 && f.tone == "bad")` | `Businesses/ManagerMeetings.swift:147`, `Events/JointVenture.swift:394` |
     | 41 | `meetingItem` | `fr.hasSuffix(" board") && t.contains(" put an item to the weekly meeting: ")` | `Events/JointVenture.swift:374` |
     | 42 | `meetingResult` | `fr.hasSuffix(" board") && !f.hasOptions` | `Events/JointVenture.swift:523, 645`, `Events/JointVentureRemote.swift:81` |
     | 43 | `shareholderQuestion` | `fr.hasPrefix("Shareholders of ") \|\| fr.hasSuffix(", shareholder")` | `Events/Shareholders.swift:113, 180, 302, 322` |
     | 44 | `partnerJoins` | `fr.hasSuffix(" partners") && t.contains(" joined ")` | `Events/JointVenture.swift:328` |
     | 45 | `partnerLeaves` | `fr.hasSuffix(" partners") && (t.contains(" sold you their shares") \|\| t.hasSuffix(" wants to sell"))` | `Events/JointVenture.swift:627, 636` |
     | 46 | `listed` | `fr == "Stock exchange" && t.hasSuffix(" is now listed")` | `Events/PublicCompany.swift:80` |
     | 47 | `quarterlyResults` | `fr == "Stock exchange" && t.hasPrefix("Quarterly results: ")` | `Events/PublicCompany.swift:127` |
     | 48 | `tenderWon` | `t.hasPrefix("Award: ")` | `Businesses/ProjectTenders.swift:232` |
     | 49 | `tenderLost` | `t.hasPrefix("Not awarded: ")` | `Businesses/ProjectTenders.swift:237` |
     | 50 | `contractRenewed` | `t.hasPrefix("Renewed: ") \|\| t.hasPrefix("Extended: ")` | `Businesses/VolumeContracts.swift:385, 394` |
     | 51 | `contractPenalty` | `t.hasPrefix("Penalty: ")` | `Businesses/VolumeContracts.swift:331` |
     | 52 | `contractLost` | `t.hasPrefix("Contract cancelled: ") \|\| t.hasPrefix("Contract ended: ") \|\| (t.hasSuffix(" has gone under") && f.companyID != 0)` | `Businesses/VolumeContracts.swift:334, 354, 359` |
     | 53 | `offerReceived` | `t.hasPrefix("Offer for ")` | `Events/CompanySale.swift:285`, `Events/CompanySalePlayers.swift:51` |
     | 54 | `bigMeetingOffer` | `t.hasPrefix("Big meeting: ")` | `Events/BigMeeting.swift:95` |
     | 55 | `stakeBought` | `t == "You bought a rival"` | `Businesses/RivalStories.swift:203` |
     | 56 | `buyerWalked` | `t == "The deal did not go through" \|\| t == "Not enough cash for the purchase"` | `Businesses/RivalStories.swift:204, 205` |
     | 57 | `fundClosed` | `t == "The fund has closed"` | `Events/PrivateEquity.swift:155` |
     | 58 | `poachAttempt` | `["t_poached", "aft_headhunt"].contains(f.ev) \|\| t.hasPrefix("A rival wants to hire ") \|\| t.hasSuffix(" wants to hire your manager")` | `events_pack.json t_poached`, `Businesses/ManagerPeople.swift:281`, `Businesses/RivalGroups.swift:376` |
     | 59 | `rivalOpens` | `t.contains(" opens next to ") \|\| t == "A cheap rival enters your market"` | `Businesses/Rivals.swift:343`, `Businesses/RivalGroups.swift:299`, `Simulation/WorldWeek.swift:125` |
     | 60 | `rivalPriceCut` | `(fr == "Market" && t.contains(" cut prices ")) \|\| t == "A rival is cutting its prices" \|\| ["d_price_war", "chainpwreply", "chainpwlong", "chainpwtruce", "aft_pwreply"].contains(f.ev)` | `Businesses/RivalGroups.swift:277`, `Businesses/RivalStories.swift:165` |
     | 61 | `rivalGroupMove` | `(fr == "Market" && t.contains(" bought your supplier ")) \|\| (f.hasOptions && t.contains(" wants to buy ") && fr.contains(", ")) \|\| t.hasPrefix("Final offer for ") \|\| t == "A rival is struggling" \|\| t.hasSuffix(" is selling, cheaply") \|\| t.contains(" now owns a stake in ")` | `Businesses/RivalGroups.swift:399, 425, 507`, `Events/GroupDeals.swift:41`, `Events/RivalBids.swift:50`, `Businesses/RivalStories.swift:183`, `Events/Shareholders.swift:322` |
     | 62 | `marketEvent` | `fr == "Market"` | `Businesses/Rivals.swift:665`, `Businesses/Marketing.swift:341`, `Businesses/MarketEvents.swift` |
     | 63 | `richList` | `fr == "News" && t == "You are on the rich list"` | `Events/RichList.swift:86` |
     | 64 | `richListTopTen` | `fr == "News" && t.hasPrefix("Top ten in ")` | `Events/RichList.swift:90` |
     | 65 | `businessAwards` | `fr == "Business awards" && f.tone == "good"` | `Events/RichList.swift:169` |
     | 66 | `top50` | `t.hasPrefix("The Top 50 of ")` | `Businesses/Stories.swift:217` |
     | 67 | `firstYear` | `fr == "Your accountant" && t.hasSuffix(" has finished its first year")` | `Businesses/FirstYear.swift:112` |
     | 68 | `annualReport` | `fr == "Annual report"` | `Simulation/AnnualReport.swift:61` |
     | 69 | `silent` | `fr == "Ambition" && t.hasSuffix(" complete")` | `Businesses/Ambitions.swift:234` (the celebration carries it) |
     | 70 | `managerResigns` | `t.contains(" has resigned from ") \|\| t.contains(" resigns from ")` | `Businesses/ManagerPeople.swift:253`, `Events/StrategicDecisions.swift:463` |
     | 71 | `appointed` | `!f.hasOptions && (t.contains(" appointed as ") \|\| (company != nil && t.hasSuffix(" takes over " + name)))` | `Businesses/HierarchyHiring.swift:197`, `Businesses/GrowthPaths.swift:153` |
     | 72 | `retirement` | `t.hasSuffix(" is retiring")` | `Businesses/Stories.swift:101` |
     | 73 | `serviceStory` | `!f.hasOptions && f.companyID != 0 && (t.contains(" years at ") \|\| t.contains(" years running "))` | `Businesses/Stories.swift:133` |
     | 74 | `supplierEnded` | `["Supplier ended the supply", "Supply ended", "Your supplier will stop supplying"].contains(t) \|\| t.hasPrefix("Supplier gone: ") \|\| t.hasPrefix("Suppliers stop delivering to ") \|\| t.hasSuffix(" ended your supply deal")` | `Businesses/ItemModels.swift:328`, `Businesses/PlayerSupply.swift:121, 230`, `Businesses/IntercompanySupply.swift:158`, `Simulation/Payday.swift:231`, `Events/SupplyNews.swift:106` |
     | 75 | `supplierChange` | `t.hasSuffix(" raised its prices") \|\| t.hasSuffix(" ran out of capacity") \|\| t == "A delivery arrived short" \|\| t == "Your supplier has gone quiet" \|\| t.contains(" could not deliver to ")` | `Events/SupplyNews.swift:100-104`, `Businesses/PlayerSupply.swift:142, 256`, `Businesses/IntercompanySupply.swift:204` |
     | 76 | `deliveryTrouble` | `fr == "Deliveries"` | `Events/Shipments.swift:43` |
     | 77a | `decisionFiller` | `f.hasOptions && open && f.filler` | `Events/DailyBeat.swift:73` |
     | 77b | `decisionMisconduct` | `f.hasOptions && open && ["m_tax", "m_quality", "m_bank", "m_bribe"].contains(f.did)` | `Events/Misconduct.swift:220, 248, 279, 314` |
     | 77c | `decisionFollowUp` | `f.hasOptions && open && f.ev.hasPrefix("aft_")` | `Events/Aftermath.swift:8, 115` |
     | 77d | `decisionStrategic` | `f.hasOptions && open && !f.did.isEmpty` | `Events/StrategicDecisions.swift:707` |
     | 77e | `decisionPack` | `f.hasOptions && open && f.pack` | `Events/EventPack.swift:289` |
     | 77f | `decisionCompany` | `f.hasOptions && open` | every other open question |
     | 78 | `goodAutoEvent` | `company != nil && fr == name && !f.hasOptions && f.tone == "good"` | `Events/EventEngine.swift:194`, `Events/EventPack.swift:264` |
     | 79 | `badAutoEvent` | `company != nil && fr == name && !f.hasOptions && f.tone == "bad"` | same |
     | 80 | `otherNews` | anything else | |

     Rule 0 runs before rule 1. Rules 16 to 19, 22, 23 and 28 also match open questions on purpose: those decisions are asked inside an alarm, not on a decision card. Rules 38, 43, 58, 60, 61 and 72 also match open questions: 5-15 draws any open question whose row is a toast or a card as a decision card that keeps the row's lead and cue, so no question is ever shown without its answers.
  8. `EventRowsTests.swift` (NEW): `static let fixtures: [(EventRow, EventFacts)]`, one per row that is not app-sourced, excluding `otherNews` and `silent`, each built with the memberwise initialiser and the literal title written at the engine line in the tables (a comment on each fixture names that file and line). Tests:
     - `testEveryFixtureMatchesItsRow` on `GameEngine.showcase(days: 45)`; for N4 and rules 71, 78, 79 set `companyID` to the first company's id and use its `name` in the text.
     - `testEveryEngineRowHasAFixture`: `Set(EventRow.allCases.filter { !$0.isAppSourced && $0 != .otherNews && $0 != .silent })` equals the set of fixture rows.
     - `testManagerAnsweredIsNotAnAlarm`: `ev: "p_fire_small"`, `hasOptions: true`, `status: "done"` gives `.managerHandled`.
     - `testRivalBankruptcyIsNotYours`: `from: "Market"`, title "Northline has gone bankrupt" gives `.rivalBust`; `from: "Albion Ltd"` with the same title gives `.companyBankrupt`.
     - `testUnknownNoteIsSilentAndUnknownMessageIsNews`.
     - `testCelebrations`: one `Celebration` per producer (`Simulation/PlayerLevel.swift:56`, `Simulation/Milestones.swift:33, 44`, `Simulation/Career.swift:200, 207`, `Simulation/PlayerGoals.swift:259`, `Events/Trophies.swift:173`, `Businesses/Ambitions.swift:219, 232`) maps to its row.
     - `testRealDaysAllClassify`: 21 × `e.nextDay()`, `e.takeJournal()` after each; every entry classifies without a crash and the set of rows contains `.goodAutoEvent` or `.badAutoEvent`.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: parse the body to classify (titles, senders, ids and flags only); match English words the engine does not write verbatim; reorder rules without rerunning the tests (rule 0, rules 2 and 3, rules 25 and 26 overlap on purpose); return an app-sourced row from `row(_:state:)`.
- Bugs to fix in passing: `Events/DailyBeat.swift:73` writes `filler` and nothing reads it (rule 77a); `GameCore/Notices.swift:59-60` drops "Milestone: ..." from Ambition while `Businesses/Ambitions.swift:234` still writes a "... complete" mail for the same fact (rule 69 makes it `silent`).
- Proof: `swift test --filter EventRowsTests` passes on Linux; the commit body states the fixture count (equal to the number of rows in the two tables minus `silent` and `otherNews`, counting N9/55, N10/56, N12/26 and N13/43 once each).
- Size: L

---

### 5-B. The event core: catalogue, kit and the full queue

- Goal: one place decides what the player sees for each event and when, so two things never fight for the screen and nothing waiting plays unseen.
- Files:
  - Create: `Design/Events/MBEventCatalog.swift`, `Design/Events/MBEventKit.swift`
  - Change: `Design/Events/MBEvent.swift`, `Design/Events/MBEventCenter.swift` (both from 4-C), `native/App/LedgerTests/EventCenterTests.swift` (4-C; append tests), `Design/Icons/MBIcon.swift` (stage 1; two cases)
  - Delete: none
- Build:
  1. Requires 5-A2. `MBEvent.swift` (4-C) keeps every field and initialiser 4-C made. Change and add, all `Equatable, Sendable`:
     - Every stored property of `MBEvent` after `text` gets a default value when 4-C left none (`amount: Double? = nil`, `currencyCode: String? = nil`, `companyID: Int? = nil`, `face: MBArtKey? = nil`, `crest: MBArtKey? = nil`, `layout: MBMomentLayout? = nil`, `seal: String? = nil`, `painting: String? = nil`, `feel: MBFeel? = nil`, `sound: MBSoundCue? = nil`, `link: NavRoute? = nil`, `choices: [MBEventChoice] = []`, `messageID: Int? = nil`, `tone: Tone = .neutral`, `isLarge: Bool = false`), so every `MBEvent(id:level:family:title:text:...)` call in stages 4, 6, 7 and 8 compiles.
     - `layout` changes type from `String?` to `MBMomentLayout?`. Declare `enum MBMomentLayout: String, Equatable, Sendable { case contract, tender, sale, listing, exit, trophy, threshold, rank }` in this file (DESIGN.md 6.9 table).
     - New stored properties appended after `isLarge`, each defaulted: `row: EventRow? = nil`; `action: MBEventAction? = nil` (what a tap does when `link` cannot say it); `lead: MBEventLead? = nil` (nil draws 4-C's leading rule); `goldEdge: Bool = false` (edge `MB.brassEdge`; 4-C's `isLarge` rule still applies); `caption: String? = nil` (a small line above the title, "Follow-up"); `moment: MBMomentContent? = nil`; `alarm: MBAlarmContent? = nil`; `team: MBTeamStrip? = nil`; `pill: MBEventPill? = nil`; `size: MBMoneySize? = nil`; `arrivedDay: Int = 0` (week × 7 + day); `persists: Bool = false` (an alarm stored across launches, step 5); `cueTwice: Bool = false` (the toast plays its cue twice 0.5 s apart: cash turning red).
     - A painting is drawn as the 2 : 1 picture band on a card and behind the card on a moment or an alarm (DESIGN.md 10.3, last paragraph). There is no separate field for the use.
     - `enum MBEventAction: Equatable, Sendable { case answer(messageID: Int, option: Int), route(NavRoute), company(Int, CompanySection?), groupEntity(companyID: Int, section: String), bank(BankTab), message(Int), app(PhoneApp), unlock(UnlockPrompt), dismiss }`.
     - `struct MBEventChoice` (4-C: `title`, `amount`) gains `var id: Int = 0`, `var style: Style = .secondary`, `var action: MBEventAction = .dismiss`, `enum Style: Equatable, Sendable { case primary, secondary, hold }`.
     - `enum MBEventLead: Equatable, Sendable { case glyph(MBIcon), portrait(MBArtKey?, size: MBPortrait.Size, leaving: Bool), portraitWithCrest(MBArtKey?, crest: MBArtKey?), crest(MBArtKey?, greyed: Bool), crestPair(MBArtKey?, MBArtKey?), picture(MBArtKey?) }`. A nil key draws the family glyph in a well (the art is missing).
     - `enum MBMomentFigure: Equatable, Sendable { case money(Double, currencyCode: String), rank(Int), count(Int, unit: String), level(Int), none }`.
     - `struct MBMomentContent: Equatable, Sendable`: `tag: String` ("New contract · 2 Feb 2027"), `headline: String`, `leftName: String`, `leftRole: String`, `rightName: String?`, `rightRole: String?`, `rightIcon: MBIcon?` (a glyph in the right well instead of a crest: `.exchange` for a listing), `centerArt: MBArtKey?`, `centerText: String?`, `figureLabel: String`, `figure: MBMomentFigure`, `perLine: String?`, `wellLeft: String`, `wellRight: String`, `term: Term?` (`struct Term: Equatable, Sendable { var done: Int; var total: Int }`), `copy: String`, `bold: [String]`, `landFeel: MBFeel = .sealThud`, `landSounds: [MBSoundCue] = [.stamp]`, `pages: [MBMomentContent] = []`, `closingList: [String] = []`; every other field also has a default (`""`, `nil`, or `.none` for `figure`). `static func plain(_ e: MBEvent, date: String) -> MBMomentContent` builds one from a plain event (the posts of stages 6, 7, 8 carry no `moment`): tag `(e.seal ?? e.title) + " · " + date`, headline `e.title`, leftName "You", leftRole "", rightName nil, figureLabel by layout from the DESIGN.md 6.9 table ("Contract value", "Award value", "Sale price", "Value at listing", "Your stake pays", "Reward", "Net worth", "Level reached"), figure `.money(amount, currencyCode)` when `amount` and `currencyCode` are set else `.none`, wellLeft and wellRight "", copy `e.text`, bold [].
     - `struct MBAlarmContent: Equatable, Sendable`: `glyph: MBIcon`, `costLabel: String = "What it costs"`, `cost: Double?`, `costSuffix: String?` (" a day" for a strike), `paragraph: String`, `ring: Ring?` (`struct Ring: Equatable, Sendable { var fraction: Double; var label: String }`), `portraits: [MBArtKey]`, `tally: Tally?` (`struct Tally: Equatable, Sendable { var yes: Double; var no: Double }`), `seal: String?` (Bankrupt, Seized, Sold), `picture: MBArtKey?`.
     - `struct MBTeamStrip: Equatable, Sendable { var faces: [MBArtKey?]; var countBefore: Int; var countAfter: Int; var wageBefore: Double; var wageAfter: Double; var currencyCode: String }`.
     - `struct MBEventPill: Equatable, Sendable { var text: String; var up: Bool? }` (nil `up` is flat).
     - `enum MBCashStage: Int, Equatable, Sendable { case ok, low, critical }`.
     - `enum MBGridEffect: Equatable, Sendable { case alarmStrike(companyID: Int?, started: Date), powerDown(started: Date) }`.
  2. `MBIcon.swift` (stage 1): add `case exchange` (symbol `building.columns`, the exchange glyph DESIGN.md 6.9 and 10.4 name without a case) and `case unlock` (symbol `lock.open`, the unlocked-feature card), each with its `symbol`; skip a case that already exists.
  3. `MBEventCatalog.swift` (NEW): `struct MBEventSpec: Equatable { var level: MBEventLevel; var family: MBEventFamily; var drawn: Drawn; var feel: MBFeel?; var sound: MBSoundCue?; var painting: String?; var sizedMoney: Bool; var layout: MBMomentLayout?; var seal: String?; var glyph: MBIcon? }` with `enum Drawn { case toast, eventCard, decisionCard, moment, alarm, inPlace, sheet, none }`, and `enum MBEventCatalog { static func spec(_ row: EventRow) -> MBEventSpec }`: one `case` per `EventRow`, transcribed from DESIGN.md 10.4 (Level, Family, Component as `drawn`, Haptic as `feel`, Sound as `sound`, Painting; "(size)" sets `sizedMoney: true` with `feel`/`sound` left nil, filled by `MBEventKit.withSize`; a row with two cues keeps the first here and the second in `MBMomentContent.landFeel`/`landSounds`). Rows not in 10.4:
     - `managerHandled`: toast, `.decision`, `.toast`, no feel, sound `.toast`.
     - `playerNotice`, `otherNews`, `moreUpdates`: toast, `.decision`, `.toast`, no feel, sound `.toast` (a bad or warn tone plays `refuse`/`refuse`, 4-C's rule in `MBToast`).
     - `lockedNotice`: toast, `.decision`, `.toast`, no feel, no sound (the locked control already played `refuse`).
     - `returnRecap`: card, `.decision`, `.eventCard`, `.cardLand`, `.toast`, glyph `.calendar`.
     - `silent`, `daySales`: toast, `.moneyIn`, `.none`, no cues.
     - `alsoToday`: moment, `.reward`, `.moment`, `.momentRise`, `.momentRise`, no painting.
     - `bigWeatherWarning`: as 10.4 "Big weather warning".
     - `weeklyRecord`, `seasonClaimed`, `boxOpened`, `purchasePaid`, `orderFilled`: `drawn: .inPlace`; the center never shows them (their stages draw them); they exist for the gallery.
     - `saveError`: toast, `.decision`, `.sheet`, `.refuse`, `.refuse`.
     Also `static let paintingIDs: [String]` (the 30 ids of DESIGN.md 11.3, in that order) and `static func paintingExists(_ id: String) -> Bool`, answered from a `static let present: Set<String>` built once from `FileManager.default.fileExists(atPath: (Bundle.main.resourcePath ?? "") + "/Content/art/" + id + ".heic")` for each id.
  4. `MBEventKit.swift` (NEW), `@MainActor enum MBEventKit`, plus the two value types every builder takes:
     - `enum MBEventSource { case message(Message), journal(JournalEntry), celebration(Celebration), unlock(UnlockPrompt), payment(amount: Double, from: String, companyID: Int), cash(MBCashStage), weather(WeatherEvents.BigWarning), answer(Message, label: String, answer: DecisionAnswer, newContractIDs: [Int]), notice(title: String, text: String, tone: String, link: NavRoute?), locked(title: String, text: String), luxury(name: String, price: String, itemID: String?), recap(title: String, lines: [String]) }` (not stored in `MBEvent`).
     - `enum MBEventPhase { case day, action, restore }` and `struct MBEventContext { let engine: GameEngine; let phase: MBEventPhase; let netWorthBefore: Double; var absoluteDay: Int { engine.state.week * 7 + engine.state.day } }`.
     - `struct MBEventSample { let row: EventRow; let name: String; let make: @MainActor () -> MBEvent }` (`name` is the gallery suffix, normally `row.rawValue`; a second sample of a row adds a word: `decisionAnswered.bad`).
     - `static func base(_ row: EventRow, id: String, _ ctx: MBEventContext) -> MBEvent`: `MBEvent(id: id, level: spec.level, family: spec.family, title: "", text: "")` with `row`, `feel`, `sound`, `painting` (nil when `!MBEventCatalog.paintingExists`), `layout`, `seal`, `lead = .glyph(spec.glyph ?? spec.family.glyph)`, `arrivedDay = ctx.absoluteDay`.
     - `static func withSize(_ e: inout MBEvent, change: Double, netWorth: Double)`: `e.size = MBMoneySize.of(change: change, netWorthBefore: netWorth)`; when the row's spec has `sizedMoney`: `feel = .moneyIn(size)` or `.moneyOut(size)` by the sign, `sound = .coinIn(size)` or `.coinOut(size)`; both nil when `size == nil` (DESIGN.md 8.3).
     - `static func amount(in text: String, currency: Currency) -> Double?`: `let sy = currency.country.currencySymbol`; the symbol stands behind the number when `Currency.display` puts it there (`sy.count == 3 && sy.allSatisfy { $0.isUppercase && $0.isASCII } || sy == "kr" || sy == "zł"`); pattern `NSRegularExpression.escapedPattern(for: sy) + "([0-9][0-9,\u{00A0}.]*)"` in front, or `"([0-9][0-9,\u{00A0}.]*) " + escaped(sy)` behind; take the first match; strip `,` and U+00A0; `Double(digits)`; the result is in display units, so divide by `currency.rate` to get home units when the caller wants home units (every builder here shows the figure in the same currency, so it keeps display units and passes that currency's code); U+2212 directly before the match makes it negative. Nil when nothing matches.
     - `static func currency(_ ctx: MBEventContext, companyID: Int) -> Currency`: `ctx.engine.state.company(companyID).map { ctx.engine.currency(for: $0) } ?? ctx.engine.homeCurrency`.
     - `static func code(_ c: Currency) -> String`: `c.country.currencyCode`.
     - `static func companyCrest(_ ctx: MBEventContext, _ companyID: Int) -> MBArtKey?`: `let id = ctx.engine.companyLogoID(companyID: companyID)`; `id.isEmpty ? nil : .cell(sheet: "logos", cell: id)` (the same key 4-H's company card uses).
     - `static func rivalCrest(_ name: String) -> MBArtKey?`: `ArtLibrary.logoKey(for: name).map { MBArtKey.cell(sheet: "logos", cell: $0) }`.
     - `static func face(of m: Message, _ ctx: MBEventContext) -> MBArtKey?`: `m.inboxFace(ctx.engine).map { .face($0) }` (`Features/Inbox/InboxMailRow.swift:152`).
     - `static func face(named: String, companyID: Int, _ ctx: MBEventContext) -> MBArtKey?`: the `faceKey` of the first `Person` in `ctx.engine.state.people.values` whose `name == named` and `employerID == companyID`, else the first with that name; mapped to `.face`.
     - `static func staffFaces(_ ctx: MBEventContext, companyID: Int, limit: Int) -> [MBArtKey?]`: manager first (`co.managerID`), then `co.staff` in array order, each `ctx.engine.state.people[id]?.faceKey.map { .face($0) }`, first `limit`.
     - `static func picture(_ ctx: MBEventContext, companyID: Int) -> MBArtKey?`: `.cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: ctx.engine.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id))` (4-H's company card picture).
     - `static func tag(_ word: String, _ ctx: MBEventContext) -> String`: `word + " · " + GameCalendar.dateString(week: ctx.engine.state.week, dayOffset: ctx.engine.state.day)`.
     - `static func message(_ id: Int, _ ctx: MBEventContext) -> Message?`: `ctx.engine.state.inbox.first { $0.id == id }`.
     - `static func firstSentence(_ s: String) -> String`: up to and including the first ". " (or the whole string).
     - `static func choices(of m: Message, _ ctx: MBEventContext) -> [MBEventChoice]`: for each index `i` of `m.options`: title `ctx.engine.displayText(m.options[i]["l"].string, companyID: m.companyID)`; `let need = DecisionConfirm.confirmation(for: m, option: i)`; `amount = need.irreversible ? nil : need.amount`; `style = need.irreversible ? .hold : (i == m.options.count - 1 && m.tone == "bad" && need.amount == nil ? .primary : .secondary)`; `action = .answer(messageID: m.id, option: i)`; `id = i`.
     - `static func stableID(_ text: String) -> String`: FNV-1a 64-bit of the UTF-8 bytes, as 16 lowercase hex digits (never `hashValue`, which changes per launch).
  5. `MBEventCenter.swift` (4-C) keeps 4-C's API and behaviour for toasts and cards. Change and add:
     - State: `private(set) var stage: MBEvent?`; `private(set) var waitingAlarms: [MBEvent] = []`; `private(set) var waitingMoments: [MBEvent] = []` (4-C's `waiting` now holds toasts only: `.moment` goes to `waitingMoments`, `.alarm` to `waitingAlarms`); `private var tasks: Set<String> = []`; `private var recentIDs: [String: Date] = [:]`; `private(set) var gridEffect: MBGridEffect?`; `private(set) var cashStage: MBCashStage = .ok`; `private(set) var gameOverStarted: Date?`; `private(set) var homeBadge: Int = 0`; `var onHome: Bool = true { didSet { if onHome { homeBadge = 0 } } }`; `@ObservationIgnored var heroFrame: CGRect = .zero` (the net worth card's global frame, written by 5-K's change to `HomeCards.swift`). `@ObservationIgnored private(set) var postedAt: [String: Date] = [:]` (when each card was posted or released; 5-D reads it; entries older than 10 s are dropped on each post). In 4-C's `releaseCards()` set `postedAt[card.id] = Date()` for each released card.
     - `var taskOpen: Bool { !tasks.isEmpty }`; `var alarmPending: Bool { stage?.level == .alarm || !waitingAlarms.isEmpty }`.
     - `func beginTask(_ id: String)` inserts and `func endTask(_ id: String)` removes, then `pump()`. Ids used: `"sheet"` (5-W), `"founding"` (stage 6), `"box"` (stage 9).
     - `post(_ e:)`, in front of 4-C's body: (a) `if gameOverStarted != nil && e.row != .gameOver { return }`; (b) id rule: `if let t = recentIDs[e.id], Date().timeIntervalSince(t) < 10 { return }`; `recentIDs[e.id] = Date()` (drop entries older than 10 s on each post); (c) `.moment`: when `isHolding` or not, append to `waitingMoments` and stable-sort by `momentGroup(e.row)` (group 0: `firstCompanyFounded`, `laterCompanyFounded`, `companySold`, `listed`, `startupExit`, `contractSigned`, `tenderWon`, `stakeBought`, `loanApproved`, `luxuryAcquired`, `startupFounded`, and any moment with `row == nil`; group 1: `netWorthThreshold`, `trophy`, `richList`, `richListTopTen`, `businessAwards`, `firstYear`; group 2: `levelUp`, `newRank`; group 3: `alsoToday`), then `pump()`, return; (d) `.alarm`: append to `waitingAlarms`; when `e.persists` call `storeAlarm(e)`; `pump()`; return; (e) `.card` while not holding: after 4-C inserts it, record `postedAt[e.id] = Date()` (5-D step 9 reads it); when `onHome`, play `MBHaptics.play(e.feel ?? .cardLand)` and `MBSound.play(e.sound ?? .toast)` unless the card plays its own cue later (family `.personJoins` with `team != nil`, or a `.portrait` lead with `leaving == true`); when not `onHome`, `homeBadge += 1`; (f) a `.toast` is shown only when `stage == nil` as well as 4-C's conditions (add `stage == nil` to 4-C's show test).
     - `private func pump()`, in this order, stopping after the first change of `stage`: return when `isHolding` or `gameOverStarted != nil` (game over plays through `beginGameOver`); when `stage == nil`, `let a = waitingAlarms.first` and (`!taskOpen` or `a.row == .gameOver`): remove it, `toasts = []` (they leave with `toastOut`), `gridEffect = .alarmStrike(companyID: a.companyID, started: .now)`, `stage = a`; else when `stage == nil`, `waitingAlarms.isEmpty`, `!taskOpen`, `!coveredByStage`, `let m = waitingMoments.first`: remove it, `stage = m`; finally, when `stage == nil`, show waiting toasts by 4-C's rule.
     - `endHold()` (4-C): before 4-C's body, when `waitingMoments.count > 3`: keep the first 2, and replace the rest with `MBEvent(id: "also-" + UUID().uuidString, level: .moment, family: .reward, title: "Also today", text: "")` with `row = .alsoToday`, `feel = .momentRise`, `sound = .momentRise`, `moment = MBMomentContent(headline: "Also today", figure: .none, closingList: <each folded event's title>)`; after 4-C's body call `pump()`. `setCovered(_:)` (4-C) calls `pump()` after it changes.
     - `func resolve(_ id: String)`: when `stage?.id == id`: when it `persists`, `removeStoredAlarm(id)`; `stage = nil`; `gridEffect = nil`; `pump()`.
     - `func setCashStage(_ s: MBCashStage)`: stores it.
     - `func beginGameOver()`: `toasts = []`; clear 4-C's waiting toasts, `heldToasts`, `heldCards`, `cards`; `waitingAlarms = []`; `waitingMoments = []`; `stage = nil`; `tasks = []`; `gameOverStarted = .now`; `gridEffect = .powerDown(started: .now)`.
     - `func resetAll()`: every property above and 4-C's back to its initial value (called by 5-W on quit and new game).
     - Persisted alarms: `private func storeAlarm(_ e: MBEvent)`, `func storedAlarms() -> [StoredAlarm]`, `private func removeStoredAlarm(_ id: String)` with `struct StoredAlarm: Codable, Equatable { var id: String; var row: String; var title: String; var text: String; var amount: Double?; var companyID: Int?; var week: Int }`, kept as a JSON array in `UserDefaults` under `"ledger.alarms." + saveKey`; `var saveKey: String = ""` is set by 5-W to `GameStore.saveID(state)` when a game loads. Only `persists` events are stored (the note-based alarms `strike` and `stormDamage`); message alarms come back from the inbox (5-W step 1, `restoreEvents`).
  6. `EventCenterTests.swift` (4-C): append, each on a fresh `MBEventCenter()` with events from a local `func ev(_ row: EventRow?, _ level: MBEventLevel, _ id: String) -> MBEvent`: `testAlarmDropsToastsAndTakesStage`; `testAlarmWaitsForTask` (`beginTask("sheet")`, post an alarm: `stage == nil`; `endTask("sheet")`: `stage` is it); `testGameOverAlarmIgnoresTask`; `testMomentWaitsForCover` (`setCovered(true)`: no stage; `setCovered(false)`: the moment); `testMomentDoesNotReplaceMoment`; `testAlarmWaitsBehindMomentOnStage`; `testMomentGroupsOrder` (a `levelUp` posted before a `companySold` plays second); `testHoldFoldsMomentsIntoAlsoToday` (hold, five moments, `endHold()`: `stage` is the first, `waitingMoments` has two, the second of which is `.alsoToday` with three titles); `testSameIDWithinTenSecondsIsIgnored`; `testGameOverClearsAndBlocks`; `testCardOffHomeRaisesBadge`; `testPersistedAlarmSurvivesNewCenter` (`saveKey = "t"`, post a `persists` alarm, a second center with `saveKey = "t"` lists it; `resolve` removes it).
- Beats: none (the containers own them).
- Reduce Motion: not applicable.
- Do not: play a cue for a waiting moment, alarm or toast; let a toast appear while `stage` is set; interrupt a moment on the stage with an alarm; store closures in `MBEvent`; read `GameStore` from the center (the store pushes into it); use `Timer` or `Task.sleep` in the center.
- Bugs to fix in passing: `Design/PopupQueue.swift:3-17` ranks a routine decision above the alarm about the company being sold (the order is now DESIGN.md 10.2); `Core/GameStore.swift:129` (30 Nov) `redAlerts` lives in memory only, so a quit loses the alarm (step 5 and 5-W step 6 keep every alarm across launches).
- Proof: `EventCenterTests` pass in the CI unit-test job (stage 0 runs `LedgerTests`); the run id goes into `native/design/polish/proof/stage-5/runs.txt`.
- Size: L

---

### 5-C. The toast: the amount large, faces and crests, and the second cash beat

- Goal: a money toast shows the amount large, a people toast shows the face, and every tap on a toast goes where the event is about.
- Files:
  - Create: none
  - Change: `Design/Events/MBToast.swift` (4-C)
  - Delete: none
- Build:
  1. Requires 5-B. Keep 4-C's capsule, host, lifetime (`toastDuration`), entrance, exit, accessibility and default feedback.
  2. Money form (decision 5.2, "the amount appears large"): when `event.amount != nil` and `event.family` is `.moneyIn`, `.moneyOut` or `.reward`, min height 56 and the amount as `MBMoney(amount:currency:role: .cardFigure, kind: .change)` at the trailing end, text one line. Other toasts with an amount keep 4-C's `smallFigure`.
  3. Leading mark order: `event.face` (`MBPortrait(face:mood:nil,size: .xs)`), else `event.crest` (`MBCrestWell(art:size: .s44)` with `.scaleEffect(28.0 / 44.0)` inside a 28 × 28 frame), else the tone dot (4-C).
  4. Cue: in `onAppear`, `event.feel`/`event.sound` when set, else 4-C's tone rule; when `event.cueTwice`, `Task { await Motion.sleep(0.5); MBHaptics.play(feel) }` once more (haptic only; DESIGN.md 8.2 `.cashLow`).
  5. UI tests: `.accessibilityIdentifier("event-toast")` on the capsule, and `accessibilityHidden(!TestHooks.shared.urlsAllowed)` in place of 4-C's `accessibilityHidden(true)` (the toast stays hidden from VoiceOver for players and is found by UI tests in the showcase).
  6. Tap: `if let a = event.action { store.perform(a) } else if let l = event.link { store.push(l) }`; then dismiss (`GameStore.perform(_:)` is added by 5-W; until 5-W lands, keep 4-C's `store.push` line and add the `action` branch with 5-W).
- Beats (one money toast):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `toastIn` (offset y -24 to 0, scale 0.96 to 1, `MBMotion.enter`); amount in `cardFigure` | the row's feel (`moneyIn(size)`, `moneyOut(size)`, `rewardRise`, `cashLow`, `outcomeGood`; none for routine) | the row's sound (`coinIn(size)`, `coinOut(size)`, `reward`, `cashLow`, `outcomeGood`, `toast`) |
  | 500 | (`cueTwice` only) the haptic again | `cashLow` | none |
  | 2,000 to 4,000 | `toastOut` (offset to -16, fade, `MBMotion.exit`) | none | none |

- Reduce Motion: 4-C's (0.15 s fades); cues unchanged.
- Do not: block touches outside the capsule; add a close button; draw a heading ("Done", "Problem"); play a cue from `post`.
- Bugs to fix in passing: `Features/Root/GamePopups.swift:143-150` (30 Nov) the plain `NoticePopup`, a blocking card with a "Done" button for a glance (removed in 5-X; this toast replaces it).
- Proof: clip `testS5_C_Toasts` (5-Q): `ev.goodAutoEvent`, then `ev.serviceStory`, then `ev.supplierChange` 0.3 s apart: the strip shows a 56 pt pill with "+£3,200" in `cardFigure`, a pill led by a 28 pt face, and the third pill only after the first has left.
- Size: S

---

### 5-D. The event card: leads, bands, seals, pills and the team strip

- Goal: a notable event takes a card in the Home grid in its family's look: a face, a crest pair, the broken object or a glyph, with a picture band for the big ones.
- Files:
  - Create: none
  - Change: `Design/Events/MBEventCard.swift` (4-C)
  - Delete: none
- Build:
  1. Requires 5-B. Keep 4-C's card, accent line, swipe dismiss, accessibility.
  2. Lead (left, top-aligned) by `event.lead` when set (else 4-C's rule):
     - `.glyph(icon)`: 44 pt `mbWell` circle, `MBIconView(icon)` 20 pt in `event.family.tone`.
     - `.portrait(face, size, leaving)`: `MBPortrait(face: face, mood: nil, size: size)` with its leaving state when `leaving` (saturation 0, opacity 0.5, 4-B).
     - `.portraitWithCrest(face, crest)`: `MBPortrait(size: .l)` with `MBCrestWell(art: crest, size: .s44)` overlapping its top-right by 14 pt.
     - `.crest(art, greyed)`: `MBCrestWell(art:size: .s44)`; greyed: `.saturation(0)`, opacity 0.6.
     - `.crestPair(a, b)`: two `.s44` wells, the second overlapping the first by 12 pt.
     - `.picture(art)`: `MBArt(art)` 56 × 56 clipped to `MB.Radius.slot`; nil art draws the family glyph well.
     Min height 120 when the lead is a `.l` portrait, else 84.
  3. Edge: `MB.brassEdge` when `event.goldEdge` or 4-C's `isLarge` rule.
  4. Picture band: when `event.painting != nil`, an `MBPictureBand` of `MBArt(.painting(painting))` cropped 2 : 1, height 84, above the content.
  5. Extras, each only when present, under the sentence:
     - `caption` in `micro` `MB.inkFaint` above the title.
     - `pill` (when `amount == nil`): `MBPill(text: pill.text, direction: pill.up == true ? .up : pill.up == false ? .down : .flat)` at the trailing end.
     - `seal`: `MBSeal(text: seal)` at the top-right, entering with `sealLand` 0.35 s after the card, its own cue muted (the card's row already played one).
     - `choices` (at most 2, only `.route`, `.company`, `.app`, `.bank`, `.groupEntity`, `.unlock` actions; an event card never answers a question): one `MBChip` each; tap runs `store.perform(choice.action)`.
     - `team`: one row: up to 5 `MBPortrait(size: .xs)` of `team.faces` overlapping by 8 pt; "Team" `micro` `MB.inkFaint` with the count as `Text("\(count)")` in `rowFigure` with `.contentTransition(.numericText(value:))` going from `countBefore` to `countAfter` 0.87 s after the card appears (5-3 and 5-4 beats); "Wages a month" `micro` with `MBRollingFigure(value:currency:role: .rowFigure, kind: .cost, feedback: false)` from `wageBefore` to `wageAfter` at the same time.
  6. Tap: `event.action` through `store.perform`, else `event.link` through `store.push`; `MBPressStyle`.
  7. Identifier: `.accessibilityIdentifier("event-card")` on the card (UI tests find it, 5-X).
  8. `static func ==` compares `event` only.
  9. Arrival motion. "Inserted while visible" means the card's `onAppear` runs less than 1.0 s after `MBEventCenter` posted it (compare `Date()` with `center.postedAt[event.id]`, declared by 5-B; `releaseCards()` at dawn also stamps the cards it releases); a card that scrolls into view later draws its final state. In that case only, by lead and family:
     - `.portrait(_, _, leaving: true)`: in colour at 0; at 300 ms saturation 1 to 0 and opacity 1 to 0.5 over 0.6 s `easeInOut`, with the card's cue (`personLeave`) at 300 ms; at 600 ms offset x 0 to −12 on `MBMotion.enter`, the team count rolling down.
     - `team != nil` with family `.personJoins`: at 350 ms the portrait's `isNew` ring flash; at 450 ms a 28 pt copy of the face (`MBPortrait(size: .xs)`) travels from the lead's centre to the trailing end of the team strip on `MBMotion.zoom` (0.42 s) while the strip's last face moves 8 pt aside on `MBMotion.enter`; at 870 ms the copy is replaced by the strip's new face, count and wage roll, and the card's cue (`personJoin`) plays.
     - `.crest(_, greyed: true)`: in colour at 0; at 200 ms saturation to 0 and opacity to 0.6 over 0.4 s while it moves 6 pt down.
     - `.crestPair` with family `.rival`: the first (rival) crest enters at 150 ms from offset x +24 on `MBMotion.enter`.
     - `.picture`: `shake` once at 100 ms.
     - family `.law` with a `.glyph` lead: the well's offset y runs 0, 2, 0 at 0 ms and again at 180 ms (`keyframeAnimator`).
     - family `.weather` with a band: the band's brightness runs from −0.2 to 0 over 0.5 s `easeOut` from 0 ms.
     `MBEventCenter.post` (5-B step 5, item e) does not play the insertion cue for the first two cases; the card plays it at the time given, and only when `center.isHolding` is false (cards released at dawn stay silent: the turn's cue covers them).
- Beats (inserted while Home is visible):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn` (opacity, offset y 24 to 0, scale 0.96 to 1, `MBMotion.enter`); neighbours move by matched geometry | the row's feel (`cardLand` default; `bigPayment`, `gavel`, `crack`, `dealLost`, `personJoin` at 870 instead, `personLeave`, `rumble`, `rewardRise`, `stamp`, `outcomeGood`, `outcomeBad`) | the row's sound |
  | 120 | gold edge only: `edgeFlash` in `MB.brassHi` (`flashIn`, hold 0.2 s, `flashOut`) | none | none |
  | 350 | a seal lands (`sealLand`, muted) | none | none |

- Reduce Motion: `cardIn` is a 0.15 s fade; the edge flash stays (a colour flash); the seal fades in; the team count and wage cross-fade.
- Do not: put an answer chip on an event card; add a close button; make the card taller than its content; use `GeometryReader` inside the card.
- Bugs to fix in passing: `Core/GameStore+Popups.swift:72` (30 Nov) a non-bad alert from the Tax office or Your broker was drawn as an amber warning triangle; rows now take their family tone.
- Proof: still `S5-cards` (5-Q, `ev.bigPayment`, `ev.inspectionFine`, `ev.rivalOpens`, `ev.managerResigns` on the showcase Home): four cards: one gold-edged (with the windfall band once the painting exists), one with a greyed portrait, one with two crests, one with the levy band.
- Size: M

---

### 5-E. The moment

- Goal: a milestone rises as the black-glass card edged in glowing gold over the dimmed game, crests joined by a gold thread, a seal landing with a thud and the figure rolling to rest.
- Files:
  - Create: `Design/Events/MBMoment.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `MBMoment.swift` holds `struct MBMomentStage: View` (reads `center.stage` when its level is `.moment`; draws nothing otherwise), `struct MBMomentCard: View` and the `momentRise` sequence as `struct MBMomentRise` (a `@State` phase value driven by `withAnimation` completions and `keyframeAnimator`; waits between beats use `Motion.sleep`, which the slow switch stretches; no `Task.sleep` drives a visible value, DESIGN.md 7.10 rule 7). The content is `event.moment ?? MBMomentContent.plain(event, date: dateText)` where `dateText = store.engine.map { GameCalendar.dateString(week: $0.state.week) } ?? ""`, read once in `onAppear`.
  2. Stage layers, bottom to top, exactly DESIGN.md 6.9: `MB.groundDeep`; the painting when `event.painting != nil` (`MBArt(.painting(id))`, aspect fill, top-aligned, opacity 0.55, masked clear from 55% to 85% of the height); centre bloom; top and bottom glows; `MBRays`; three rings (radius 214, 268 dashed, 330); `MBGoldDust` far; `MBTag(text: content.tag)` at y = 78; `content.headline` in `momentTitle` at y = 113 (gradient #FFFDF7 to #EBDCBC, shadow `MB.brassHi` @28% radius 9); the card; `MBGoldDust` front; the copy (`body` weight 500 `MB.inkSoft`, each `content.bold` run in `bodyStrong` `MB.ink`, centred, 30 pt margins); "Continue" `MBPrimaryButtonStyle(.large)` with the trailing arrow circle, 26 pt margins, 50 pt above the bottom, `accessibilityIdentifier("celebration-dismiss")` (the id UI tests already tap to close a celebration). Card 338 × 346 at y = 234 on 390 × 844; elsewhere width = screen − 52, vertically centred between the title and the copy.
  3. Card (`mbGlassCard()`, gold edge), DESIGN.md 6.9 common parts: two `MBCrestWell(size: .s78)` overlapping the top edge by half, 25 pt in (left `event.crest`; right: the second crest of `event.lead` when it is `.crestPair`, else `content.rightIcon` in a 78 pt well, else none); the gold thread (cubic sagging 27 pt, `MB.Stroke.thread`, gradient `MB.brass`, `MB.brassSpark`, `MB.brass`, a 4 pt blurred copy @70% rasterised once, a dashed echo 3 pt below @50%); `MBSeal(text: event.seal)` centred at y = 21; names at y = 50 (`leftName`, `rightName` in `name`, roles in `overline` `MB.inkFaint`); `figureLabel` in `overline` `MB.brass` at y = 106; the figure in `displayFigure` (gradient #FFFFFF to #F1E3C3, shadow `MB.brassHi` @34% radius 8); the underline (270 wide, 2 pt gradient stroke clear → `MB.brass` @80% → `MB.brassHi` → #FFF8E4, 5 pt blurred copy @75%, four-point glint at its tip); `perLine` in `caption` weight 600; the bottom well (58 high, `mbWell`) with `wellLeft` and `wellRight`, and `MBTermCapsules(total:done:)` when `term != nil`.
  4. Layouts (DESIGN.md 6.9 table): `.trophy`, `.threshold`, `.rank` draw one centred 96 pt well (`MBArt(centerArt)`, or `centerText` in `displayFigure`, or the family glyph) and no thread; `.threshold` and `.rank` draw no seal unless `event.seal` is set; `.listing` shows `MBIconView(.exchange)` in the right well.
  5. Figure by `content.figure`: `.money(v, code)` is `MBRollingFigure(value: v, currency: code, role: .displayFigure, kind: .amount, start: .zero, duration: 0.7, feedback: false)` (the moment plays the ticks itself at 1,100 ms); `.rank(n)` is `Text("No. \(n)")` with `.contentTransition(.numericText(value: Double(n)))` going from `n + 40` to `n`; `.count(n, unit)` and `.level(n)` go from 0 to n with `numericText`, `unit` beside in `caption` `MB.inkFaint`; `.none` draws no figure and no underline.
  6. Pages: when `content.pages` is not empty, Continue moves to the next page: the card does `cardOut` to the left, the next `cardIn` from the right, and that page replays beats 350 to 2,200 (stage layers stay). After the last page, when `closingList` is not empty, a final page shows "Also won" (`alsoToday`: "Also today") with one `MBRow` per line inside one `mbGlassCard`.
  7. Dismiss: Continue, or a tap anywhere after 2,200 ms, calls `center.resolve(event.id)` with the exit of DESIGN.md 7.3 (card scale 1 to 0.96, offset y 0 to 24, opacity 0 on `exit`; stage fades 0.2 s). A tap before 2,200 ms jumps to the last frame inside one `withAnimation(MBMotion.fade)`; cues still due are not played.
  8. Prewarm: in `onAppear` start `MBArtLoader.shared.prewarm([.painting(id)] + crest keys, pixelSize:)`; the painting layer fades in over 0.25 s when it arrives and never delays a beat.
  9. Accessibility: `.accessibilityAddTraits(.isModal)`; focus on the headline; the card is one element ("Contract signed. Hughes Ltd and Thomas Services. Contract value 48,000 pounds a year. 12-month term, February 2027 to January 2028.": headline, names, figure label, spoken figure, `perLine`, `wellLeft`, `wellRight`); escape gesture dismisses after 2,200 ms.
  10. Mounting is 5-W step 7.
- Beats (`momentRise`, DESIGN.md 7.2; from the stage becoming visible):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | scrim to `MB.groundDeep` in 0.25 s; centre bloom rises (0.4 s); dust starts | `momentRise` | `momentRise` |
  | 150 | `MBTag` drops in (offset y -10, `enter`); headline rises 12 pt and fades in (`enter`) | none | none |
  | 350 | card: scale 0.94 to 1, offset y 24 to 0 (`enter`); gold edge draws from top centre both ways (`trim`, `MBMotion.draw` 0.5 s); top flare fades in | none | none |
  | 600 | `crestPop` for both crests (the centred well for `.trophy`, `.threshold`, `.rank`) | part of `momentRise` | none |
  | 850 | thread draws from each crest to the middle (0.25 s `draw`) | none | none |
  | 1,100 | ends meet: `sealLand` (single-well layouts: the well's ring pulses instead); the figure rolls from 0 over 0.7 s | `content.landFeel` (`sealThud`, `bell`, `rewardRise`, `figureLand`); then `moneyIn(size)` ticks for money figures 120 ms later | `content.landSounds` in order, 120 ms apart (`stamp`; `signature` then `stamp`; `closingBell`; `reward`; `figureLand`) |
  | 1,800 | underline draws left to right (0.2 s), glint on its tip | `figureLand` (skipped when `landFeel` was `figureLand`) | `figureLand` (same rule) |
  | 2,000 | bottom well appears; `MBTermCapsules` 35 ms apart | none | none |
  | 2,200 | copy fades in (0.2 s); Continue arrives with `cardIn` and starts `breathe` | none | none |
  | idle | `rays`, `dust`, `sealShimmer` (DESIGN.md 7.8) | none | none |

  `MBHaptics` priority (DESIGN.md 8.4) drops lower requests while `momentRise` plays; `sealThud` is higher and plays.
- Reduce Motion: one 0.15 s cross-fade to the final frame; no count-up, no dust drift, no rays turning, no thread draw; the haptics `momentRise` and `landFeel` and the sounds `momentRise` and the first `landSounds` cue still play, 0.15 s apart.
- Do not: start a beat, cue or timer before the stage is visible; draw confetti, coins or paper (decisions 2.4 and 5.4); animate a shadow radius, blur or gradient stops per frame; run more than the two `MBGoldDust` layers; let a tap dismiss before 2,200 ms.
- Bugs to fix in passing: `Design/Celebration.swift:42` confetti and `Design/Celebration.swift:182-183` a reward roll that never rolled; `Features/Reports/ReportPrompt.swift:125, 151` two trophy badges on one card. The old views go in 5-X; the moment replaces them.
- Proof: clips `testS5_E_MomentContract` (`ev.contractSigned`, `-ui-slow 4`, window 12 s): tag before card, crests at about 600 ms real time, seal at about 1,100, underline at 1,800, Continue at 2,200; `testS5_E_MomentReduced` (`-ui-reduce-motion YES`): no frame between the first faint frame and the final frame; still `S5-moment-awards` after one Continue on `ev.businessAwards` shows page 2.
- Size: L

---

### 5-F. The alarm

- Goal: a crisis drains the colour from the game, the card it is about pulses red and rises, then a red-and-gold alarm states what happened and what it costs, and waits for an answer.
- Files:
  - Create: `Design/Events/MBAlarm.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `MBAlarm.swift` holds `struct MBAlarmStage: View` (reads `center.stage` when its level is `.alarm`) and `struct MBAlarmCard: View`; the grid part of `alarmStrike` is 5-G.
  2. Stage: `MB.alarmGround`; the painting when present (`MBArt(.painting(id))`, aspect fill, top-aligned, opacity 0.45, `.saturation(0.8)`, masked clear from 50% to 80% of the height); a `RadialGradient` `MB.alarm` @22% to clear behind the card; `MBGoldDust` far only at 40% opacity; no rays.
  3. Card: `mbGlassCard(edge: .alarm)` with shadow `MB.alarmGlow`, width = screen − 32. Top: when `alarm.picture != nil`, an `MBPictureBand` (height 84) of it; a 64 pt well with `MBIconView(alarm.glyph)` 30 pt in `MB.alarmHi`; `event.title` in `momentTitle` `MB.alarmInk` (always the event's own title); the company as `MBCrestWell(art: event.crest, size: .s44)` and its name in `name` (omitted when `companyID == nil`); `alarm.costLabel` in `overline` and, when `alarm.cost != nil`, `MBRollingFigure(value: -cost, currency: event.currencyCode, role: .displayFigure, kind: .change, start: .zero, duration: 0.7, feedback: false)` in `MB.loss`, with `alarm.costSuffix` in `caption` beside it; `alarm.paragraph` in `body`.
  4. Extras, each only when present: `alarm.ring` as `MBRingGauge(value: fraction, label: label, tone: .caution, size: 44)` beside the cost with its label in `micro`; `alarm.portraits` as up to 6 `MBPortrait(size: .s)` in the leaving state, overlapping by 10 pt, then "+N" in `caption` for the rest; `alarm.tally` as one bar: an 8 pt capsule `MB.well`, yes fill `MB.litBrass` from the left to `yes / (yes + no)`, no fill `MB.inkFaint` from the right, a 2 pt `MB.ink` tick at 50% with "50%" `micro`, widths settling on `MBMotion.gauge` at 1,100 ms; `alarm.seal` as `MBSeal(text:)` with the alarm tone (DESIGN.md 10.4 `MBSeal(tone: .alarm)`) under the title, landing with `sealLand` at 1,800 ms, its cue muted.
  5. Choices: `event.choices` full width, 8 pt apart: `.primary` `MBPrimaryButtonStyle(.regular)`, `.secondary` `MBSecondaryButtonStyle(.regular)`, `.hold` `MBHoldButton(title: "Hold to " + title.lowercased(), doneTitle: title, tone: .danger, action:)`; each shows `amount` at the trailing end as `smallFigure`; identifier `alert-continue` for a choice whose action is `.dismiss` (the id the old `RedAlertPopup` button had, which UI tests use), else `alarm-choice-<index>`. No choices: one `MBPrimaryButtonStyle(.regular)` "Understood" (`.dismiss`, `alert-continue`). A tap runs `store.perform(choice.action, alarm: event)` (5-W) and then `center.resolve(event.id)`.
  6. It cannot be dismissed by a tap outside, a swipe or the escape gesture.
  7. Exit: `cardOut` on `exit`; the grid regains colour in 0.3 s when `gridEffect` clears (5-G).
  8. Accessibility: modal; `AccessibilityNotification.Announcement("Alarm: " + title)` in `onAppear`; the cost read with its spoken amount; each choice a button whose label includes its cost.
  9. Mounting is 5-W step 7.
- Beats (`alarmStrike`, DESIGN.md 7.2; 5-G draws the grid lines):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | the game loses its colour (`saturation` 1 to 0, 0.3 s) | none | none |
  | 100 | on Home: the affected card's edge pulses `MB.alarm` twice (0.25 s each) and the card moves to the top | none | none |
  | 700 | stage fades in (0.2 s); the card arrives with `cardIn` | none | none |
  | 950 | the card settles | `alarm` | `alarm` |
  | 1,100 | the cost rolls down from 0 (0.7 s); ring settles, portraits appear with `rowStagger`; tally sweeps | none | none |
  | 1,800 | the seal lands (when any) | none | none |

- Reduce Motion: stage and card fade in together in 0.15 s; the colour drains in 0.15 s; the cost shows its final value; haptic and sound kept.
- Do not: reuse one title for every alarm; allow dismissal without a choice; show toasts over the alarm; use `MB.alarm` outside this file and 5-G (DESIGN.md 2.8); interrupt a moment on the stage.
- Bugs to fix in passing: `Features/Root/GamePopups.swift:257` the hard-coded "About to be sold" title with the title repeated below (`:261`); `Features/Root/GamePopups.swift:267` "Open the company" had no accessibility identifier; the alarm entrance was a 0.2 s fade (`Design/PopupHost.swift:111-119`).
- Proof: clips `testS5_F_Alarm` (`ev.aboutToBeSold`, `-ui-slow 4`, window 10 s): the colour drains before the stage arrives, the title reads "Albion Ltd is about to be sold", the cost rolls down; `testS5_F_AlarmReduced`: no frame with a half-offset card; still `S5-alarm-strike` (`ev.strike`): the row of greyed portraits and " a day" beside the cost.
- Size: M

---

### 5-G. Home grid reactions

- Goal: the Home grid answers the worst news: it greys out for an alarm with the affected company pulsing red at the top, and powers down card by card at the end of a career.
- Files:
  - Create: none
  - Change: `Design/Components/MBCardGrid.swift` (4-B), `Features/Home/HomeSummary.swift` (4-H; order rule only), `Features/Home/HomeView.swift` (4-H; the refresh call only)
  - Delete: none
- Build:
  1. Requires 5-B. `MBCardGrid` reads `@Environment(MBEventCenter.self) private var center` and `@Environment(\.mbMotion) private var motion`.
  2. Alarm strike: when `center.gridEffect` is `.alarmStrike(companyID, _)`: the whole grid gets `.saturation(0)` animated on `MBMotion.resolved(.easeInOut(duration: 0.3), context: motion)`; the cell whose id is `"company.\(companyID)"` keeps saturation 1 and gets a 2 pt `MB.alarm` edge overlay whose opacity runs 0, 1, 0, 1, 0 over 0.5 s (`keyframeAnimator`), starting 0.1 s after the effect began. When `gridEffect` becomes nil, saturation returns to 1 over 0.3 s.
  3. `HomeSummary.make` (4-H) takes a NEW last parameter `alarmCompanyID: Int? = nil`; that company's card gets attention 100 (4-H's top rule), so the reorder moves it to the top on `MBMotion.enter`. In `Features/Home/HomeView.swift`, the refresh call (`grep -n "HomeSummary.make(" Features/Home/HomeView.swift`) passes `alarmCompanyID: store.events.stage?.level == .alarm ? store.events.stage?.companyID : nil`, and the refresh `.task` also re-runs on `store.events.stage?.id` (add `.task(id: store.events.stage?.id)` with the same body). The day-turn call in `GameStore+DayTurn.swift` keeps the default.
  4. Power down: when `gridEffect` is `.powerDown(started)`: each cell, ranked from the last item in array order (rank 0) to the first, gets `.saturation(0)` and `.brightness(-0.5)` on `easeInOut(0.25)` with delay `Double(min(rank, 7)) * 0.09`. The cell `"networth"` (4-H's id) also gets `opacity(0)` at 0.90 s (`MBMotion.fade`), because 5-K draws its travelling copy.
- Beats: the grid lines of `alarmStrike` (0 and 100 ms) and of `powerDown` (0 to 0.88 s; 5-K holds the full table).
- Reduce Motion: alarm: the saturation change is a 0.15 s cross-fade and the red edge shows steady; power down: every card dims together in 0.3 s.
- Do not: animate a shadow or blur on cells (DESIGN.md 7.10); reorder inside the grid (the summary orders).
- Bugs to fix in passing: none recorded for these files.
- Proof: covered by `testS5_F_Alarm` (grey grid with one red-edged card before the stage) and `testS5_K_GameOver` (cards dim bottom to top).
- Size: S

---
### Rules for the family packages 5-1 to 5-14

- Each family package creates one file `Design/Events/Families/MB<Name>Events.swift` holding `@MainActor enum MB<Name>Events` with exactly two members: `static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent?` (nil for a row it does not own, and for an owned row whose presentation is drawn elsewhere) and `static let samples: [MBEventSample]` (one per owned row, fixed names and numbers, no engine).
- `build` starts from `var e = MBEventKit.base(row, id: <id>, ctx)` and fills only the fields listed. Ids: `"msg-\(messageID)"` for messages; `"note-" + MBEventKit.stableID(text) + "-\(ctx.engine.state.week)"` for notes and report lines; `"cele-\(c.id)"`; `"unlock-\(p.id)"`; `"pay-\(ctx.absoluteDay)"`; `"wx-\(w.countryCode)-\(w.week)-\(w.kind)"`; `"ans-\(m.id)"`; `"cash-\(stage.rawValue)-\(ctx.absoluteDay)"`; `"ui-" + UUID().uuidString` for notices.
- Texts come from the engine through `ctx.engine.displayText(_:companyID:)` and `.tidyMoney`; new English is limited to the titles and labels written here.
- An amount comes from `MBEventKit.amount(in: <body, or the note text>, currency: MBEventKit.currency(ctx, companyID:))`, with `currencyCode = MBEventKit.code(that currency)`, unless the package says otherwise; then `MBEventKit.withSize(&e, change: amount, netWorth: ctx.netWorthBefore)` when the row is money.
- An open question (`m.status == "open" && !m.options.isEmpty`) whose row is a toast or a card is never built here: the router returns nil for it (5-R step 2) and stage 4's decision card shows it, with the look (lead, cue, band) that 5-15's `decisionLook` gives it; a family package names that look under "Question look". Alarm rows with an open question put `MBEventKit.choices(of: m, ctx)` into `choices`.
- `crest` holds the left crest (the player's company); a second party goes in `lead = .crestPair(left, right)`.
- Samples use "Albion Ltd" (the player's company, crest `.file("trade.cafe")`), "Thomas Services" (the other party, crest `MBEventKit.rivalCrest("Thomas Services")`), "Maria Lopez" (a person, face `.face("c12")`), currency "GBP", and the amounts written in each package. A sample never reads the engine.
- Proof for every family package: each owned row's gallery entry `gallery-ev-<sample name>` (added by 5-Q) posts the sample through `MBEventCenter` at its real level; the package lists the stills and clips that must show.

---

### 5-1. Money in

- Goal: money arriving is the event: the amount shows large, the figure it lands in rolls with a gain flash, the ticks and the coin tone grow with the sum, and a large payment gets a gold-edged card.
- Files:
  - Create: `Design/Events/Families/MBMoneyInEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `daySales`, `bigPayment`, `goodAutoEvent`, `dividendIn`, `quarterlyResults`, `startupExit`, `fundClosed`, `deferredSaleMoney`.
  1. `daySales`: return nil (the day turning and the morning card's "Profit today" tile carry it, stage 4).
  2. `bigPayment` (source `.payment(amount, from, companyID)`): card; title "Payment from " + `from`; text "Customers paid in today."; `amount`; `currencyCode` of the company's currency; `companyID`; `lead = .glyph(.coinIn)`; `goldEdge = true`; `isLarge = true`; painting `moment.windfall` (band); `link = .app(.bank)`; `size` from `withSize`, but `feel`/`sound` stay the catalog's `bigPayment`/`till`.
  3. `goodAutoEvent` (message or report entry): toast; title the message title; text `firstSentence(body)`; amount from the body; `companyID`; `link = .company(companyID)`; `withSize`. When `e.size == .xl`: `level = .card`, `goldEdge = true`, `isLarge = true`, `lead = .glyph(.coinIn)`, feel `.bigPayment`, sound `.till` (DESIGN.md 8.3: XL money in posts a gold-edged card).
  4. `dividendIn` (note): toast; title "Dividend"; text the note; amount from the note; `withSize`; `action = .groupEntity(companyID: companyID, section: "boardroom")` when `companyID != 0`.
  5. `quarterlyResults` (message): card; title the message title; text `firstSentence(body)`; `lead = .glyph(.exchange)`; `pill = MBEventPill(text: m.tone == "bad" ? "Below plan" : "On plan", up: m.tone != "bad")`; `link = .company(companyID)`.
  6. `fundClosed` (message): card; title "Fund closed"; text the body; amount = the number after "got back " (regex `got back ([0-9]+)`; the fund writes whole numbers in home units), home currency; `tone` from the message; `lead = .glyph(.coinIn)`; `withSize`.
  7. `deferredSaleMoney` (note): toast; title ""; text the note; amount from the note; `withSize` (falls back to `.moneyIn(.m)` / `.coinIn(.m)` when the note has no amount).
  8. `startupExit` (note "Exit: <name> was acquired. Your stake pays <n> (<x>x)."): moment, layout `.exit`, seal "Exit", painting `moment.exit`; `name` = text between "Exit: " and " was acquired"; `n` = regex `pays ([0-9]+)` (home units); `x` = regex `\(([0-9.]+)x\)`. `moment`: tag `tag("Exit", ctx)`, headline "Startup acquired", leftName `name`, leftRole "Your startup", rightName "Buyer", rightRole "Acquirer", figureLabel "Your stake pays", figure `.money(n, home code)`, wellLeft "Multiple on money in", wellRight `x + "x"`, copy `name + " was acquired. Your stake pays " + formatted n + "."`, bold `[name, formatted n]`, landFeel `.sealThud`, landSounds `[.stamp]`. Crests nil (the wells show the family glyph).
  9. `samples`: bigPayment 12,400 from Northgate Offices; goodAutoEvent "A client paid early" +3,200; goodAutoEvent.xl +2,400,000; dividendIn 18,000; quarterlyResults (good); fundClosed 1,450,000; deferredSaleMoney 40,000; startupExit 640,000 (2.3x).
- Beats (a money toast during play; moments use 5-E's table):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | toast enters with the amount in `cardFigure`; the engine value already changed, so every visible `MBRollingFigure` of cash, net worth or that company's profit rolls with a `MB.gain` flash (`flashIn` 120 ms, `flashOut` 480 ms) and its `MBDeltaLabel` rises 12 pt over 900 ms | `moneyIn(size)` (S one tick, M two, L three, XL three plus a heavy one at 240) | `coinIn(size)` (XL plays the L file) |
  | 500 | figures settle (`MBMotion.roll`) | none | none |
  | 2,000 to 4,000 | toast leaves | none | none |

  Big payment card: `cardIn` at 0 with `bigPayment` / `till`; `edgeFlash` in `MB.brassHi` at 120 ms.
- Reduce Motion: the toast fades; figures cross-fade with the colour flash kept and the delta label fading in place; cues unchanged.
- Do not: fly coins, chips or receipts (decision 2.4); let a rolling figure play a second money cue (the figures that roll for an announced event pass `feedback: false`; DESIGN.md 8.4 rule 1); show a toast for a day's sales.
- Bugs to fix in passing: `Core/GameStore.swift:194, 510-515` (30 Nov) `paymentNotice` computed and never drawn (stage 4 posts the card; 5-W makes it this row's event).
- Proof: clip `testS5_1_MoneyIn` (`-ui-open app:bank`, then `ev.goodAutoEvent`, `-ui-slow 4`): the pill shows "+£3,200" in `cardFigure`; still `S5-big-payment` (`ev.bigPayment` on Home): the gold-edged card.
- Size: M

---

### 5-2. Money out, and cash running low

- Goal: money leaving reads as clearly as money arriving, and the player sees the cash figure turn amber, then red, before the bank calls.
- Files:
  - Create: `Design/Events/Families/MBMoneyOutEvents.swift`, `Design/Events/MBCashTint.swift`
  - Change: `Features/Phone/BankAccountView.swift`
  - Delete: none
- Build: rows owned: `badAutoEvent`, `deliveryTrouble`, `supplierChange`, `contractPenalty`, `cashLow`, `purchasePaid`, `orderFilled`.
  1. `badAutoEvent`: as `goodAutoEvent` (5-1) with the amount forced negative and `lead = .glyph(.coinOut)`; XL becomes a card without the gold edge (gold is for money in), feel `.moneyOut(.xl)`, sound `.coinOut(.xl)`.
  2. `deliveryTrouble`, `supplierChange`: toast; title the message title; text `firstSentence(body)`; `supplierChange` sets `crest = MBEventKit.rivalCrest(m.from)` and keeps the catalog cue (no haptic, `toast`); `deliveryTrouble` takes the body's amount (negative) with `withSize`, else feel `.moneyOut(.s)` and sound `.coinOut(.s)`.
  3. `contractPenalty`: toast; title the message title; text the body; amount negative from the body; `withSize`; `crest = rivalCrest(m.from)`.
  4. `cashLow` (source `.cash(stage)`, posted by 5-W when the stage rises): toast, tone `.warn`; `.low` text "Cash is low. A bill waits until tomorrow."; `.critical` text "Your account is below zero."; `action = .bank(.statements)`; feel `.cashLow`, sound `.cashLow`; `cueTwice = (stage == .critical)`.
  5. `purchasePaid`, `orderFilled`: `build` returns nil (stage 8 draws `MBReceipt` and the Filled seal in place); samples only.
  6. `MBCashTint.swift` (NEW): `struct MBCashTint: ViewModifier { @Environment(MBEventCenter.self) private var center; @Environment(\.mbMotion) private var motion; let rest: Color }` whose body is `content.foregroundStyle(color).animation(MBMotion.resolved(MBMotion.flashIn, context: motion), value: center.cashStage)` with `color` = `rest` for `.ok`, `MB.caution` for `.low`, `MB.loss` for `.critical`; and `extension View { func mbCashTint(rest: Color) -> some View { modifier(MBCashTint(rest: rest)) } }`. Comment: `/// The player's cash figure: amber when a bill had to wait, red below zero.`
  7. `Features/Phone/BankAccountView.swift:19` (30 Nov): the "Balance" `Figure` takes `tint: d.balance < 0 ? P.loss : P.ink`; pass `tint: P.ink` and add `.mbCashTint(rest: P.ink)` on the figure view. Stage 8 rebuilds this screen and keeps the modifier on the balance hero.
  8. `samples`: badAutoEvent −2,800 "Fuel prices jumped"; deliveryTrouble "Delivery held at the border"; supplierChange "Northgate Foods raised its prices"; contractPenalty −4,000; cashLow.low; cashLow.critical (these two samples also call `center.setCashStage` before posting, 5-Q).
- Beats: a money-out toast is 5-1's table with `moneyOut(size)` (S one tick, M two falling, L three falling, XL plus a 0.15 s rumble), `coinOut(size)` and the figures flashing `MB.loss`. Cash low:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | warn toast enters; the cash figure's colour moves to `MB.caution` (or `MB.loss`) on `flashIn` | `cashLow` | `cashLow` |
  | 500 | (critical only) the haptic plays again | `cashLow` | none |

- Reduce Motion: the toast fades; the tint is a colour change and stays.
- Do not: tint any figure other than the player's cash; post `cashLow` again while the stage stays the same (5-W compares stages).
- Bugs to fix in passing: `Core/GameStore.swift:478` (30 Nov) cash turning tight played a warning haptic and sound and showed nothing; `Features/Home/HomeView.swift:25, 58-63` (30 Nov; removed by 4-H) the only trace was one caption line.
- Proof: launch `-ui-event ev.cashLow.critical` then `-ui-open app:bank` in one clip `testS5_2_CashRed`: the last frame shows the balance in `MB.loss` and the warn toast.
- Size: M

---

### 5-3. A person joins

- Goal: a person joining is a face: the portrait leads the card, then slides into the team strip while the headcount and the wage bill roll.
- Files:
  - Create: `Design/Events/Families/MBPeopleJoinEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `appointed`, `serviceStory`, `partnerJoins`, `hireSigned`.
  1. Team strip (private helper) for `companyID` and the newcomer's person id `pid`: `faces = MBEventKit.staffFaces(ctx, companyID:, limit: 6)` without the newcomer (first 5); `countAfter = co.staff.count + (co.managerID == nil ? 0 : 1)`; `countBefore = countAfter - 1`; `wageAfter = co.staff.reduce(0) { $0 + $1.monthlyWage } + (co.managerID == nil ? 0 : co.managerMonthlyWage)`; `wageBefore = wageAfter - newcomerWage` (`monthlyWage` of the staff member with `id == pid`, or `co.managerMonthlyWage` when `pid == co.managerID`); `currencyCode` of the company.
  2. `appointed`: card; title the message title; text `firstSentence(body)`; newcomer = the person in the message data (`sid`, `npc` or `pid`, as `inboxFace` reads them) or, for "... takes over <company>", `co.managerID`; `face = .face(person.faceKey)`; `lead = .portrait(face, size: .l, leaving: false)`; `team` from step 1; `link = .companyAt(companyID, .staff)`.
  3. `serviceStory`: toast; title ""; text the message title; `face = MBEventKit.face(of: m, ctx)`; catalog cue (no haptic, `toast`).
  4. `partnerJoins` ("<X> joined <Y>"): card; `face = MBEventKit.face(named: X, companyID: 0, ctx)`; `lead = .portrait(face, size: .l, leaving: false)`; `action = .groupEntity(companyID: companyID, section: "boardroom")`.
  5. `hireSigned`: `build` returns nil (stage 7b posts its own join card with feel `personJoin`); sample only.
  6. `samples`: appointed (Maria Lopez, manager of Albion Ltd, team 6 to 7, wages 14,200 to 16,900); serviceStory; partnerJoins; hireSigned.
- Beats (card with a team strip):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; the 96 pt portrait in the lead | none | none |
  | 350 | the portrait's ring flashes `MB.brassHi` once (`MBPortrait` `isNew`, 0.6 s) | none | none |
  | 450 | a 28 pt copy of the face leaves the lead and travels to the end of the team strip (0.42 s, `MBMotion.zoom`); the strip's last face moves 8 pt aside (`enter`) | none | none |
  | 870 | the copy lands; the team count rolls n − 1 to n and the wage bill rolls | `personJoin` | `personJoin` |

  The card plays the cue at 870 ms, not at insertion (5-D step 9 draws this motion and plays the cue).
- Reduce Motion: the card fades in with the face already in the strip; count and wage cross-fade; the cue at 0.
- Do not: use a painting (decision 5.3); invent a face (nil draws the `.personPlus` glyph well).
- Bugs to fix in passing: `Businesses/HierarchyHiring.swift:197` an appointment was a plain Inbox mail with no face.
- Proof: clip `testS5_3_PersonJoins` (`ev.appointed`, `-ui-slow 4`): the 28 pt face travels from the lead to the strip between about 450 and 870 ms real time; the count reads 7 at the end.
- Size: M

---

### 5-4. A person leaves

- Goal: a person leaving greys out and slides away; a rival trying to take your best person pulls at their portrait; a strike stops the game.
- Files:
  - Create: `Design/Events/Families/MBPeopleLeaveEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `workerQuit`, `poachAttempt`, `managerResigns`, `retirement`, `strike`, `partnerLeaves`.
  1. `workerQuit` (note "<X> left <Y>."): card; title X + " left"; text the note; `face = MBEventKit.face(named: X, companyID: companyID, ctx)`; `lead = .portrait(face, size: .m, leaving: true)`; `team` with `countBefore = countAfter + 1` and `wageBefore = wageAfter` (the leaver's wage is gone from the engine); `link = .companyAt(companyID, .staff)`.
  2. `managerResigns`, `retirement`, `partnerLeaves`: card; title the message title; text `firstSentence(body)`; face from the message, else by name (the text before " has resigned", " resigns", " is retiring", " sold you"); `lead = .portrait(face, size: .l, leaving: true)`; `link = .companyAt(companyID, .staff)`; `partnerLeaves` uses `action = .groupEntity(companyID:, section: "boardroom")` instead.
  3. `poachAttempt` (always a question). Question look: `lead = .portraitWithCrest(face, crest: rivalCrest(rival))` where `rival` is the sender for "<rival> wants to hire your manager" and the sender's part after ", " otherwise; `face` from `inboxFace`; `build` returns nil.
  4. `strike` (note "Staff at <Y> went on strike for two weeks."): alarm; title "Strike at " + Y; `companyID` from the entry; `crest = companyCrest`; `alarm = MBAlarmContent(glyph: .personMinus, costLabel: "What it costs", cost: co.lastWeekRevenue / 7 * 0.6, costSuffix: " a day", paragraph: the note, ring: nil, portraits: staffFaces(limit: 12).compactMap { $0 }, tally: nil, seal: nil, picture: nil)` (the strike caps output at 40% for two weeks, `Events/StrategicDecisions.swift:357` `cap(&s, x, 0.4, 2)`); `choices = [MBEventChoice(id: 0, title: "Open the team", style: .secondary, action: .route(.companyAt(companyID, .staff))), MBEventChoice(id: 1, title: "Understood", style: .primary, action: .dismiss)]`; `persists = true`.
  5. `samples`: workerQuit; poachAttempt (with the rival crest); managerResigns; retirement; strike (8 faces, 1,240 a day); partnerLeaves.
- Beats (leaving card):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; the portrait in colour | none | none |
  | 300 | the portrait desaturates to 0 and fades to 0.5 over 0.6 s (`easeInOut`) | `personLeave` | `personLeave` |
  | 600 | the portrait slides 12 pt to the left; the team count rolls down | none | none |

  5-D step 9 draws this motion and plays the cue at 300 ms.
  Poach decision card (stage 4's card with 5-15's lead): 400 ms after the card lands the crest moves 6 pt toward the portrait and back twice (keyframes 0, 6, 0, 6, 0 over 0.8 s) and the portrait leans 3 degrees toward it and back: the rival's crest pulls at the portrait. Cue `cardLand` / `toast` at 0.
  Strike alarm: 5-F's table.
- Reduce Motion: the portrait is grey from the first frame; no slide; no pull (the crest overlaps still).
- Do not: use a painting; present a poach as an alarm.
- Bugs to fix in passing: `Events/StrategicDecisions.swift:357` a strike was one red report line after a green "Done" (map D.14); `Events/EventEffects.swift:85` a quit was a report line only.
- Proof: still `S5-alarm-strike` (`ev.strike`); clip `testS5_4_PersonLeaves` (`ev.managerResigns`): the portrait greys between about 300 and 900 ms real time.
- Size: M

---

### 5-5. Deal signed

- Goal: signing, selling, listing and winning rise as the gold card moment with both crests, the gold thread and the seal; the biggest carry their painting.
- Files:
  - Create: `Design/Events/Families/MBDealSignedEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `offerReceived`, `bigMeetingOffer`, `stakeBought`, `contractOffer`, `contractSigned`, `contractRenewed`, `tenderWon`, `listed`, `companySold`, `startupFounded`, `firstCompanyFounded`, `laterCompanyFounded`, `loanApproved`.
  1. `offerReceived`, `contractOffer` (questions). Question look: `lead = .crest(rivalCrest(buyer), greyed: false)` with buyer = the sender's part before ", ", or the sender; `build` returns nil.
  2. `bigMeetingOffer` (a mail, no options, `Events/BigMeeting.swift:95`): card; title the message title; text "An offer is on the table for 3 weeks."; `goldEdge = true`; `lead = .crest(rivalCrest(<the group named after "Big meeting: ">), greyed: false)`; painting `moment.contract` (band); `action = .message(m.id)`.
  3. `contractSigned` (source `.answer(m, _, _, newContractIDs)`, one event per id): `d = ctx.engine.contractDetail(companyID: m.companyID, contractID: id)`; id `"contract-\(m.companyID)-\(id)"`; moment `.contract`, seal "Signed"; `crest = companyCrest`; `lead = .crestPair(companyCrest, rivalCrest(d.contract.customer))`; `weeks = d.contract.endWeek - d.contract.startWeek`; `moment`: tag `tag("New contract", ctx)`, headline "Contract signed", leftName the company name, leftRole "Your company", rightName `d.contract.customer`, rightRole "Client", figureLabel "Contract value", figure `.money(d.worthAYear, code)`, perLine "a year · " + `d.contract.name.lowercased()`, wellLeft "\(max(1, weeks / 4))-month term", wellRight `GameCalendar.monthString(week: d.contract.startWeek)` + " – " + `GameCalendar.monthString(week: d.contract.endWeek)`, term `Term(done: 0, total: min(12, max(1, weeks / 4)))`, copy "<company> signed a <n>-month <name> contract with <customer> worth <figure> a year.", bold `[company, customer, figure + " a year"]`, landFeel `.sealThud`, landSounds `[.signature, .stamp]`. Painting `moment.contract` only for the first contract of the career or size XL: first when `UserDefaults.standard.bool(forKey: "ledger.firstContract." + GameStore.saveID(ctx.engine.state))` is false (then set it true); XL when `d.worthAYear >= 0.05 * ctx.netWorthBefore`. (`VolumeContracts.Detail` has `contract`, `worthAYear`; `Contract` has `name`, `customer`, `startWeek`, `endWeek`: `Businesses/VolumeContracts.swift:33-54`; `GameCalendar.monthString(week:)` is at `GameCore/GameCalendar.swift:55`.)
  4. `contractRenewed`: card; title the message title; text the body; `lead = .crest(rivalCrest(m.from), greyed: false)`; `seal = "Renewed"`; catalog cue `stamp`/`stamp`.
  5. `tenderWon` (report "Award: <title>"): moment `.tender`, seal "Won", painting `moment.tender`; `lead = .crestPair(companyCrest, rivalCrest(m.from))`; headline "Tender won"; leftName the company, leftRole "Your company", rightName `m.from`, rightRole "Awarding body"; figureLabel "Award value"; figure the body's amount when present, else `.count(points, unit: "points")` from regex `with ([0-9]+) points`, else `.none`; wellLeft "Awarded", wellRight `GameCalendar.dateString(week: ctx.engine.state.week)`; copy the body.
  6. `listed`: moment `.listing`, seal "Listed", painting `moment.listed`; `rightIcon = .exchange`; headline "Listed on the exchange"; figureLabel "Value at listing"; figure `.money(N × P, code)` from regex `Its ([0-9,]+) shares` and the amount after "about "; wellLeft "You keep", wellRight the percentage from regex `You keep ([0-9]+)%`; landFeel `.bell`, landSounds `[.closingBell]`.
  7. `companySold` (note "Sold <X> for <P> to <B>."): the sold company = `state.companies.first { $0.name == X && $0.status == .sold }`; id `"sold-\(co.id)-\(ctx.engine.state.week)"` (the id stage 7c-C posts for a sale it shows itself; 5-B's 10 s rule keeps one); moment `.sale`, seal "Sold", painting `moment.sold`; `crest = companyCrest(co.id)`; `lead = .crestPair(crest, rivalCrest(B))`; headline "Company sold"; leftName X, leftRole "Your company", rightName B, rightRole "Buyer"; figureLabel "Sale price"; figure `.money(P, home code)`; wellLeft "Yours after debt and tax", wellRight P formatted (the note's figure is the proceeds); copy the note.
  8. `stakeBought`: moment `.contract`, seal "Acquired", painting `moment.acquire`; headline "Stake bought"; rightName the target (the text after "You bought " up to " in " or ".", or "a rival"); figure `.count(pct, unit: "%")` from regex `([0-9]+)%`, else `.none`; copy the text.
  9. `startupFounded` (note ends " is founded as a company of yours." or " is launched."): moment layout `.rank` (one centred well) with `centerText` = the first letter of the name; seal "Founded" or "Launched"; painting `moment.launch`; headline "Startup founded" or "Startup launched"; figure `.none`; copy the note.
  10. `firstCompanyFounded`, `laterCompanyFounded`, `loanApproved`: `build` returns nil (stage 6's `FoundingMoment` and stage 8a's loan post draw them); samples only.
  11. `samples`: contractSigned (Hughes Ltd and Thomas Services, 48,000 a year, 12 months, Feb 2027 to Jan 2028: the mock-up), tenderWon, listed, companySold 2,400,000, stakeBought 40%, startupFounded, contractRenewed, bigMeetingOffer, offerReceived, contractOffer, firstCompanyFounded, laterCompanyFounded, loanApproved 250,000.
- Beats: 5-E's `momentRise` table with the row's `landFeel` and `landSounds` at 1,100 ms (contract: `sealThud` with `signature` then `stamp` 120 ms later; listing: `bell` with `closingBell`). Renewed card: 5-D's table with `stamp` / `stamp` at 0 and the seal at 350 ms.
- Reduce Motion: 5-E's and 5-D's.
- Do not: put a painting behind a contract that is neither the first nor XL; draw coins, wax or paper; post a second sale moment (the id rule).
- Bugs to fix in passing: `Events/CompanySale.swift:157` company sold was a report line only; `Events/Startups.swift:159, 170` founding and launch report lines only; `GameCore/Notices.swift:47` ("Award: " is a report prefix, so a tender won never surfaced); `Events/PublicCompany.swift:80` a listing was a mail.
- Proof: `testS5_E_MomentContract` (5-E) is this family's clip; stills `S5-moment-sold` and `S5-moment-listed`.
- Size: L

---

### 5-6. Deal lost

- Goal: a lost deal shows the same party, greyed and withdrawn, without a moment.
- Files:
  - Create: `Design/Events/Families/MBDealLostEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `buyerWalked`, `contractLost`, `tenderLost`, `supplierEnded`.
  1. All four are cards: `lead = .crest(rivalCrest(party), greyed: true)` where `party` is the buyer named before " walked away" (notes), the message sender, the tender's sender, or the supplier (the sender); painting `moment.deallost` (band) for `buyerWalked`, `contractLost` and `supplierEnded`, none for `tenderLost` (DESIGN.md 10.4); title the message title, or "Deal fell through" for notes; text `firstSentence(body)` or the note; `link = .company(companyID)` when `companyID != 0`.
  2. `samples`: one per row.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; the crest in colour | `dealLost` | `dealLost` |
  | 200 | the crest desaturates and drops to 0.6 opacity over 0.4 s while it slides 6 pt down | none | none |

  5-D step 9 draws the crest motion; a card that scrolls into view later draws greyed.
- Reduce Motion: greyed from the first frame.
- Do not: post a moment for a lost deal; tear paper on screen.
- Bugs to fix in passing: `Events/CompanySale.swift:98, 231`, `Events/GroupDeals.swift:66-67`, `Businesses/ProjectTenders.swift:237` were report lines only.
- Proof: still `S5-deal-lost` (`ev.contractLost` on Home).
- Size: S

---

### 5-7. Something breaks

- Goal: a breakdown shows the broken thing itself; a fire, ransomware or a data leak stops the game as an alarm with its own glyph and painting.
- Files:
  - Create: `Design/Events/Families/MBBreakEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `breakdown`, `premisesDamage`, `stockLoss`, `ransomware`, `fire`, `dataLeak`.
  1. `breakdown`, `premisesDamage` (questions). Question look: `lead = .picture(the company's premises picture, the key of `MBEventKit.picture`)`, feel `.crack`, sound `.crack`; `build` returns nil. (No engine field names the broken machine, so the premises picture stands for it.)
  2. `stockLoss`: card; title the message title; text the body; amount negative from the body (no `withSize`: the catalog cue `crack`/`crack` stays); `lead = .glyph(.flame)` for "Fire in the stock room", `.storm` for "Water damage to stock", `.magnifier` for theft titles; painting `moment.fire` (band).
  3. Alarms; choices = `MBEventKit.choices(of: m, ctx)` when the message is an open question, else "Open the company" (`.secondary`, `.company(companyID, nil)`) and "Understood" (`.primary`, `.dismiss`):
     - `ransomware`: title the message title; `alarm.glyph = .lockedScreen`; cost the ransom (amount in the body); paragraph the body; painting `moment.cyber`.
     - `fire`: title the message title; glyph `.flame`; `alarm.picture = MBEventKit.picture(ctx, companyID:)`; cost the largest option loss `m.options[i]["fx"]["loss"].double` when present, else nil; painting `moment.fire`.
     - `dataLeak`: title the message title; glyph `.lockedScreen`; cost the amount in the body; painting `moment.cyber`.
  4. `samples`: breakdown ("A delivery van at Albion Ltd breaks down"), premisesDamage, stockLoss (fire, −8,400), ransomware (25,000, two options), fire, dataLeak (no options).
- Beats: cards and decision cards arrive with `crack` / `crack` at 0; the picture lead shakes once (`shake`, 0.3 s) at 100 ms. Alarms: 5-F's table.
- Reduce Motion: `shake` becomes its opacity blink (1, 0.5, 1); alarms per 5-F.
- Do not: show a manager-handled fire as an alarm (5-A2 rule 0); invent a ransom (nil hides the cost row).
- Bugs to fix in passing: map D.17: ransomware, fire and health scare were the same amber decision card as "Regulars ask for a loyalty card"; `Businesses/Cyber.swift:269` a hidden data leak was a News mail only.
- Proof: stills `S5-alarm-fire` (`ev.fire`, premises band and flame glyph) and `S5-breakdown` (`ev.breakdown` decision card with the picture lead).
- Size: M

---

### 5-8. Law and authorities

- Goal: the law knocks twice: fines and audits land as cards with a gavel; rulings against you and investigations stop the game as alarms.
- Files:
  - Create: `Design/Events/Families/MBLawEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `taxAudit`, `inspectionFine`, `lawsuit`, `courtWon`, `courtLost`, `suedByParty`, `investigation`, `scandal`, `rulesFavour`, `competitionAuthority`, `antitrust`, `licenceReview`, `dirtyTrick`, `tradeAssociation`.
  1. Cards (`taxAudit`, `inspectionFine`, `tradeAssociation`, `courtWon`, `rulesFavour`): title the message title (notes: "Case won" for N12); text the body or the note; amount negative from the body for fines; `lead = .glyph(.gavel)`; `taxAudit` and `inspectionFine` with an amount get painting `moment.levy` (band); `taxAudit` with no amount ("No issues.") gets `tone = .good`, feel and sound `outcomeGood`, no band; `courtWon` and `rulesFavour` get `tone = .good`, feel and sound `outcomeGood`; `link = .company(companyID)`.
  2. `lawsuit` (question). Question look: `lead = .glyph(.gavel)`, feel `.gavel`, sound `.gavel`; `build` returns nil.
  3. Alarms: title the message title; paragraph the body; painting `moment.law`; `crest = companyCrest` when `companyID != 0`. Glyph and cost: `courtLost` `.gavel`, cost the amount in the body; `suedByParty` `.gavel`, choices from the options, cost the amount after "claim" in the body; `investigation` `.magnifier`; `scandal` `.newspaper`, cost the penalty in the body; `competitionAuthority` `.scales`, cost from the body; `antitrust` `.scales`, choices from the options; `licenceReview` `.licence`, choices from the options; `dirtyTrick` `.magnifier`, cost the fine in the body. An alarm without options gets "Open the company" (`.secondary`) when `companyID != 0` and "Understood" (`.primary`).
  4. `samples`: one per row (`courtLost` "You lost against a former supplier", 42,000; `scandal` 60,000).
- Beats: cards: `gavel` / `gavel` at 0 (two knocks 180 ms apart); the glyph well dips 2 pt on each knock (offset y keyframes 0, 2, 0 at 0 and at 180 ms). Alarms: 5-F.
- Reduce Motion: no dip.
- Do not: show a lost case as a card (decision 5.5); reuse the amber triangle look.
- Bugs to fix in passing: map D.11 and D.12: a lost court case was a mail from "District court" (not an alert sender, `GameCore/Notices.swift:44-45`); a political scandal a mail from "News"; `Core/GameStore+Popups.swift:72` the investigation's amber or red triangle card.
- Proof: stills `S5-alarm-court` (`ev.courtLost`) and `S5-law-card` (`ev.inspectionFine` with the levy band).
- Size: M

---

### 5-9. A rival moves

- Goal: a rival's mark appears beside yours: a rival opening next door, cutting prices or going bust shows the crests on one card.
- Files:
  - Create: `Design/Events/Families/MBRivalEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `rivalOpens`, `rivalPriceCut`, `rivalBust`, `rivalGroupMove`, `marketEvent`.
  1. `rivalOpens` ("<Rival> opens next to <Company>"): card; title the message title; text the body; `companyID` = the company whose `name` is the text after " opens next to " (the report line carries none); `lead = .crestPair(rivalCrest(Rival), companyCrest(companyID))`; painting `moment.rival` (band); `link = .companyAt(companyID, .customers)`. "A cheap rival enters your market": the same with the rival crest nil.
  2. `rivalPriceCut` ("<Rival> cut prices N%"): card; `lead = .crest(rivalCrest(Rival), greyed: false)`; `pill = MBEventPill(text: "−N%", up: false)`. Question look (the price-war questions): the same lead.
  3. `rivalBust`: card; `lead = .crest(rivalCrest(Rival), greyed: true)`; `tone = .good`; no amount.
  4. `rivalGroupMove`: card; `lead = .crest(rivalCrest(group), greyed: false)` where `group` is the sender's part after ", " (or the sender). Question look (a bid): the same lead.
  5. `marketEvent`: toast, tone `.info`; title ""; text the message title. While the Market app is open, 5-W's `GameStore.post` drops it (the ticker band shows it, stage 8).
  6. `samples`: one per row.
- Beats: card `cardLand` / `toast` at 0; for `rivalOpens` the rival crest slides in from the right (offset x 24 to 0, `MBMotion.enter`) at 150 ms and stops overlapping yours by 12 pt.
- Reduce Motion: both crests in place from the first frame.
- Do not: use the alarm for an ordinary rival move (only `outvotedSold`, 5-12, is an alarm).
- Bugs to fix in passing: `GameCore/Notices.swift:53` sender "Market" is a report sender, so "Rival opens next to your company" was a report line and a Market row only (map D.18).
- Proof: still `S5-rival-opens` (`ev.rivalOpens`): two crests and the rival band.
- Size: S

---

### 5-10. Weather

- Goal: weather comes as weather: a storm warning asks you to prepare, and a storm that hits stops the game with the storm painting.
- Files:
  - Create: `Design/Events/Families/MBWeatherEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `stormComing`, `stormDamage`, `weatherForecast`, `bigWeatherWarning`.
  1. `stormComing` (question). Question look: `lead = .glyph(.storm)`, band `moment.storm`, feel `.rumble`, sound `.thunder`; `build` returns nil.
  2. `stormDamage` (note "<Storm> damaged <Company>: about <amount>..."): alarm; title the note up to the colon; glyph `.storm`; cost the amount in the note; paragraph the note; painting `moment.storm`; "Open the company" and "Understood"; `companyID` from the entry; `crest = companyCrest`; `persists = true`.
  3. `weatherForecast`: toast, tone `.info`; text the message title.
  4. `bigWeatherWarning` (source `.weather(w)`, posted by 5-W when a warning is new): card; title `w.title`; text "Can hit: " + the names of `w.companyIDs` joined by ", "; `lead = .glyph(.storm)`; painting `moment.storm` (band); feel `.rumble`, sound `.thunder`; `link = .app(.news)`.
  5. `samples`: one per row.
- Beats: weather cards and the decision card arrive with `rumble` (a 0.5 s swell) / `thunder`; the band brightens from 0.8 to 1.0 over 0.5 s `easeOut` at 0 (a flash of lightning). Storm alarm: 5-F.
- Reduce Motion: no brightening.
- Do not: post `bigWeatherWarning` twice for the same `countryCode`, `week` and `kind` (5-W keeps the ids it posted).
- Bugs to fix in passing: `Businesses/WeatherEvents.swift:90` storm damage was a report line only (map D.10); `Core/PhoneAlerts.swift:17-35` built a weather alert nothing showed (5-X deletes it; this card replaces it).
- Proof: still `S5-alarm-storm` (`ev.stormDamage`).
- Size: S

---

### 5-11. Economy

- Goal: the world economy moves the ground under every company: a crash warning or a recession is an alarm; inflation and country news are quiet.
- Files:
  - Create: `Design/Events/Families/MBEconomyEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `countryEvent`, `inflation`, `macroShock`, `marketCrashWarning`, `healthScare`.
  1. `countryEvent`: card (Question look: `lead = .glyph(.globe)`, feel `.rumble`, sound `.thunder`); title the message title; text `firstSentence(body)`; `lead = .glyph(.globe)`; feel `.rumble`, sound `.thunder`.
  2. `inflation`: toast, tone `.info`; text the message title.
  3. `macroShock`: alarm; title the message title; glyph `.chartDown`; choices from the options when it is a question, else "Understood"; cost the largest option `fx.loss` when present; painting `moment.economy`.
  4. `marketCrashWarning`: alarm; title the message title; glyph `.chartDown`; choices "Open the Market" (`.primary`, `.app(.market)`) and "Hold" (`.secondary`, `.dismiss`); painting `moment.economy`.
  5. `healthScare`: alarm; title the message title; glyph `.cross`; cost the largest option `fx.loss`; choices from the options; painting `moment.economy`; `crest = companyCrest`.
  6. `samples`: one per row.
- Beats: country card `rumble` / `thunder` at 0; alarms per 5-F.
- Reduce Motion: per 5-D and 5-F.
- Do not: show a good macro event (boom, cheap credit) as an alarm: only the five ids of 5-A2 rule 37 are alarms; other `m_*` events are country events.
- Bugs to fix in passing: `Core/GameStore+Popups.swift:72` "Your broker" warnings arrived as an amber warning card.
- Proof: still `S5-alarm-crash` (`ev.marketCrashWarning` with its two buttons).
- Size: S

---

### 5-12. Board and vote

- Goal: board business reads as a ballot: items and results are quiet, a vote question is a card, an emergency meeting or being outvoted is an alarm with the tally.
- Files:
  - Create: `Design/Events/Families/MBBoardEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `emergencyBoard`, `meetingItem`, `meetingResult`, `shareholderQuestion`, `outvotedSold`.
  1. `emergencyBoard`: alarm; title the message title; glyph `.boardTable`; `ring = Ring(fraction: 1.0, label: "24 hours to vote")` (`Events/JointVenture.swift:389-395`); choices "Vote now" (`.primary`, `.groupEntity(companyID: companyID, section: "boardroom")`) and "Later" (`.secondary`, `.dismiss`), or the options when it is a question (`Businesses/ManagerMeetings.swift:147`); painting `moment.board`.
  2. `meetingItem`, `meetingResult`: toast, tone `.info` (a result takes the message tone); text the message title; `action = .groupEntity(companyID:, section: "boardroom")`. 5-W's `GameStore.post` drops a `meetingResult` while the Boardroom is open (`store.path(for: store.tab).last` is `.entity(_, .board)`): the vote plays on `MBBoardTable` (stage 7).
  3. `shareholderQuestion`: Question look `lead = .glyph(.boardTable)`; information or a note is a card with the same lead; `action = .groupEntity(companyID:, section: "boardroom")`.
  4. `outvotedSold`: alarm; title the message title; glyph `.boardTable`; `tally = Tally(yes: 100 - own, no: own)` with `own` = `ownership` of the company (`state.company(companyID)?.ownership`, 49 when missing); `seal = "Sold"`; cost nil; one "Understood"; painting `moment.board`.
  5. `samples`: one per row.
- Beats: alarms per 5-F; the tally sweeps at 1,100 ms on `MBMotion.gauge`; the "Sold" seal lands at 1,800 ms.
- Reduce Motion: the tally shows its final widths.
- Do not: draw seats or portraits here (`MBBoardTable` is stage 7).
- Bugs to fix in passing: `Events/RivalBids.swift:30` being outvoted into a sale was a mail (map D.15); `Events/JointVenture.swift:394` the emergency meeting used the generic alert card.
- Proof: still `S5-alarm-outvoted` (`ev.outvotedSold`: the tally bar and the "Sold" seal).
- Size: S

---

### 5-13. Rank and reward

- Goal: every milestone joins one ladder of intensity: goals stamp quietly, unlocks are cards, trophies, thresholds, the rich list, the awards and a company's first year rise as moments with their paintings.
- Files:
  - Create: `Design/Events/Families/MBRewardEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `trophy`, `netWorthThreshold`, `profitStreak`, `levelUp`, `featureUnlocked`, `companyFeatureUnlocked`, `newRank`, `careerGoal`, `ladderGoal`, `ambition`, `richList`, `richListTopTen`, `businessAwards`, `top50`, `firstYear`, `weeklyRecord`, `annualReport`, `prizeClaimed`, `luxuryAcquired`, `seasonClaimed`, `boxOpened`.
  1. `trophy` (celebration `c`): moment `.trophy`, seal "Won", painting `moment.trophy`; `entry = Trophies.entries(ctx.engine.state).first { $0.name == c.title }`; `centerArt = entry.map { .cell(sheet: "trophies", cell: ArtLibrary.trophyKey(id: $0.id, group: $0.group)) }`; headline "Trophy earned"; leftName `c.title`; figureLabel "Reward"; figure from `static func rollParts(_ reward: String) -> (prefix: String, value: Int, suffix: String)?` (move the function body of `FullScreenCelebration.rollParts` from `Design/Celebration.swift` here unchanged; that file is deleted in 5-X): `.count(value, unit: suffix)` when it parses, else `.count(reached, unit: "of \(total) trophies")` with `reached` = entries with `reachedWeek != nil`; wellLeft "Trophies", wellRight "\(reached) of \(total)"; copy `c.detail`; landFeel `.rewardRise`, landSounds `[.reward]`.
  2. `netWorthThreshold`: moment `.threshold`, painting `moment.million`; `centerArt` the player's head when stage 3's flattened heads give a key (`MBArtKey.avatarHead(lookHash:)` from the player's look; else nil); headline `c.title`; figureLabel "Net worth"; figure `.money(ctx.engine.netWorth.total, home code)`; wellLeft "Next", wellRight `ctx.engine.milestoneProgress.next` formatted; landFeel `.figureLand`, landSounds `[.figureLand]`.
  3. `profitStreak`: card; `goldEdge = true`; painting `moment.record` (band); title `c.title`; text `c.detail`; `pill = MBEventPill(text: "\(n) weeks", up: true)` with `n` the leading number of the title.
  4. `levelUp`: moment `.rank`; `centerText` the level number (the title after "Level "); headline `c.title`; figureLabel "Level reached"; figure `.level(n)`; `perLine` the name of `CardCatalog.levelRewards.first { $0.level == n }` when present; wellLeft "Unlocks", wellRight the titles of `Unlocks.unlocks(atLevel: n)` joined by ", " (two lines at most; "Nothing new" when empty); no painting; landFeel `.rewardRise`, landSounds `[.reward]`.
  5. `newRank`: moment `.rank`; `centerText` nil (the well shows `.trophy`); headline `c.title`; figure `.none`; `perLine = c.reward`; wellLeft "Next", wellRight `c.detail`; painting `moment.rank`; landFeel `.rewardRise`, landSounds `[.reward]`.
  6. `featureUnlocked`, `companyFeatureUnlocked` (source `.unlock(p)`): card; title "\(p.title) unlocked"; text `p.line` plus " " + `GatePurposes.purpose(p.featureID)` when present; `lead = .glyph(.unlock)` (company feature: `.crest(companyCrest(p.companyID), greyed: false)`); when `p.target` is not empty one choice "Take me there" (`.unlock(p)`); feel `.rewardRise`, sound `.reward`. Posting sets `UserDefaults` `"ledger.unlockRim." + p.featureID` to true (stage 8 reads it for the icon rim).
  7. `careerGoal`, `ladderGoal`: toast, tone `.good`; text `c.title + " · " + c.detail`; feel `.stamp`, sound `.outcomeGood`.
  8. `ambition`: card; `goldEdge = true`; title `c.title`; text `c.detail + (c.reward.isEmpty ? "" : " · " + c.reward)`; feel `.rewardRise`, sound `.reward`.
  9. `richList`: moment `.threshold`, painting `moment.richlist`; tag `tag("Rich list", ctx)`; figure `.rank(r)` with `r = ctx.engine.state.rest["rich57"]?["r"].int ?? 100` (`Events/RichList.swift:81`); headline "On the rich list"; copy the body; landFeel `.figureLand`, landSounds `[.figureLand]`.
  10. `richListTopTen`: as `richList` with seal "Top ten", headline "Top ten", landFeel `.sealThud`, landSounds `[.stamp]`.
  11. `businessAwards`: moment `.trophy`, painting `moment.awards`; `won = RichList.years(ctx.engine.state).last?.results.filter { $0.won } ?? []`; page 1 from `won[0]`, `pages` from `won[1...2]` (when present), `closingList` = `RichList.name(r.kind) + " · " + r.company` for `won[3...]`; each page: headline `RichList.name(kind)`, figureLabel "Award", figure `.count(index + 1, unit: "of \(won.count)")`, copy `result.why`; landFeel `.rewardRise`, landSounds `[.reward]`.
  12. `top50`: card; `lead = .glyph(.trophy)`; title the message title; feel `.rewardRise`, sound `.reward`.
  13. `firstYear`: moment `.threshold`, painting `moment.firstyear`; `centerArt = companyCrest(companyID)`; headline "First year"; figureLabel "Profit since opening"; figure `.money(Books.profit(co.books.total), code)`; copy the message title; landFeel `.figureLand`, landSounds `[.figureLand]`.
  14. `annualReport`: card; title the message title; `lead = .glyph(.trophy)`; painting `moment.yearend` (band); `action = .message(m.id)` (stage 4's year recap opens from the Inbox message).
  15. `prizeClaimed` (source `.notice` with the claimed cash in the text): toast; amount from the text; feel `.rewardRise`, sound `.reward`.
  16. `luxuryAcquired` (source `.luxury(name, price, itemID)`): moment `.trophy`, seal "Acquired"; `centerArt = itemID.map { .file("luxury." + $0) }`; headline `name`; figureLabel "Price"; figure from `price` via `MBEventKit.amount` in home currency; wellLeft "Now in your vault", wellRight ""; no painting; landFeel `.sealThud`, landSounds `[.stamp]`.
  17. `weeklyRecord`, `seasonClaimed`, `boxOpened`: `build` returns nil (stage 4's recap, stage 9's track and box stage draw them); samples only.
  18. `samples`: one per row; `businessAwards` with 4 wins so pages and the list show.
- Beats: moments per 5-E with the row's land cue at 1,100 ms (single-well layouts: with the well's ring pulse); cards per 5-D with `rewardRise` / `reward`; goal toasts per 5-C with `stamp` / `outcomeGood`.
- Reduce Motion: per 5-C, 5-D, 5-E.
- Do not: keep the 46-piece or the 110-piece confetti (decision 5.4: gold dust and rays only); show more than 3 award pages; give a level a painting (DESIGN.md 10.4).
- Bugs to fix in passing: `Simulation/PlayerLevel.swift:56` a level had no reward line (now the reward card and the unlocks); map D.1 to D.3, D.7, D.9: rich list, top ten, awards, first year and rank had no moment; `Features/Reports/ReportPrompt.swift:118` only trophies and the net-worth milestone went full screen.
- Proof: still `S5-moment-richlist` (`ev.richList`, "No. 87"); clip `testS5_13_LevelUp` (`ev.levelUp`, `-ui-slow 4`): the level number counts up in the centred well and the unlocks line shows.
- Size: L

---

### 5-14. Debt and the end

- Goal: debt trouble escalates in one red-and-gold language, each step with its own title, glyph and cost, and relief comes back as a quiet good toast.
- Files:
  - Create: `Design/Events/Families/MBDebtEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `loanTrouble`, `loanOnTrack`, `lendersWantCash`, `overdraftExceeded`, `aboutToBeSold`, `companyBankrupt`, `creditRatingCut`, `yearEndTax`, `accountFrozen`, `payrollShort`, `gameOver`.
  1. Every alarm here: title the message's own title (through `displayText`); paragraph the body; painting `moment.debt` (`companyBankrupt`: `moment.bankrupt`; `yearEndTax`: `moment.levy`); cost the amount in the body when present; `companyID` and `crest = companyCrest` when not 0.
  2. Glyphs and choices:
     - `loanTrouble`, `lendersWantCash`: `.bank`; "Open the bank" (`.primary`, `.bank(.loans)`), "Open the company" (`.secondary`, `.company(id, nil)`) when `companyID != 0`.
     - `overdraftExceeded`: `.hourglass`; `ring = Ring(fraction: 1.0, label: "3 weeks left")` for "Overdraft limit exceeded" and `Ring(fraction: 0.34, label: "Forced sale in 3 weeks")` for "Final warning: forced sale in 3 weeks"; "Open the bank" (`.primary`, `.bank(.loans)`).
     - `aboutToBeSold`: `.forSale`; `alarm.picture = MBEventKit.picture(ctx, companyID:)`; "Open the company" (`.primary`, `.company(id, nil)`), "Understood" (`.secondary`, `.dismiss`).
     - `companyBankrupt`: `.forSale`; `alarm.seal` "Bankrupt" (title ends " has gone bankrupt") or "Seized" (" was sold by creditors"); one "Understood".
     - `yearEndTax`: `.gavel`; "Open the bank" (`.primary`, `.bank(.loans)`) and "Set money aside" (`.secondary`, `.bank(.statements)`); the "Tax bill of ..." question uses its options instead.
     - `accountFrozen`: `.bank`; the message's options.
     - `payrollShort`: `.coinOut`; "Open the bank" (`.primary`, `.bank(.loans)`), "Open the company" (`.secondary`, `.company(id, .finances)`); a question (`kind == "ask"`, `Simulation/Payday.swift:141`) uses its options.
  3. `loanOnTrack`: toast, tone `.good`; text the message title; feel and sound `outcomeGood`.
  4. `creditRatingCut`: card, tone `.bad`; title the message title; text `firstSentence(body)`; `lead = .glyph(.bank)`; `pill = MBEventPill(text: "Rating \(Int(ctx.engine.state.credit))", up: false)`; feel and sound `outcomeBad`.
  5. `gameOver`: `build` returns nil (5-K plays it); sample only.
  6. `samples`: one per row; `aboutToBeSold` titled "Albion Ltd is about to be sold".
- Beats: alarms per 5-F (the ring settles from full to its fraction on `MBMotion.gauge` at 1,100 ms; the Bankrupt seal lands at 1,800 ms); `loanOnTrack` per 5-C; the rating card per 5-D with `outcomeBad`.
- Reduce Motion: per 5-C, 5-D, 5-F.
- Do not: use one title for two alarms; let a bankruptcy look like a missed payment (its own seal and painting).
- Bugs to fix in passing: `Features/Root/GamePopups.swift:257` the hard-coded "About to be sold"; map D.21 a bankruptcy shown as the same compact red card as a missed payment; map D.16 a credit rating cut sent from "News" with no popup; map D.19 payroll short was a mail and an Inbox strip; `Businesses/FirstYear.swift:74` an account freeze was a plain decision popup.
- Proof: stills `S5-alarm-bankrupt` (`ev.companyBankrupt`: the "Bankrupt" seal) and `S5-alarm-overdraft` (`ev.overdraftExceeded`: the ring "3 weeks left").
- Size: M

---
### 5-15. Decisions, outcomes and plain notices

- Goal: every question carries its sender's face or its object, every answer reports its real result, good or bad, and every plain result line is a toast instead of a blocking "Done" card.
- Files:
  - Create: `Design/Events/Families/MBDecisionEvents.swift`, `Design/Events/MBErrorSheet.swift`
  - Change: `Features/Home/DecisionCards.swift` (4-F), `Design/Components/MBDecisionCard.swift` (4-F), `Features/Home/HomeView.swift` (4-H; the decision arrival cue only)
  - Delete: none
- Build: rows owned: `decisionCompany`, `decisionPack`, `decisionFiller`, `decisionStrategic`, `decisionMisconduct`, `decisionFollowUp`, `decisionAnswered`, `decisionExpired`, `managerHandled`, `actionRefused`, `saveError`, `playerNotice`, `lockedNotice`, `returnRecap`, `otherNews`, `moreUpdates`, `alsoToday`.
  1. `struct MBDecisionLook: Equatable, Sendable` (NEW, in this file): `lead: MBEventLead?`, `goldEdge: Bool`, `caption: String?`, `band: String?` (a painting id drawn as the card's band), `intro: String?`, `lines: [Int: String]` (an option's own line, by option index), `feel: MBFeel?`, `sound: MBSoundCue?`, `static let plain` (all nil or false, `feel` `.cardLand`, `sound` `.toast`).
  2. `nonisolated static func decisionLook(_ m: Message, _ e: GameEngine) -> MBDecisionLook?` (pure: it runs wherever `DecisionCardSummary.make` runs, so it uses only engine types, `Message`, `ArtLibrary` and `MBEventCatalog`, never `MBEventKit`). `row = EventRows.row(EventFacts(message: m), state: e.state)`; return nil when `MBEventCatalog.spec(row).level == .alarm` (that question is asked by the alarm). Else start from `.plain` and set, by row (the "Question look" of each family package):
     - `poachAttempt`: `lead = .portraitWithCrest(m.inboxFace(e).map { .face($0) }, crest: logo(rival))` (`logo(_ name)` = `ArtLibrary.logoKey(for: name).map { MBArtKey.cell(sheet: "logos", cell: $0) }`; `rival` as 5-4 step 3).
     - `breakdown`, `premisesDamage`: `lead = .picture(premises picture of m.companyID)` (`.cell(sheet: "premises", cell: ArtLibrary.premisesKey(kind: e.data.catalog[co.type]?.premisesKind, squareMetres: nil, variant: co.id))`); feel `.crack`, sound `.crack`.
     - `lawsuit`: `lead = .glyph(.gavel)`; feel `.gavel`, sound `.gavel`.
     - `offerReceived`, `contractOffer`, `rivalPriceCut`, `rivalGroupMove`: `lead = .crest(logo(party), greyed: false)` (party as 5-5 step 1 and 5-9 steps 2 and 4).
     - `stormComing`: `lead = .glyph(.storm)`; `band = "moment.storm"` when `MBEventCatalog.paintingExists`; feel `.rumble`, sound `.thunder`.
     - `countryEvent`: `lead = .glyph(.globe)`; feel `.rumble`, sound `.thunder`.
     - `shareholderQuestion`: `lead = .glyph(.boardTable)`.
     - `decisionStrategic`: `goldEdge = true`.
     - `decisionFollowUp`: `caption = "Follow-up"`.
     - `decisionPack`: `caption` = the sentence of the body that contains "insur" (case-insensitive), removed from `intro`; nil when none.
     - `decisionFiller`: `feel = nil`, `sound = nil` (4-F's `isQuiet` already drops the ring and the rank).
     - `decisionMisconduct`: `intro` = the body before the first `"1) "`; `lines[i]` = the text after `"<i+1>) "` up to the next `"<i+2>) "` or the end, trimmed (`Events/Misconduct.swift:257-262` writes them in one paragraph).
  3. `DecisionCards.swift` (4-F): `DecisionCardSummary` gains `look: MBDecisionLook` (set in `make` with `MBDecisionEvents.decisionLook(m, e) ?? .plain`); `question` uses `look.intro` in place of the body when set; `homeDecisions(_:)` drops every message whose `decisionLook` is nil (an alarm asks it).
  4. `MBDecisionCard.swift` (4-F): row 1 draws `look.lead` when set (at 56 pt: `.picture` as `MBArt` 56 clipped to `MB.Radius.slot`; `.glyph` in a 56 pt `mbWell` circle in the family tone; `.crest` as `MBCrestWell(size: .s44)` centred in 56 pt; `.portraitWithCrest` as `MBPortrait(size: .m)` with the crest at 28 pt overlapping its top-right by 10 pt), else 4-F's sender portrait; the expiry ring moves to a 28 pt `MBRingGauge(style: .thinning)` at the lead's bottom-right when the lead is not a portrait. `look.caption` in `micro` `MB.inkFaint` above the question. Edge `MB.brassEdge` when `look.goldEdge || summary.isStrategic`. `look.band` as an `MBPictureBand` (height 84) above row 1. Under each chip, `look.lines[index]` in `caption` `MB.inkSoft` (chips stack vertically, full width, when any line exists). Poach pull: with a `.portraitWithCrest` lead, 400 ms after the card appears the crest's offset x runs 0, −6, 0, −6, 0 over 0.8 s (`keyframeAnimator`) and the portrait's rotation 0, 3, 0, 3, 0 degrees; Reduce Motion: none.
  5. `HomeView.swift` (4-H): find the line that plays `cardLand` when the grid gains a card (`grep -n "cardLand" Features/Home/HomeView.swift`). Restrict it to ids starting with `decision.`, and play `look.feel` / `look.sound` of that decision's summary (nil plays nothing). Event cards play their own cue from `MBEventCenter.post`. If the grep prints nothing, add nothing.
  6. (The answer path itself, `announceDecision`, is rewired in 5-W step 6, after the router exists.)
  7. `build` for the owned rows:
     - `decisionAnswered` (source `.answer(m, label, a, _)`): toast; title `label`; text `a.lines.joined(separator: " ")` (`.tidyMoney`); `tone = a.good ? .good : .bad`; amount `a.cashChange` when `abs(a.cashChange) >= 0.5` with home currency; `link = a.link?.route` (4-C's `DecisionLink.route`); `messageID = m.id`; feel and sound `outcomeGood` or `outcomeBad`; `face = MBEventKit.face(of: m, ctx)`.
     - `decisionExpired` (note): the message named by `EventRows.expiredTitle(note)` with the note's company id; when it exists and `ctx.engine.decisionChannel(m) == .home`, return nil (4-I folds the Home card); else card, tone `.bad`, `lead = .glyph(.question)`, title "No answer in time", text the note, feel and sound `outcomeBad`, `action = .message(m.id)` when found.
     - `managerHandled` (message): toast, tone `.info`; text the body ("<manager> chose: <answer>."); `face = MBEventKit.face(of: m, ctx)`.
     - `playerNotice`, `actionRefused` (source `.notice(title, text, tone, link)`): toast; title, text; `tone = MBEvent.Tone(store: tone)`; `link`.
     - `lockedNotice` (source `.locked(title, text)`): toast; title; text the first line of `text`; tone `.info`; no cue.
     - `otherNews` (message or report): toast, tone from the message; text the title; `action = .message(m.id)` when the message is in the inbox.
     - `returnRecap` (source `.recap(title, lines)`): card; title; text `lines.prefix(3).joined(separator: " · ")`; `lead = .glyph(.calendar)`.
     - `saveError`, `moreUpdates`, `alsoToday`: nil (the sheet and the center draw them).
     - Decision rows `decisionCompany` to `decisionFollowUp`: nil (stage 4's card).
  8. `MBErrorSheet.swift` (NEW): `struct MBErrorSheet: View { let title: String; let text: String; let canRetry: Bool; let onRetry: () -> Void; let onClose: () -> Void }`: an `.fit` `mbSheet` body: `MBIconView(.warning)` 28 pt in a 64 pt `mbWell` circle, `text` in `body`, footer `MBPrimaryButtonStyle(.regular)` "Try again" (when `canRetry`, identifier `error-retry`) and `MBQuietButtonStyle` "Close" (identifier `error-ok`); `onAppear` plays `refuse` / `refuse`. 5-W mounts it.
  9. `samples`: one per owned row except `saveError` (gallery opens the sheet through `store.errorText`, 5-Q), plus `decisionAnswered.good` and `decisionAnswered.bad`.
- Beats: answered elsewhere (Inbox, a link): the toast per 5-C with `outcomeGood` or `outcomeBad` at 0. On Home the fold is 4-F's. Error sheet: `sheetIn`, `refuse` / `refuse` when it settles.
- Reduce Motion: toasts fade; the fold is 4-F's cross-fade; the poach pull is off.
- Do not: show "Done" or a green mark for a bad result; play one cue for every answer; show a question as a toast or an event card; open a sheet to report a result (only the error sheet is a sheet).
- Bugs to fix in passing: `Features/Root/GamePopups.swift:161` the green "Done" for every result; `Features/Root/DecisionAnswerKit.swift:82` `Haptics.success()` whatever happened (4-C removed the haptic; the tone is fixed here); `Features/Home/HomeDecisionButtons.swift:16` and `Features/Root/GamePopups.swift:196` gave one message two tones; `Events/DailyBeat.swift:73` filler indistinguishable from a real question; `Events/Misconduct.swift:257-262` numbered options in one paragraph; `Events/EventEngine.swift:290-321` expiry only a report line (map D.22).
- Proof: still `S5-misconduct` (`gallery-decision-misconduct` from 5-Q: a decision card built from a sample `Message` with the misconduct body): three stacked chips each with its own line; clip `testS5_15_AnswerBad` (`ev.decisionAnswered.bad` from the Inbox): a red-dot toast with `outcomeBad`.
- Size: L

---

### 5-R. The router

- Goal: one function turns any source (a message, a report line, a celebration, an unlock, a payment, a cash change, a weather warning, an answer, a notice) into the one presentation its row names.
- Files:
  - Create: `Design/Events/MBEventRouter.swift`, `native/App/LedgerTests/EventRouterTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B, 5-1 to 5-15. `@MainActor enum MBEventRouter`.
  2. `static func event(for src: MBEventSource, _ ctx: MBEventContext) -> MBEvent?`:
     - Row: `.message(m)` → `EventRows.row(EventFacts(message: m), state: ctx.engine.state)`; `.journal(j)`: a `.message` entry whose route is not `.report` is looked up in the inbox (`MBEventKit.message(j.messageID, ctx)`) and treated as `.message(m)` when found; otherwise `EventRows.row(EventFacts(journal: j), state:)`; `.celebration(c)` → `EventRows.row(celebration: c)`; `.unlock(p)` → `p.companyID == 0 ? .featureUnlocked : .companyFeatureUnlocked`; `.payment` → `.bigPayment`; `.cash` → `.cashLow`; `.weather` → `.bigWeatherWarning`; `.answer` → `.decisionAnswered`; `.notice(_, _, tone, _)` → `tone == "bad" || tone == "warn" ? .actionRefused : .playerNotice`; `.locked` → `.lockedNotice`; `.luxury` → `.luxuryAcquired`; `.recap` → `.returnRecap`.
     - Return nil when the row is `.silent`; when the source is an open question (`status == "open"` and options) and `MBEventCatalog.spec(row).level != .alarm` (stage 4's decision card shows it); when `ctx.phase == .restore` and the spec's level is not `.alarm`.
     - Dispatch in this order, first non-nil wins: `MBMoneyInEvents`, `MBMoneyOutEvents`, `MBPeopleJoinEvents`, `MBPeopleLeaveEvents`, `MBDealSignedEvents`, `MBDealLostEvents`, `MBBreakEvents`, `MBLawEvents`, `MBRivalEvents`, `MBWeatherEvents`, `MBEconomyEvents`, `MBBoardEvents`, `MBRewardEvents`, `MBDebtEvents`, `MBDecisionEvents`, each `.build(row, src, ctx)`.
     - When every builder returns nil and the spec's `drawn` is `.toast`, `.eventCard` or `.alarm`: a generic event from `MBEventKit.base(row, ...)` with title and text from the source (message title and `firstSentence(body)`; a note's text as text), `companyID`, and, for an alarm, `alarm = MBAlarmContent(glyph: spec.glyph ?? spec.family.glyph, cost: nil, costSuffix: nil, paragraph: text, ring: nil, portraits: [], tally: nil, seal: nil, picture: nil)` and one "Understood" choice. Otherwise nil.
  3. `static func events(_ entries: [JournalEntry], _ ctx: MBEventContext) -> [MBEvent]`: `event(for: .journal($0), ctx)` for each, oldest first, dropping a second event with the same id.
  4. `static func answerEvents(message m: Message, label: String, answer a: DecisionAnswer, contractsBefore: Set<Int>, _ ctx: MBEventContext) -> [MBEvent]`: the `decisionAnswered` event (only when the answer came from outside Home: the caller says so by passing a non-empty `label`), then one `contractSigned` event per id in `Set(ctx.engine.volumeContracts(companyID: m.companyID).map(\.id)).subtracting(contractsBefore)` (`MBDealSignedEvents.build(.contractSigned, .answer(m, label: label, answer: a, newContractIDs: [id]), ctx)`).
  5. `static var samples: [MBEventSample]`: the `samples` of the 15 family enums, in dispatch order.
  6. `EventRouterTests.swift` (NEW, `@MainActor`): on a `GameStore()` with `store.newGame(name: "Route", countryCode: "UK")`:
     - `testEveryRowHasASpec`: `MBEventCatalog.spec` for every `EventRow.allCases` (no crash) and `level` matches the 10.4 table for ten spot rows (`companySold` moment, `strike` alarm, `rivalOpens` card, `marketEvent` toast, `courtLost` alarm, `courtWon` card, `trophy` moment, `profitStreak` card, `careerGoal` toast, `stormDamage` alarm).
     - `testEverySampleIsComplete`: every sample's `make()` has a non-empty `title` or `text`; every `.moment` sample has `moment` or `layout`; every `.alarm` sample has `alarm`; every row of `EventRow.allCases` except `silent`, `otherNews`, `moreUpdates`, `alsoToday`, `saveError` has a sample.
     - `testOpenQuestionIsNotPosted`: a message built with `status: "open"` and two options from "Albion Ltd" gives nil; the same with `ev: "p_fire_small"` gives an `.alarm` whose `choices.count == 2`.
     - `testRestoreKeepsOnlyAlarms`: phase `.restore` with a `goodAutoEvent` message gives nil, with an `aboutToBeSold` message gives the alarm.
     - `testSoldNoteUsesTheSaleID`: a showcase company set to `.sold` and a note "Sold <name> for £1,000 to Buyer." gives id `"sold-<id>-<week>"`.
     - `testAWeekOfJournalRoutes`: seven `store.engine` days through `DayCompute.run`, `events(_:)` on each journal: no crash, and at least one event.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: post from the router (it returns values; 5-W posts); read `GameStore`; parse bodies for the row (5-A2 decides the row).
- Bugs to fix in passing: `Core/GameStore.swift:666-673` (30 Nov) and DESIGN.md 10.1: the routes `report` and `drop` meant "show nothing"; now every row is shown at its level or named `silent` on purpose.
- Proof: `EventRouterTests` green in the CI unit-test job.
- Size: M

---

### 5-W. Wiring: the store posts everything through the router

- Goal: every message, celebration, unlock, notice and cash change reaches the player through the four levels, alarms survive a quit, and nothing else draws an event.
- Files:
  - Create: `Core/GameStore+Events.swift`
  - Change: `Core/GameStore.swift`, `Core/GameStore+DayTurn.swift` (4-E), `Design/UnlockKit.swift`, `Design/ScreenKit.swift`, `Features/Root/RootView.swift`, `Features/Root/GamePopups.swift` (the `error` registration line only), `Features/Root/DecisionAnswerKit.swift`, `Features/Home/MorningCardHost.swift` (4-G), `Features/Reports/RecapScreen.swift` (4-J), `Features/Home/DecisionCards.swift` (4-F; `applyOnCard` only)
  - Delete: none
- Build:
  1. Requires 5-R and 5-C to 5-G. `GameStore+Events.swift` (NEW), `extension GameStore`:
     - `func eventContext(_ phase: MBEventPhase, netWorthBefore: Double? = nil) -> MBEventContext?`: nil without an engine; `netWorthBefore ?? engine.dayHistory.netWorth.last ?? 0`.
     - `func post(_ e: MBEvent?)`: nil does nothing; drops `.marketEvent` while `path(for: tab).last == .app(.market)` and `.meetingResult` while `path(for: tab).last` is `.entity(_, .board)`; else `events.post(e)`.
     - `func drainJournal(_ phase: MBEventPhase, netWorthBefore: Double)`: `guard var e = engine, !e.journalIsEmpty, let ctx0 = eventContext(phase, netWorthBefore: netWorthBefore) else { return }`; `let list = e.takeJournal()`; `engine = e`; build with a context on the new engine (`MBEventContext(engine: e, phase: phase, netWorthBefore: netWorthBefore)`); `MBEventRouter.events(list, ctx).forEach(post)`. No save here (the caller saves).
     - `func postAnswer(message m: Message, label: String, answer a: DecisionAnswer, contractsBefore: Set<Int>)` and `func postAnswerExtras(message m: Message, answer a: DecisionAnswer, contractsBefore: Set<Int>)` (the second passes `label: ""`, so only contract moments): `MBEventRouter.answerEvents(...)` then `post` each.
     - `func perform(_ a: MBEventAction, alarm: MBEvent? = nil)`: `.answer(id, option)`: `let m = engine?.state.inbox.first { $0.id == id }`; `let before = Set(engine?.volumeContracts(companyID: m?.companyID ?? 0).map(\.id) ?? [])`; `let r = act { $0.answerDecision(messageID: id, option: option) }`; when `r?.applied == true` and `m != nil`, `postAnswer(message: m, label: engine.displayText(m.options[option]["l"].string, companyID: m.companyID), answer: r, contractsBefore: before)`; `.route(r)` → `push(r)`; `.company(id, s)` → `openCompany(id, section: s)`; `.groupEntity(c, s)` → `openGroupEntity(companyID: c, section: s)`; `.bank(t)` → `openBank(.personal, tab: t)`; `.message(id)` → `openMessage(id)`; `.app(x)` → `openApp(x)`; `.unlock(p)` → `goToUnlock(p)`; `.dismiss` → nothing. Then, when `alarm?.messageID` is set: `act { $0.markAlertShown(messageID: id) }`.
     - `func refreshCashStage(posting: Bool)`: `let s: MBCashStage = e.state.cash < 0 ? .critical : (e.cashIsTight ? .low : .ok)`; when `posting && s.rawValue > events.cashStage.rawValue`, `post(MBEventRouter.event(for: .cash(s), ctx))`; `events.setCashStage(s)`.
     - `func postWeatherWarnings()`: for each `e.bigWeatherWarnings()` whose id `"wx-\(w.countryCode)-\(w.week)-\(w.kind)"` is not in `postedWeather`, insert it and post `.weather(w)`.
     - `func postUnlocks()`: for each `e.pendingUnlocks()` and each `e.pendingNotices()` (the two loops of `queueUnlocks`/`queueNotices`, `Design/UnlockKit.swift:20-35`, building the same `UnlockPrompt`), post `.unlock(p)` and mark it shown at once on a local copy (`e.markNoticeSeen(id:)` or `e.markUnlockShown(id:companyID:)`), then `engine = e` once (not through `act`, which calls back into this).
     - `func postCelebrations(_ list: [Celebration])`: `post(MBEventRouter.event(for: .celebration(c), ctx))` for each.
     - `func restoreEvents()`: on a loaded game: `events.resetAll()`; `events.saveKey = GameStore.saveID(e.state)`; `drainJournal(.restore, netWorthBefore: 0)`; for each inbox message with `!m.alertShown && m.week >= e.state.week - 1`, post `MBEventRouter.event(for: .message(m), ctx(.restore))`; for each `events.storedAlarms()` post `MBEvent(id: a.id, level: .alarm, family: MBEventCatalog.spec(row).family, title: a.title, text: a.text, amount: a.amount, currencyCode: home code, companyID: a.companyID)` with `row`, `alarm = MBAlarmContent(glyph: spec.glyph ?? family.glyph, cost: a.amount, costSuffix: nil, paragraph: a.text, ...)`, one "Understood" choice and `persists = true`; `refreshCashStage(posting: false)`; `postedWeather = []`.
  2. `GameStore.swift`:
     - NEW `@ObservationIgnored var postedWeather: Set<String> = []`, `@ObservationIgnored var errorIsSave = false`.
     - `act`: after `engine = e`, `drainJournal(.action, netWorthBefore: <e.dayHistory.netWorth.last before the body ran>)`, `refreshCashStage(posting: true)`; replace `queueNotices()` with `postUnlocks()`.
     - 3-D's `applyDay(_:)` (as 4-E left it): right after `engine = r.engine`: `drainJournal(.day, netWorthBefore: r.nwBefore ?? 0)`; delete `report(r.outcome.newMessages)` and `func report(_:)`; replace `celebrationQueue.append(contentsOf: r.celebrations)` with `postCelebrations(r.celebrations)`; replace `queueNotices()` and `if r.outcome.completedWeek { queueUnlocks() }` with `postUnlocks()`; add `postWeatherWarnings()` and `refreshCashStage(posting: true)`; when `r.outcome.gameOver`, call `startGameOver()` (5-K; until 5-K lands, nothing). Everything posted here arrives while `events.isHolding` (4-E), so the center buffers it (DESIGN.md 10.2).
     - `refreshPending()`: replace `celebrationQueue.append(contentsOf: taken)` with `postCelebrations(taken)`; replace `queueNotices()`/`queueUnlocks()` with `postUnlocks()`.
     - `nextDay()` guard: replace `celebrationQueue.isEmpty, unlockQueue.isEmpty` with `!events.alarmPending, events.stage == nil`.
     - `tell(_:_:tone:)` (4-C): set `row = (tone == "bad" || tone == "warn") ? .actionRefused : .playerNotice` on the event before posting; `show(_:tone:)` the same.
     - `tellLocked(_:reason:)`, `tellTabLocked(_:reason:)`: build the same title and text, then `post(MBEventRouter.event(for: .locked(title: ..., text: ...), ctx))` instead of `notices.append`.
     - `tellLuxury(name:price:)` becomes `tellLuxury(name: String, price: String, itemID: String? = nil)` posting `.luxury(name:price:itemID:)`; at each call site (`grep -rn "tellLuxury(" native/App/Ledger`) pass the luxury item's id where one is in scope.
     - `showReturnRecap()`: replace the guard terms `notices.isEmpty, outcomes.isEmpty` (and any `recap == nil` from 4-O) with `events.stage == nil, recap == nil`; post `.recap(title: recap.title, lines: recap.lines)` instead of appending a styled `Toast`.
     - `writer?.onFailure` (line 260): `{ [weak self] m in self?.errorIsSave = true; self?.errorText = m }`; every other `errorText =` assignment sets `errorIsSave = false` first.
     - `answer(_:option:)` (line 642): delete `Haptics.success()`.
     - `loadCurrent()`, `loadInitialSave()`, `newGame(...)`, `switchCareer(to:)`, `restoreBackup(text:)` (wherever the engine is first set for a game; `grep -n "engine = " Core/GameStore.swift` and take the ones in those functions): after the engine is set, call `restoreEvents()`.
     - `quitToMenu()` and `resetNavigation()`: `events.resetAll()`.
     - `calmDown()` (0-C1): add `events.resetAll()` and `if var e = engine { _ = e.takeJournal(); engine = e }`.
     - `calmMoment` (line 565): replace `unlockQueue.isEmpty` with `events.stage == nil`.
  3. `Design/ScreenKit.swift:86-88` `popupOpen`: replace `!celebrationQueue.isEmpty` with `events.stage != nil`. `holdsHomeFigures` (4-E, `GameStore+DayTurn.swift`): replace `!celebrationQueue.isEmpty || !unlockQueue.isEmpty` with `events.stage != nil`. `Design/UnlockKit.swift`: `queueUnlocks` and `queueNotices` become one-line calls to `postUnlocks()`; `unlockReady` returns nil (5-X deletes it).
  4. `GameStore+DayTurn.swift` (4-E): in `finishDayTurn()`, replace 4-H's payment-card post with `if let p = turnPayload?.result.payment, let ctx = eventContext(.day) { post(MBEventRouter.event(for: .payment(amount: p.amount, from: p.from, companyID: 0), ctx)) }` placed before `events.endHold()`; replace 4-J's recap `goals` fill from `celebrationQueue` with the titles of `held` toasts whose `row` is `.careerGoal` or `.ladderGoal`.
  5. `Features/Home/MorningCardHost.swift` (4-G): the overlay shows only when `!store.events.alarmPending` as well (the morning card follows the last alarm, DESIGN.md 10.2). `Features/Reports/RecapScreen.swift` (4-J): `RecapHost`'s `store.redAlerts.isEmpty` becomes `!store.events.alarmPending`.
  6. Answers:
     - `DecisionCards.swift` (4-F), `DecisionAnswering.applyOnCard`: capture `let before = Set(store.engine?.volumeContracts(companyID: m.companyID).map(\.id) ?? [])` before the `act`; after a good apply call `store.postAnswerExtras(message: m, answer: a, contractsBefore: before)` (contract moments only; the card's fold is the answer).
     - `DecisionAnswerKit.swift`: `announceDecision(label:answer:)` becomes `announceDecision(label: String, answer: DecisionAnswer?, message: Message?, contractsBefore: Set<Int> = [])`: not applied: `tell("Not applied", "That answer could not be applied: the message is no longer open.", tone: "warn")`; applied with a message: `postAnswer(message: m, label: label, answer: a, contractsBefore: contractsBefore)`; applied without one: `post` a `decisionAnswered` toast built from `.notice(title: label, text: a.lines.joined(separator: " "), tone: a.good ? "good" : "bad", link: a.link?.route)`. Update every call site (`grep -rn "announceDecision(" native/App/Ledger`): pass the message being answered and the contract ids captured before its `act`.
  7. `RootView.swift`:
     - Directly above 4-C's `.overlay(alignment: .top) { MBToastHost() }`, add `.overlay { MBMomentStage() }` and `.overlay { MBAlarmStage() }` (so toasts, which never show while a stage is up, stay on top for the sheet case).
     - Error sheet: delete the `.hostedPopup(key: "error", ...)` line from `PopupLayer.body` in `GamePopups.swift` (5-X deletes the `ErrorPopup` view) and add to `RootView` `.mbSheet(isPresented: Binding(get: { store.errorText != nil }, set: { if !$0 { store.errorText = nil } }), title: store.errorIsSave ? "Not saved" : "Could not open", detent: .fit) { MBErrorSheet(title: ..., text: store.errorText ?? "", canRetry: store.errorIsSave, onRetry: { store.errorText = nil; store.saveNow() }, onClose: { store.errorText = nil }) }`.
     - Task tracking: `.onChange(of: popups.hasVisible, initial: true) { _, open in if open { store.events.beginTask("sheet") } else { store.events.endTask("sheet") } }` (`popups` is the root `PopupHost`; sheets and confirms register there).
     - Home: `.onChange(of: store.tab == .company && store.depth(.company) == 0, initial: true) { _, home in store.events.onHome = home }`.
     - `.onChange(of: store.events.stage?.id) { _, id in if id == nil { store.requestRatingIfDue() } }` (the rating ask used to follow a dismissed celebration or notice).
     - `PhoneShell`'s `MBTabBar` (2-I): `badges: [.phone: store.waitingCount, .company: store.events.homeBadge]`.
- Beats: none of its own (the containers own them).
- Reduce Motion: not applicable.
- Do not: post from a view's `body`; call `act` inside `postUnlocks` (it would recurse); post the same weather warning twice; save inside `drainJournal`; keep any write to `redAlerts`, `celebrationQueue`, `unlockQueue` or `notices` (5-X deletes them).
- Bugs to fix in passing: `Core/GameStore.swift:594-598` (30 Nov) alerts queued in memory only and never marked shown (now marked by `perform` and restored by `restoreEvents`); `Core/GameStore.swift:181` the return recap blocked by notices; `Core/GameStore.swift:644` `Haptics.success()` for every Inbox answer; `Core/GameStore.swift:666-673` `show` dropping messages (4-C posted them; the row is set here).
- Proof: clip `testS5_W_DayWithAlarm` (`-ui-event ev.dayAlarm`, 5-Q: plays a day on which the showcase company is made insolvent first): the day turn, then the alarm at about 1.40 s, then, after `alert-continue`, the morning card; a relaunch before tapping shows the alarm again (second launch in the same test, `testS5_W_AlarmSurvivesRelaunch`).
- Size: L

---

### 5-K. Game over

- Goal: the end of a career is a transition: the dashboard powers down card by card, the final net worth travels to the centre and rolls to rest, then the career summary rises with New career.
- Files:
  - Create: none
  - Change: `Features/Root/GameOverView.swift` (rewrite whole file), `Features/Root/RootView.swift`, `Features/Home/HomeCards.swift` (4-H; the net worth card's frame only), `Core/GameStore+Events.swift` (5-W), `Core/GameStore.swift` (two stored properties)
  - Delete: none
- Build:
  1. Requires 5-W and 5-G. `GameStore.swift`: NEW `var gameOverShown = false` (observed) and `var gameOverPreview = false`.
  2. `GameStore+Events.swift`: `var showsGameOverPage: Bool { (gameOverShown && (engine?.state.isGameOver == true || gameOverPreview)) || TestHooks.shared.showGameOver }`; `func startGameOver()`: `selectTab(.company)`; `popToRoot(.company)`; `events.beginGameOver()`; `MBHaptics.play(.powerDown)`; `MBSound.play(.powerDown)`; `gameOverShown = false`. `func previewGameOver()` (gallery only): `gameOverPreview = true` then `startGameOver()`. `restoreEvents()` sets `gameOverShown = true` when the loaded game is already over (no replay on launch). `quitToMenu()` sets both flags false.
  3. `HomeCards.swift` (4-H), `NetWorthCard`: `.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { store.events.heroFrame = $0 }` (the card reads `@Environment(GameStore.self)` only inside this closure).
  4. `RootView.swift`: the game branch becomes `if let e = store.engine { if store.showsGameOverPage { GameOverView(engine: e).transition(.opacity) } else { GameShell() } }` (stage 0 put `TestHooks.shared.showGameOver` into that condition; it is inside `showsGameOverPage` now); add `.overlay { if store.events.gameOverStarted != nil && !store.gameOverShown { MBGameOverStage() } }` above the alarm stage.
  5. `GameOverView.swift` (rewrite). Two views:
     - `struct MBGameOverStage: View` (the transition, over the powered-down Home): reads `store.events.heroFrame`, `store.engine`. Final worth `endWorth` = `over["nw"]` when present, else `engine.netWorth.total` (as today, `GameOverView.swift:20`). A copy of the net worth figure (`MBRollingFigure(value: shown, currency:, role: .heroFigure, kind: .amount, feedback: false)` with the label "Net worth" `caption` above it) is placed at `heroFrame` at 0.90 s, then moves to the screen centre and scales to `displayFigure` size on `MBMotion.zoom`; at 1.32 s `shown` rolls from the last net worth on Home (`engine.dayHistory.netWorth.last`) to `endWorth` over 1.4 s `easeOut`, tinted `MB.loss` when negative; at 2.72 s `figureLand` haptic and sound; at 2.80 s `withAnimation(MBMotion.enter) { store.gameOverShown = true }` (RootView swaps to the summary with its `cardIn`). The stage's ground is clear (Home stays visible, dimmed by 5-G).
     - `struct GameOverView: View` (the career summary; same name and `init(engine:)` so stage 6's line keeps compiling): `MBGround` behind; the painting `moment.gameover` at the top when it exists (`MBArt(.painting(...))`, opacity 0.45, masked clear from 40% to 70% of its height); content in `MBScroll` with `MB.Space.page` margins, max width 560: `MBTag(text: "Career ended · " + GameCalendar.dateString(week: endWeek))`; "The ledger is closed" in `momentTitle` (keep this exact text: tours wait for it); the final worth as `MBRollingFigure(value: endWorth, role: .displayFigure, kind: .amount, start: arrivedFromStage ? .value(endWorth) : .zero, duration: 1.4, feedback: false)` (from the stage it is already at rest; opened cold it rolls as 2-E made it); "\(name)'s net worth at the end" `caption`; the reason line (`body` `MB.inkSoft`, today's two sentences). Then cards, each `mbCard` and entering with `cardIn` through `mbStagger(i)`: "The run" (three figures in a row: Lasted, Ended, Best net worth, each `caption` label over `cardFigure`); "Companies" (the outcome bar of today's `outcomeBar`, colours `MB.gain`, `MB.inkSoft`, `MB.loss`, growing on `MBMotion.gauge`; then Standing, Sold, Went bust); "Over the whole run" (one `MBRow` per line of today's `totalsGroup`, with `MBIconView` leads `.team`, `.document`, `.coinIn`, `.bank`, `.trophy`); the trophy strip (up to 6 `MBArt(.cell(sheet: "trophies", cell: ArtLibrary.trophyKey(id:group:)))` 40 pt circles with a 1.5 pt `MB.brass` ring, popping in with `crestPop`). Footer pinned above the safe area: "This career starts again from zero." `caption` `MB.inkFaint`, then `Button("New career")` with `MBPrimaryButtonStyle(.large)`, identifier `game-over-start` (kept), action `store.quitToMenu()` (stage 6 makes it async).
     - Accessibility: the summary is a normal scroll; announcement "Career over. Final net worth <spoken>." when the summary appears.
  6. Delete the old `playEntrance()` loop with `Task.sleep` (`GameOverView.swift:149-158`).
- Beats (from the day that ends the career; 4-E's turn has finished):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | toasts, cards and queues cleared; Home's cards dim bottom to top, 90 ms apart, each `saturation` to 0 and `brightness` −0.5 in 0.25 s (5-G) | `powerDown` (one pattern spanning the cards) | `powerDown` |
  | 900 | the net worth card fades out; its figure's copy appears in place | none | none |
  | 900 to 1,320 | the copy travels to the centre and grows (`MBMotion.zoom`) | none | none |
  | 1,320 to 2,720 | the figure rolls to the final net worth (1.4 s `easeOut`) | none | none |
  | 2,720 | it rests | `figureLand` | `figureLand` |
  | 2,800 | the summary rises (`cardIn`), its cards 35 ms apart | none | none |
  | about 3,200 | settled; New career is reachable | none | none |

- Reduce Motion: every card dims together in 0.3 s; the copy appears at the centre with a 0.15 s fade showing the final value; `figureLand` at 0.45 s; the summary fades in at 0.6 s. Haptics and sounds kept.
- Do not: cut from the game to the page in one frame; replay the sequence on a launch into a finished career; use a "CLOSED" stamp or a closing ledger cover (no paper, decision 5.5 chose the power-down); keep a `Task.sleep` loop for the rows.
- Bugs to fix in passing: `Features/Root/RootView.swift:23` the plain `if/else` switch (map F); `Features/Root/GameOverView.swift:29` the final worth did not roll (stage 2 fixed the roll; the transition is here); `Core/GameStore.swift:487` `Haptics.failure()` at game over (now `powerDown`).
- Proof: clip `testS5_K_GameOver` (`-ui-event ev.gameOver`, which calls `previewGameOver()` on the showcase, `-ui-slow 4`, window 16 s): cards dim from the bottom up, the figure travels to the centre and rolls, the summary rises; `testS5_K_GameOverReduced`; the stage 0 screenshot `K01-game-over` still finds "The ledger is closed" and `game-over-start`.
- Size: M

---

### 5-X. Remove what the four levels replaced

- Goal: one way to tell the player that something happened; the old popups, queues and their identifiers are gone.
- Files:
  - Delete: none (types are removed from shared files)
  - Change: `Core/GameStore.swift`, `Core/GameStore+Popups.swift`, `Features/Root/GamePopups.swift`, `Features/Reports/ReportPrompt.swift`, `Design/Celebration.swift`, `Design/UnlockKit.swift`, `Design/MotionFinance.swift`, `Core/PhoneAlerts.swift`, `native/App/LedgerUITests/FeatureToursFlows.swift`, `native/App/LedgerUITests/FeatureToursKit.swift`, `native/App/LedgerUITests/PopupShotsTests.swift`, `native/App/LedgerUITests/ScreenShotsApps.swift`, `native/App/LedgerUITests/ScreenShotsTests.swift`, `native/App/LedgerUITests/FeatureToursCompany.swift`
  - Create: none
- Build:
  1. Requires 5-W. Before each deletion run `grep -rn "<name>" native/App/Ledger`; it must list only the definition and lines this package removes. If another reader remains, change that reader as written here or stop and report it.
  2. `GamePopups.swift`: delete the registrations for `error`, `decision-`, `alert-`, `notice-`, `celebration-` and `unlockRegistration` from `PopupLayer.body` (keep `.groupReviewPopup(store)` and `.homePopups(store)`), and delete `ErrorPopup`, `NoticePopup`, `DecisionPopup`, `RedAlertPopup`. Keep `DecisionAnswering` (4-F and 5-15 use it).
  3. `GameStore.swift`: delete `struct Toast`, `notices`, `toast`, `redAlerts`, `dismissRedAlert()`, `dismissNotice()`, `celebrationQueue`, `dismissCelebration()`, `unlockQueue`, `decisionPopup`; `go(popup:)` (line 751): the `.openMessage(id)` branch becomes `openMessage(id)` (the Inbox answers in place, 4-N); `resetNavigation()`: drop the deleted names; `phoneAlerts` (line 969).
  4. `GameStore+Popups.swift`: delete `homeAlert`, `dismissHomeAlert`, the `home-alert-` registration, `HomeAlertPopup`; delete `homePopups(_:)` when it registers nothing (and its call in `PopupLayer`).
  5. `ReportPrompt.swift`: delete `CelebrationPopup` and `GoalCheckMark` (4-J left them). `Celebration.swift`: delete `FullScreenCelebration` (5-13 moved `rollParts`); keep `ConfettiBurst` and `ConfettiPiece` (the Store's box reveal, `Features/Store/BoxView.swift:425`, and `Design/CenterSheet.swift:224` still use them; stage 9 decides). `UnlockKit.swift`: delete `UnlockPopup`, `unlockReady`, `dismissUnlock(_:)` (keep `goToUnlock`, `openUnlockTarget`, `noticeAction`, `UnlockPrompt`, `LockedBlock`, `ThinProgress`); `goToUnlock` no longer calls `dismissUnlock` (5-W marks unlocks shown when posted). `MotionFinance.swift`: delete `GoldReveal` and `GoldRingMark` when the grep shows no caller.
  6. `PhoneAlerts.swift`: delete `struct PhoneAlert` and `enum PhoneAlerts` (lines 6-36); keep `Reminders`.
  7. UI tests (identifiers that no longer exist): in `FeatureToursKit.swift:105-109` remove `notice-ok`, `outcome-ok`, `unlock-skip`, `recap-ok`, `locked-ok` from `popupIDs` and `closeIDs` and add `alarm-choice-0`; in `FeatureToursFlows.swift:13` the same; at `:126-127`, `:140`, `:154-156` replace the wait for `outcome-ok` with a wait for `event-toast` (`find(wait: 3, { $0.id == "event-toast" })?.label`) or, when the answer was on Home, for the decision card's folded line; no `closePopup` is needed for a toast. `FeatureToursCompany.swift:56`, `ScreenShotsApps.swift:73`, `ScreenShotsTests.swift:9`: drop the removed ids from their lists. `PopupShotsTests.swift:26`: drop `outcome-ok`, `unlock-skip`; `:84` keeps `celebration-dismiss` (the moment's Continue); `:88` (unlock) waits for `event-card` instead of `unlock-go`/`unlock-skip`; `:92` keeps `alert-continue` and `error-ok`.
- Beats: none.
- Reduce Motion: not applicable.
- Do not: delete `ConfettiBurst` (stage 9's box); delete `PopupLayer`, `PopupHost` or `PopupQueue` (sheets and confirms still register there, stage 2); delete `DecisionAnswering`.
- Bugs to fix in passing: map F: `phoneAlerts` built and never shown (`Core/GameStore.swift:969`, `Core/PhoneAlerts.swift:17-35`); `Features/Root/GamePopups.swift:55-67` the error card titled "Something went wrong" for a failed save.
- Proof: CI `which=launch` green; `grep -rn "RedAlertPopup\|HomeAlertPopup\|NoticePopup\|CelebrationPopup\|UnlockPopup\|FullScreenCelebration\|ErrorPopup\|DecisionPopup\|celebrationQueue\|redAlerts\|unlockQueue" native/App/Ledger` prints nothing; one `which=screens` run with no `SKIPPED-` file in sets D and K.
- Size: M

---

### 5-Q. Gallery rows, test hooks and the proof clips

- Goal: every row of the event table can be played on demand in the hidden gallery and on CI, at any speed, with Reduce Motion on or off.
- Files:
  - Create: `Features/Gallery/EventGallery.swift`
  - Change (append only): `Features/Gallery/GalleryCatalog.swift`, `Core/TestHookRunner.swift`, `native/App/LedgerUITests/FilmTests.swift`, `native/App/LedgerUITests/film-list.txt`; Create `native/design/polish/proof/stage-5/runs.txt`
  - Delete: none
- Build:
  1. `EventGallery.swift` (NEW): `@MainActor enum EventGallery`:
     - `static var samples: [MBEventSample] { MBEventRouter.samples }`.
     - `static func fire(_ name: String, store: GameStore) -> Bool`: `name` without the `ev.` prefix. Special names: `cashLow.low` and `cashLow.critical`: `store.events.setCashStage(.low / .critical)` then post the sample; `gameOver`: `store.previewGameOver()`; `dayAlarm`: `store.act { e in e.update { s, _, _ in if let i = s.companies.indices.first(where: { s.companies[$0].status.isLive }) { s.companies[i].cash = -9_999_999 } } }` then `store.nextDay()` (the engine's own failure warning then arrives as a real alarm); `saveError`: `store.errorIsSave = true; store.errorText = "The game could not be written to the phone's storage."`. Otherwise the sample with that `name`; rows whose catalog `drawn` is `.inPlace`, `.none` or `.decisionCard` return false (their own screens and stage 4's gallery show them). Posting: `store.events.post(sample.make())`.
     - `gallery-decision-breakdown` content: a `DecisionCardSummary` made with `DecisionCardSummary.make(_:in:)` from a local `Message` (`kind: "decision"`, from the first live company's name, title "A delivery van at <name> breaks down", two options "Repair it" and "Replace it", `ev: "g_break"`, `companyID` that company, `status: "open"`) shown in `MBDecisionCard` inside a `.fit` `mbSheet`; build the `Message` as `GameState.addMessage` does (`Message(raw: [:])`, then set each field).
     - `gallery-decision-misconduct` content: a `DecisionCardSummary` made from a local `Message` (`kind: "decision"`, from "Your accountant", title "An unusual opportunity", body "There is a way to save money. 1) Keep some sales off the books and pay less tax. 2) Report everything and pay in full. 3) Ask an adviser first.", options three labels, `data` `{"id": "m_tax"}`) shown the same way.
  2. `TestHookRunner.swift`: in `runLaunchHooks` and `handle(_:store:ent:)`, an event name with the prefix `ev.` calls `EventGallery.fire(name, store:)` instead of `TestEvent(rawValue:)` (one `if` before the existing lookup, in both places).
  3. `GalleryCatalog.swift`: append section `eventRows` "Event rows": one entry per sample, id `gallery-ev-<sample.name>`, title `"<Level> · <name>"` (Level from the catalog: Toast, Card, Moment, Alarm), `changesGame: false`, `run: { s, _ in _ = EventGallery.fire("ev." + name, store: s) }`; plus `gallery-ev-gameOver`, `gallery-ev-dayAlarm` (`changesGame: true`), `gallery-ev-saveError`, `gallery-decision-misconduct`, `gallery-decision-breakdown`.
  4. `FilmTests.swift` and `film-list.txt` (format `name window slow`), every clip launched by stage 0's `launch([...])` (showcase, `-ui-calm`) and triggered by `url("event?name=ev.<name>")` after `hold(1.5)`; each Reduce Motion clip adds `-ui-reduce-motion YES`:
     - `testS5_C_Toasts 6 4` (three triggers 0.3 s apart: `ev.goodAutoEvent`, `ev.serviceStory`, `ev.supplierChange`)
     - `testS5_E_MomentContract 12 4`, `testS5_E_MomentReduced 4 1` (`ev.contractSigned`)
     - `testS5_F_Alarm 10 4`, `testS5_F_AlarmReduced 4 1` (`ev.aboutToBeSold`)
     - `testS5_1_MoneyIn 6 4` (launch with `-ui-open app:bank`, `ev.goodAutoEvent`)
     - `testS5_2_CashRed 4 1` (launch with `-ui-open app:bank`, `ev.cashLow.critical`)
     - `testS5_3_PersonJoins 6 4` (`ev.appointed`), `testS5_4_PersonLeaves 6 4` (`ev.managerResigns`)
     - `testS5_13_LevelUp 12 4` (`ev.levelUp`), `testS5_15_AnswerBad 4 1` (`ev.decisionAnswered.bad`)
     - `testS5_W_DayWithAlarm 10 4` (`ev.dayAlarm`, then after 8 s tap `alert-continue`); `testS5_W_AlarmSurvivesRelaunch 6 1` (fire `ev.dayAlarm`, wait 4 s, `app.terminate()`, `launch([])`, `hold(4)`: the alarm stage shows)
     - `testS5_K_GameOver 16 4`, `testS5_K_GameOverReduced 6 1` (`ev.gameOver`)
     - Stills (window 4, slow 1; the last frame is the still): `testS5_Still_cards` (`ev.bigPayment`, `ev.inspectionFine`, `ev.rivalOpens`, `ev.managerResigns` 0.5 s apart on Home), `testS5_Still_bigPayment`, `testS5_Still_alarmStrike` (`ev.strike`), `testS5_Still_momentAwards` (`ev.businessAwards`, then tap `celebration-dismiss` after 3 s), `testS5_Still_momentSold` (`ev.companySold`), `testS5_Still_momentListed` (`ev.listed`), `testS5_Still_dealLost` (`ev.contractLost`), `testS5_Still_alarmFire` (`ev.fire`), `testS5_Still_breakdown` (`-ui-open gallery:eventRows`, tap `gallery-decision-breakdown`), `testS5_Still_alarmCourt` (`ev.courtLost`), `testS5_Still_lawCard` (`ev.inspectionFine`), `testS5_Still_rivalOpens` (`ev.rivalOpens`), `testS5_Still_alarmStorm` (`ev.stormDamage`), `testS5_Still_alarmCrash` (`ev.marketCrashWarning`), `testS5_Still_alarmOutvoted` (`ev.outvotedSold`), `testS5_Still_momentRichlist` (`ev.richList`), `testS5_Still_alarmBankrupt` (`ev.companyBankrupt`), `testS5_Still_alarmOverdraft` (`ev.overdraftExceeded`), `testS5_Still_misconduct` (`-ui-open gallery:eventRows`, tap `gallery-decision-misconduct`), `testS5_Still_saveError` (`ev.saveError`).
  5. `runs.txt`: one line per CI run, `<run id> <workflow> <which> <result> <one line>`; cut every clip with `native/tools/filmstrip.sh <run id> native/design/polish/proof/stage-5`.
  6. Owner checklist for the stage 5 TestFlight build (in `runs.txt` under a heading line `# owner`): open the gallery's Event rows and play one row per level; feel: toast (none), `cardLand`, `momentRise` then `sealThud`, the `alarm` double thud, `powerDown`; hear the matching sounds with the ringer on and nothing with it off; check that a moment waits while a sheet is open, and that an alarm survives quitting the app.
- Beats: each row plays its package's beats; the slow switch stretches them all.
- Reduce Motion: the gallery's Reduce Motion control forces either path for every row.
- Do not: let a `changesGame` entry run on a real save (stage 0's gallery disables it outside the showcase); add a second argument parser (`TestHooks` holds them all).
- Bugs to fix in passing: none (new files and appended lines only).
- Proof: the strips and stills listed above exist in `native/design/polish/proof/stage-5/` and each shows what its package's Proof line says; `runs.txt` lists the run ids.
- Size: M

---

## Order and parallel work (which packages can run at the same time, which files collide)

Waves; a wave starts when every package it depends on is merged:

1. Wave 1: 5-A1 (engine). It touches only engine files and may run while stage 4 is still in progress.
2. Wave 2: 5-A2 (engine; needs 5-A1).
3. Wave 3: 5-B alone (needs 5-A2 and all of stage 4; it changes 4-C's `MBEvent.swift`, `MBEventCenter.swift`, `EventCenterTests.swift`).
4. Wave 4, in parallel (each needs 5-B only): 5-C (`MBToast.swift`), 5-D (`MBEventCard.swift`), 5-E (`MBMoment.swift`), 5-F (`MBAlarm.swift`), 5-G (`MBCardGrid.swift`, `HomeSummary.swift`, one call in `HomeView.swift`), 5-1 to 5-14 (one new file each; 5-2 also `BankAccountView.swift`), 5-15 (`MBDecisionEvents.swift`, `MBErrorSheet.swift`, `DecisionCards.swift`, `MBDecisionCard.swift`, one line in `HomeView.swift`). Collision: `HomeView.swift` (5-G the refresh call, 5-15 the decision cue line): merge 5-G first, then 5-15 rebases; the lines differ.
5. Wave 5: 5-R (needs every family file and 5-15).
6. Wave 6: 5-W alone (needs 5-R and 5-C to 5-G; edits `GameStore.swift`, `GameStore+DayTurn.swift`, `RootView.swift`, `GamePopups.swift` (one line), `DecisionAnswerKit.swift`, `UnlockKit.swift`, `ScreenKit.swift`, `MorningCardHost.swift`, `RecapScreen.swift`, `DecisionCards.swift`).
7. Wave 7, in parallel: 5-K (`GameOverView.swift`, `RootView.swift`, `HomeCards.swift`, `GameStore+Events.swift`, two properties in `GameStore.swift`) and 5-X (`GameStore.swift` deletions, `GameStore+Popups.swift`, `GamePopups.swift`, `ReportPrompt.swift`, `Celebration.swift`, `UnlockKit.swift`, `MotionFinance.swift`, `PhoneAlerts.swift`, UI tests). Collision: `GameStore.swift` (5-K adds two stored properties next to `postedWeather`; 5-X deletes other lines): merge 5-X first, then 5-K rebases.
8. Wave 8: 5-Q (append-only files), then the stage's proof run.

CI batching (Mac minutes are billed tenfold): one `which=launch` run per package; one `which=proof` run for waves 4 to 7 together, filming every clip of 5-Q; one `which=screens` run after 5-X.

## Surface coverage

Every surface of `map/data/game-events.json` (62 events, 21 presentation systems), then the event popups of `map/data/popups-navigation.json` that stage 2 hands to this stage.

| surface | file | package id |
|---|---|---|
| Family: decision asked / answered / expired | Events/EventEngine.swift:156-219, Events/DailyBeat.swift:44, Features/Home/HomeDecisionButtons.swift:16, Features/Root/GamePopups.swift:153-177 | card (decision card): stage 4 (4-F, 4-I) for the card and fold; 5-15 for looks, toned answers and expiry; 5-A2 for the rows |
| Family: money arriving | Events/EventEngine.swift:176-182, Core/MarketPayments.swift:12 | toast and card: 5-1 |
| Family: money lost | Events/SpecialEvents.swift, Events/StockInsurance.swift | toast and card: 5-2, 5-7, 5-8 |
| Family: a person joins | Businesses/HierarchyHiring.swift:197, Events/JointVenture.swift:328 | card: 5-3 |
| Family: a person leaves | Events/EventEffects.swift:85, Businesses/ManagerPeople.swift:253 | card and alarm: 5-4 |
| Family: deal signed | Businesses/VolumeContracts.swift, Events/PublicCompany.swift:80 | moment and card: 5-5 |
| Family: deal lost | Events/CompanySale.swift:98, Businesses/ProjectTenders.swift:237 | card: 5-6 |
| Family: something breaks | events_pack.json, Businesses/Cyber.swift | card and alarm: 5-7 |
| Family: law and authorities | Businesses/Lawsuits.swift, Events/Misconduct.swift | card and alarm: 5-8 |
| Family: debt and the end | Simulation/Failure.swift, Finance/Banking.swift | alarm: 5-14; game over: 5-K |
| Family: a rival moves | Businesses/Rivals.swift, Businesses/RivalGroups.swift | card and toast: 5-9 |
| Family: weather | Businesses/WeatherEvents.swift | card and alarm: 5-10 |
| Family: economy and law changes | Events/StrategicDecisions.swift:473-494, events_pack.json m_* | card, toast, alarm: 5-11 |
| Family: rank and reward | Simulation/PlayerLevel.swift, Events/Trophies.swift, Events/RichList.swift | moment, card, toast: 5-13 |
| Family: board and vote | Events/JointVenture.swift, Events/Shareholders.swift, Events/RivalBids.swift | alarm, card, toast: 5-12 |
| Trophy earned | Events/Trophies.swift:173 | moment `.trophy`: 5-13, 5-E |
| Net worth threshold passed | Simulation/Milestones.swift:33 | moment `.threshold`: 5-13, 5-E |
| Profitable weeks streak | Simulation/Milestones.swift:44 | card (gold edge): 5-13, 5-D |
| Player level up | Simulation/PlayerLevel.swift:56 | moment `.rank`: 5-13, 5-E |
| Feature unlocked by level | Design/UnlockKit.swift:20-35 | card: 5-13, 5-W |
| New career rank | Simulation/Career.swift:207 | moment `.rank`: 5-13 |
| Ambition milestone / level complete | Businesses/Ambitions.swift:219, 232 | card (gold edge): 5-13; the duplicate mail `silent`: 5-A2 |
| On the rich list (top 100) | Events/RichList.swift:86 | moment `.threshold`: 5-13 |
| Top ten on the rich list | Events/RichList.swift:90 | moment `.threshold` with seal: 5-13 |
| Business awards of the year | Events/RichList.swift:164-169 | moment `.trophy` with pages: 5-13, 5-E |
| Company finished its first year | Businesses/FirstYear.swift:112 | moment `.threshold`: 5-13 |
| Weekly record | Features/Reports/WeekReportShell.swift:313-345 | stage 4 (4-J record card); 5-13 sample only |
| Listed on the stock exchange | Events/PublicCompany.swift:80 | moment `.listing`: 5-5 |
| Company sold by you | Events/CompanySale.swift:139-159 | moment `.sale`: 5-5 (and stage 7c-C for a sale made on screen) |
| Startup exit | Events/Startups.swift:456-457 | moment `.exit`: 5-1 |
| Big meeting offer (25-49% of a group) | Events/BigMeeting.swift:95, 273 | card (gold edge): 5-5 |
| Startup founded / launched | Events/Startups.swift:159, 170 | moment: 5-5 |
| Missed loan payment / covenant / loan called | Finance/Banking.swift:317-328 | alarm: 5-14 |
| Overdraft exceeded / final warning | Simulation/Failure.swift:174, 178 | alarm with ring: 5-14 |
| Company about to be sold | Simulation/FailureWarnings.swift:25, Features/Root/GamePopups.swift:252 | alarm: 5-14, 5-F |
| Company bankrupt / sold by creditors | Simulation/Failure.swift:69-150 | alarm with seal: 5-14 |
| Credit rating cut | Events/StrategicDecisions.swift:376-380 | card: 5-14 |
| Year-end tax may exceed cash | Simulation/TaxSettlement.swift:39 | alarm: 5-14 |
| Payroll short | Simulation/Payday.swift:141 | alarm: 5-14 |
| Game over | Features/Root/GameOverView.swift, Features/Root/RootView.swift:23 | power-down and summary: 5-K, 5-G |
| Misconduct investigation | Events/Misconduct.swift:157 | alarm: 5-8 |
| Political scandal | Events/Misconduct.swift:194 | alarm: 5-8 |
| Court case lost | Businesses/Lawsuits.swift:147-181 | alarm: 5-8 |
| Sued by employee/supplier/competitor | Events/StrategicDecisions.swift:402 | alarm with choices: 5-8 |
| Competition authority: collusion / dominance | Businesses/Rivals.swift:416, 552 | alarm: 5-8 |
| Licence review / warning | events_pack.json r_licence_review | alarm with choices: 5-8 |
| Ransomware | events_pack.json p_ransomware, Businesses/Cyber.swift:91 | alarm: 5-7 |
| Fire at the premises | events_pack.json p_fire_small | alarm: 5-7 |
| Health scare sends customers home | events_pack.json p_covid_style | alarm: 5-11 |
| Customer data leaked | Businesses/Cyber.swift:107, 269 | alarm: 5-7 |
| Stock fire / water / theft | Events/StockInsurance.swift:82 | card: 5-7 |
| Strike after refused wage talks | Events/StrategicDecisions.swift:357 | alarm with portraits: 5-4 |
| Outvoted: company sold to a group | Events/RivalBids.swift:30 | alarm with tally: 5-12 |
| Emergency board meeting | Businesses/ManagerMeetings.swift:147, Events/JointVenture.swift:394 | alarm with ring: 5-12 |
| Storm coming next week | Businesses/WeatherEvents.swift:103 | decision card look: 5-15 (5-10 names it) |
| Storm damaged your company | Businesses/WeatherEvents.swift:90 | alarm: 5-10 |
| Market crash warning | Investments/Markets.swift:79, 84 | alarm: 5-11 |
| Macro shock (recession, energy crisis, trade war, crash) | events_pack.json m_* | alarm: 5-11 |
| Rival opens next to your company | Businesses/Rivals.swift:343 | card: 5-9 |
| Decision expired unanswered | Events/EventEngine.swift:290-321 | fold on Home: stage 4 (4-I); card elsewhere: 5-15 |
| Big customer payment | Core/MarketPayments.swift:12, Core/GameStore.swift:511-517 | card (gold edge): 5-1, 5-W |
| Luxury acquired | Core/GameStore.swift:709 | moment `.trophy`: 5-13, 5-W |
| Home decision popup | Features/Home/HomeDecisionButtons.swift + Core/GameStore+Popups.swift | stage 4 (4-F replaces, 4-O deletes) |
| Decision popup (from links) | Features/Root/GamePopups.swift:179 | 5-X (deleted; links open the Inbox message) |
| Inbox decisions and mail | Features/Inbox/InboxView.swift | stage 4 (4-N) |
| Answer confirm / hold-to-confirm | Features/Root/GamePopups.swift:222, Design/PopupSystem.swift:198 | stage 2 (2-F `mbConfirm`) and stage 4 (4-F hold in place) |
| Outcome 'Done' popup | Features/Root/GamePopups.swift:153 via Features/Root/DecisionAnswerKit.swift:77 | stage 4 (4-C, 4-O delete it); toned answer toast: 5-15 |
| Home alert popup | Core/GameStore+Popups.swift:65 | 5-X (deleted); its events: families via 5-W |
| Red alert popup | Features/Root/GamePopups.swift:252, queued in Core/GameStore.swift:594 | 5-F (alarm), 5-W (queue), 5-X (deleted) |
| Notice popup (plain, luxury, recap, locked) | Features/Root/GamePopups.swift:69, fed by Core/GameStore.swift:666-715 | 5-C (toast), 5-13 (luxury moment), 5-15 (recap card, locked toast), 5-W, 5-X |
| Celebration popup small and full screen | Features/Reports/ReportPrompt.swift:109, Design/Celebration.swift | 5-E, 5-13, 5-X |
| Unlock popup | Design/UnlockKit.swift:110 | 5-13 (card), 5-W, 5-X |
| Morning briefing | Features/Reports/MorningBriefing.swift | stage 4 (4-G) |
| Weekly report and record line | Features/Reports/ReportPrompt.swift:7, Features/Reports/WeekReportShell.swift | stage 4 (4-J) |
| News front page | Features/Phone/NewsView.swift | stage 8 (8a, 8c) |
| Phone app badges | Core/UpdateBadges.swift | stage 8 (8a); the Home tab badge for cards: 5-W |
| Local reminders | Core/PhoneAlerts.swift (Reminders) | none: system notifications outside the game screen; `Reminders` stays as it is |
| Remote push categories | Core/PushAlerts.swift | none: server pushes shown by iOS, not by the game |
| Game over page | Features/Root/GameOverView.swift, Features/Root/RootView.swift:23 | 5-K |
| Error popup | Features/Root/GamePopups.swift:55 | 5-15 (`MBErrorSheet`), 5-W, 5-X |
| Popup queue and transition | Design/PopupQueue.swift, Design/PopupHost.swift:98-139, Design/CenterSheet.swift | stage 2 (2-F, sheets and confirms); event order: 5-B |
| Money chip overlay (player actions only) | Design/MotionFinance.swift:62 | stage 2 (2-E removes it) |
| Dead: homeEvents, paymentNotice (Core/GameStore.swift), phoneAlerts (Core/PhoneAlerts.swift:17) | Core/GameStore.swift, Core/PhoneAlerts.swift:17 | stage 4 (4-G draws `homeEvents`, 4-H and 5-1 the payment, 4-O deletes); 5-X deletes `phoneAlerts` (5-10's weather card replaces it) |
| ErrorPopup | Features/Root/GamePopups.swift:55 | 5-15, 5-X |
| NoticePopup | Features/Root/GamePopups.swift:69 | 5-C, 5-X |
| OutcomePopup | Features/Root/GamePopups.swift:153 | stage 4 (4-O) |
| DecisionPopup | Features/Root/GamePopups.swift:179 | 5-X |
| HomeDecisionPopup (hosted) | Core/GameStore+Popups.swift:52 | stage 4 |
| HomeAlertPopup | Core/GameStore+Popups.swift:65 | 5-X |
| RedAlertPopup | Features/Root/GamePopups.swift:252 | 5-F, 5-X |
| DecisionChoices / DecisionAnswerButton | Features/Root/DecisionAnswerKit.swift:27 | stage 4 (4-F, 4-N replace their users); kept until stage 10 deletes unused code |
| GameOverView | Features/Root/GameOverView.swift:7 | 5-K |

## Risks and how each is contained

1. Stage 4 built the event types with a smaller API than this stage assumes (for example `face: MBArtKey?`, `link: NavRoute?`, the `hold`/`endHold` names). Contained: 5-B changes those files rather than recreating them, gives every new field a default so stage 4, 6, 7 and 8 calls compile, and its first step is the `MISSING` check; any name that differs is reported, not worked around.
2. Wrong classification shows the wrong moment (a rival's bankruptcy as yours, a manager-handled fire as an alarm). Contained: 5-A2's rules are tested on Linux with one fixture per row and the overlap tests; unknown messages fall to a quiet toast (`otherNews`) and unknown notes stay report lines (`silent`).
3. A flood of events after a big day (many toasts, several moments, alarms). Contained: the 10.2 rules in 5-B (two toasts, collapse after four, moments folded into "Also today" after three, alarms one at a time) with tests; the day's toasts become morning lines instead of toasts.
4. Game over shows twice or never because stage 6 rewrites `RootView.swift`. Contained: the condition lives in `store.showsGameOverPage`; 6-B is listed under "What depends on it"; 5-K's proof includes stage 0's `K01-game-over` still.
5. A duplicate moment for one sale (the engine note and stage 7c's own post). Contained: both use the id `"sold-<companyID>-<week>"` and 5-B drops a repeated id for 10 s; `EventRouterTests.testSoldNoteUsesTheSaleID`.
6. An alarm that can be lost: a quit before the answer. Contained: message alarms are rebuilt from the inbox's `alertShown` flag, note alarms are stored per save in `UserDefaults` (5-B, 5-W), and `testS5_W_AlarmSurvivesRelaunch` films it.
7. The 30 paintings may not exist when this stage ships to the owner. Contained: `MBEventCatalog.paintingExists` hides every painting that is missing; every layout is complete without one.

## Needed from DESIGN.md

1. 10.1 `MBEvent`: record the fields as built: `face: MBArtKey?` (`.face(key)` for a person, not `FaceKey`, which does not exist in the code), `crest: MBArtKey?`, `layout: MBMomentLayout?`, `tone: MBEvent.Tone`, `isLarge`, and this stage's additions `row`, `action: MBEventAction?`, `lead: MBEventLead?`, `goldEdge`, `caption`, `moment: MBMomentContent?`, `alarm: MBAlarmContent?`, `team: MBTeamStrip?`, `pill: MBEventPill?`, `size`, `arrivedDay`, `persists`, `cueTwice`; every field after `text` has a default. Add the sentence: "A painting is drawn as the 2 : 1 band on a card and behind the card on a moment or an alarm."
2. 10.1 `MBEventCenter` API: add `stage`, `resolve(_:)` (one argument: the chosen action runs in `GameStore.perform`), `beginTask(_:)`/`endTask(_:)` (10.2 line 3: sheets, the founding flow, the box stage), `alarmPending`, `gridEffect`, `cashStage`/`setCashStage(_:)`, `homeBadge`/`onHome`, `heroFrame`, `beginGameOver()`, `resetAll()`, the 10-second repeated-id rule, and per-save stored alarms. Replace "buffered in `MBEventCenter.pending`" in 10.2 with 4-C's `hold()`/`releaseCards()`/`endHold()`.
3. 10.4: add rows for events the app produces that the table lacks: `managerHandled` (toast, decision, no haptic, `toast`), `playerNotice` (toast, as "Action refused" but tone from the line), `lockedNotice` (toast, no haptic, no sound: the locked control already played `refuse`), `returnRecap` (card, `.calendar`, `cardLand`, `toast`), `otherNews` (toast, info), `moreUpdates` (toast, opens the Inbox), `alsoToday` (moment page of folded moments). Change the "Hire signed", "First company founded", "Loan approved" rows to say who posts them (stages 7b, 6, 8a).
4. 6.9: add `MBMomentContent` (the fields of 5-B step 1) as the data of `MBMomentCard`, `MBMomentContent.plain(_:)` for events posted without it, and the `.none` figure; add `MBAlarmContent` as the data of `MBAlarmCard`, with the tally bar drawn inside the alarm until stage 7's `MBBoardTallyBar` exists.
5. 6.9 game over: the `powerDown` row of 7.2 names no view; add `MBGameOverStage` (the travelling figure over the dimmed Home, 5-K step 5) and the career summary's anatomy (tag, title, figure, four `mbCard`s, trophy strip, pinned New career).
6. 6.8 `MBEventCard`: add the six leads of `MBEventLead`, the band, the seal, the pill, the team strip and the arrival motions of 5-D step 9; add the identifier `event-card`. `MBToast`: the 56 pt money form with a `cardFigure` amount, the identifier `event-toast`.
7. 6.8 `MBDecisionCard`: add `MBDecisionLook` (lead, caption, gold edge, band, per-option lines) so the decision rows of 10.4 that name a lead other than the sender (breakdown picture, gavel, storm, crests, poach) have a place in the component.
8. 6.10: an error sheet component `MBErrorSheet` (title "Not saved" or "Could not open", Try again, Close; `refuse` on appear) for the 10.4 row "Save or load error".
9. 12.2: add `.exchange` (`building.columns`) and `.unlock` (`lock.open`); 6.9 and 10.4 use an "exchange glyph" and an "Unlocked" card without naming a case (5-B step 2 adds them).
10. 10.2 "Every card is also written to the Inbox history": note-based cards (worker quit, deal fell through, decision expired outside Home) have no Inbox message; they stay in the weekly report lines instead. State that exception.

## Deliberately not done

| Surface | Signature moment or gap from the map | Why not |
|---|---|---|
| Family: money arriving | A figure that should land in the cash balance, coins moving to it | Decision 2.4 chose rolling digits only: no flying coins or chips; the balance rolls where it is |
| Family: deal signed | A signature or handshake moment | Decision 5.4 chose the gold card with crests joined by a gold thread; no hands or pens on screen (the `signature` sound stays) |
| Family: deal lost | The same object, torn or withdrawn | No paper on screen (decision 2.4, world 1.1); the crest greys and drops instead; the `dealLost` sound is the tear |
| Family: law and authorities | An official letter or stamp | No paper or rubber stamp on screen; the gavel glyph, the gavel knock and the levy painting carry it |
| Family: weather | The sky / the paper | No new paintings beyond the 30 (decision 1.3) and no newspaper look; the storm painting band and the lightning brightening carry it; the News front page is stage 8 |
| Red alert popup | "NOTICE OF SALE" bill pasted at an angle | Decision 5.5 chose the red and gold alarm; no paper |
| Game over page | A "CLOSED" stamp and the ledger cover shutting | Decision 5.5 chose the power-down; no paper or stamps |
| Notice popup | A receipt printing down and tearing off; luxury "cloth pulled away" | No receipts (decision 2.4); luxury is a `.trophy` moment with the item's own picture |
| Outcome 'Done' popup | Lines inked into the ledger with a double underline | No ink (decision 2.4); the answer is a toned toast or the card's fold |
| Error popup | A returned slip stamped NOT SAVED with Retry | No paper; `MBErrorSheet` with Try again |
| Celebration popup small and full screen | Confetti (46 and 110 pieces) | Decision 5.4: gold dust and rays only |
| Hire signed | A moment for a hire | Decision 5.3 and DESIGN.md 6.9: a hire is not a moment; stage 7b slides the face into the team wall |
| People events | A painting per people event | Decision 5.3: portraits only, none of the 30 paintings |
| Player level up | A painting | DESIGN.md 10.4 gives the level no painting; one of the 30 is not spent on a frequent event |
| Big weather warning | The weather phone alert (`phoneAlerts`) | The phone alert was never shown; the weather card replaces it and the alert code is deleted |
| Local reminders, Remote push categories | Any in-game moment | They are iOS notifications outside the game screen; nothing in this stage changes them |
| Popup queue and transition | Renaming `PopupHost` to `MBSheetCenter` (stage 2's proposal) | The host still serves sheets and confirms correctly; renaming it is not needed for events and would touch every sheet; left for stage 10's sweep |
| Decision popup (from links) | A portrait leaning in, a pen stroke on the answer | Links now open the Inbox message, answered in place (4-N); no pen |
