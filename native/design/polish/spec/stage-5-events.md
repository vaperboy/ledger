# Stage 5. Events

## What the player gets (five lines at most)

- Every engine message, celebration and store notice lands at one of four levels: a gold-edged toast at the top, a card in the Home grid, a full-screen moment, or a red-and-gold alarm. Nothing is silently dropped any more.
- Money events are the figure itself: the amount shows large, the cash or worth figure rolls where it is, the haptic ticks and the tone deepens with the size; cash running low turns the balance amber, then red.
- People events lead with the person's face; deals and milestones rise as the black-glass gold card with crests, a gold thread and a seal, and the biggest ones carry one of the 30 paintings.
- Crises take the colour out of the screen and must be answered, each with its own title, glyph and rolling cost; an answered decision tells its real result, good or bad.
- Game over powers the dashboard down card by card, rolls the final net worth to rest, then opens a scrollable career summary with New career.

## Decisions this stage carries out (copy the Chosen lines from PLAN.md verbatim)

- 5.1 How loud each kind of event is. Chosen: **Four levels**. Toast (gold-edged pill at the top, about 2 s, never blocks, at most two stacked) for routine results; Card (in the Home grid, in its family style) for notable events; Moment (full screen with one of the 30 paintings, choreography, sound, haptic) for milestones; Alarm (full-screen red and gold, must be answered) for crises. Assign every event in `map/game-events.md` one level; build the toast (none exists today) and make `store.show` route to it instead of dropping messages.
- 5.2 Money events. Chosen: **The figure is the event**. The amount appears large, then the figure it changes (cash, net worth, a company's profit) flashes and rolls wherever it is on screen, with tick haptics and a tone that deepens with the size of the sum. Large payments get a gold-edged card. Cash running low turns the cash figure amber, then red (today the warning is invisible).
- 5.3 People events. Chosen: **Faces first**. Every people event leads with the person's portrait, large. A hire: the portrait slides into the team strip while headcount and wage cost roll. A leaver: the portrait fades to grey and slides out. A poaching offer: the rival's crest pulls at the portrait. Uses existing portraits; none of the 30 paintings go to people events.
- 5.4 Deals and milestones. Chosen: **The gold card moment** (`board/world-brass.html`, moment screen). A black glass card edged in glowing gold rises over the dimmed grid; the figure is huge and rolls; the two parties' crests are joined by a gold thread that draws in; a seal pill (Signed, Sold, Listed, Won) lands with a thud; gold dust and faint rays. One template, about eight layouts (contract, tender, sale, listing, exit, trophy, net-worth threshold, level or rank). The biggest milestones (company sold, listed, first million, rich list, awards, first year) add one of the 30 paintings behind the card.
- 5.5 Crises and the end of a career. Chosen: **Red and gold alarm**. The grid loses its colour, the affected card pulses red and moves to the top, then a full-screen alarm shows what happened, what it costs (figure rolling down) and the choices, with a heavy double-thud haptic and a low tone. Each crisis has its own title and glyph (no shared hard-coded title). Game over: the dashboard powers down card by card, the final net worth rolls to rest, a scrollable career summary follows, then New career. Bankruptcy and game over each take one painting.

Also carried out here (decision 1.3, the paintings are listed by event family): **Moments only**: about 30 new paintings, one key image per family of game event (stage 5 lists the families). Screens keep code-drawn glow, charts and cards plus the best existing art inside cards. New paintings must match one style (the painted gold-trim props) and are generated only after the owner confirms the cost.

## Depends on, and what depends on it (stage and package ids)

Depends on (must exist before the named package starts; check each with the `grep` given, and stop and report if it is missing):

- Stage 0: `TestHooks`, `TestHookRunner` with `-ui-event` and `ledger://test/event?name=` (`native/App/Ledger/Core/TestHookRunner.swift`), the gallery (`native/App/Ledger/Features/Gallery/GalleryCatalog.swift`), the filmstrip pipeline (`native/App/LedgerUITests/FilmTests.swift`, `film-list.txt`, `native/tools/filmstrip.sh`), `Motion.sleep(_:)`. Needed by 5-Q and by every Proof line.
- Stage 1: tokens `MB.*` (sections 2.1 to 2.9 of DESIGN.md, including `MB.alarm*`, `MB.groundDeep`, `MB.scrim`, `MB.brassEdge`), `mbText` roles, `MBMoneyFormat`, `MBMoney`, surfaces `mbCard`, `mbGlassCard(edge:)`, `mbWell`, `MBPictureBand`, `MBGoldDust`, `MBRays`, icons `MBIcon` with every glyph named in DESIGN.md 10.3 and 10.4, `MBArtKey.painting`, `MBArt`, `MBSound`/`MBSoundCue` (34 cues; a cue whose file is missing plays nothing). `grep -rn "enum MBSoundCue\|enum MBIcon\|func mbGlassCard" native/App/Ledger/Design`.
- Stage 2: `MBMotion` (all names of 7.1), `MBMotionContext` in `\.mbMotion`, the named animations `cardIn`/`cardOut`, `toastIn`/`toastOut`, `sealLand`, `crestPop`, `edgeFlash`, `shake`, `drawOn`, `fold` in `Design/Motion/MBAnimations.swift`, `MBRollingFigure`, `MBDeltaLabel`, `MBFeel`/`MBHaptics` (all 35 feels of 8.1 and 8.2) and `MBMoneySize`, `MBSeal`, `MBTag`, `MBPill`, `MBPortrait`, `MBCrestWell`, `MBChip`, `MBPrimaryButtonStyle`, `MBSecondaryButtonStyle`, `MBQuietButtonStyle`, `MBHoldButton`, `MBRingGauge`, `MBTermCapsules`, `mbSheet`, `mbConfirm`. `grep -rn "enum MBFeel\|struct MBRollingFigure\|struct MBHoldButton" native/App/Ledger/Design`.
- Stage 3: `@Observable GameStore`, `GameStore.applyDay(_:)`, `DayResult`, `DayCompute.run` (`native/App/Ledger/Core/DayCompute.swift`, 3-D), `whenIdle`, the popup registration fix (3-K), `MBArtLoader` (3-E1).
- Stage 4: `MBCardGrid` (`Design/Components/MBCardGrid.swift`), `MBDecisionCard` and `DecisionCardSummary`, `MBMorningCard`, `MBDayTurn` (`Design/Motion/MBDayTurn.swift`), `HomeSummary`, the week recap. Stage 4 reads `MBEventCenter.cards`, `.morningLines` and `.outcome(for:)`.
- Order exception: 5-A1, 5-A2 and 5-B are built at the very start of stage 4, before stage 4's Home grid, morning card and day-turn packages, because those packages read `MBEventCenter`. They touch no file that stage 4 owns. If stage 4 was finished without calling `MBEventCenter.beginTurn()`, `dawn()` and `endTurn()` (`grep -n "beginTurn" native/App/Ledger/Design/Motion/MBDayTurn.swift` prints nothing), package 5-W adds the three calls (5-W step 9).

What depends on this stage:

- Stage 6 (6.3 founding): posts `EventRow.firstCompanyFounded` / `.laterCompanyFounded` moments through `MBEventCenter.post` with `MBEventFactory.founded(...)` (5-5).
- Stage 7 (7.2 hire, 7.4 sale, 7.3 servicing): posts `.hireSigned` through `MBEventFactory.hireSigned(...)` (5-3), `.companySold` and `.contractSigned` through 5-5's factories; keeps `MBCashTint` on any cash figure it draws.
- Stage 8 (8.2 loan, 8.3 receipts, 8.4 orders, 8.5 rankings): posts `.loanApproved` (5-5), `.purchasePaid` (`MBReceipt`, not a toast) and `.orderFilled`; the rebuilt Bank keeps `.mbCashTint()` on the balance (5-2).
- Stage 9 (9.2 box, 9.4 claims): the box stage and season claims stay in place and post nothing but use `EventRow.boxOpened` / `.seasonClaimed` only for the gallery row.
- Stage 10: the CI guard forbids `store.tell` and `store.show` with a hard-coded heading ("Done", "Problem"), and the final proof replays every `ev.*` gallery row.

## Work packages

Rules for every package:

- Code comments say what and why in one or two lines. Never name a stage, a package, a plan, a decision or a request in code.
- App files compile only on macOS CI. Before every push run `swiftc -parse` on each changed app file. Engine packages (5-A1, 5-A2) run their tests on Linux: `cd native/Engine && swift test --filter EventJournalTests` (and `EventRowsTests`) with the toolchain stage 0 installed.
- Local commits only; the lead integrates and pushes to the polish branch.
- App paths below are relative to `native/App/Ledger/` unless they start with `native/`. Engine paths start with `native/Engine/`.
- Line numbers marked "(30 Nov)" are from the code as it stood when this was written; stages 2 to 4 move them. Find the place by the function name given beside the number.
- "Cue" means the pair of one `MBFeel` and one `MBSoundCue` played through `MBHaptics.play` and `MBSound.play` in the same run-loop turn. One cue per event (DESIGN.md 10.2, last line). A container never adds a cue of its own.

---

### 5-A1. Engine: a journal of what happened, and the real tone of an answer

- Goal: the app learns of every message and every report line the engine writes, including the ones that today never become a message (rich list, tender won, storm damage, strike, company sold), and an answered decision says whether it went well.
- Files:
  - Change: `native/Engine/Sources/GameCore/Notices.swift`, `native/Engine/Sources/Simulation/DecisionAnswers.swift`
  - Create: `native/Engine/Sources/Simulation/EventJournalActions.swift`, `native/Engine/Tests/LedgerTests/EventJournalTests.swift`
  - Delete: none
- Build:
  1. Baseline before any edit: `cd native/Engine && swift test --skip BalanceProbe 2>&1 | tee /tmp/ledger-engine-before-5.log` in the background (about 30 min). Keep the list of failing tests: `grep -E "error: -\[|failed" /tmp/ledger-engine-before-5.log | sort -u > /tmp/ledger-engine-before-5-failures.txt`.
  2. `Notices.swift`, below `struct FeedLine` (line 40), add:
     ```swift
     /// One thing the engine said since the app last looked: a message (any route but drop) or a weekly-report line.
     public struct JournalEntry: Equatable, Sendable {
         public enum Kind: String, Sendable { case message, note }
         public var kind: Kind
         public var messageID: Int      // 0 for a note
         public var from: String        // "" for a note
         public var title: String       // the note's text for a note
         public var body: String
         public var tone: String
         public var companyID: Int
         public var route: MessageRoute // .report for a note
     }
     ```
  3. In `extension GameState` (line 96) add, next to `feedKey`:
     ```swift
     static let journalKey = "evj"
     static let journalKeep = 200

     private mutating func journal(_ e: JournalEntry) {
         var list: [JSONValue] = rest[Self.journalKey]?.array ?? []
         list.append(.object(["k": .string(e.kind.rawValue), "id": .number(Double(e.messageID)), "f": .string(e.from), "t": .string(e.title),
                              "b": .string(e.body), "tone": .string(e.tone), "co": .number(Double(e.companyID)), "rt": .string(e.route.rawValue)]))
         if list.count > Self.journalKeep { list.removeFirst(list.count - Self.journalKeep) }
         rest[Self.journalKey] = .array(list)
     }

     /// Everything journalled since the last call, oldest first, and clears the journal.
     public mutating func takeJournal() -> [JournalEntry] {
         let list: [JSONValue] = rest[Self.journalKey]?.array ?? []
         rest[Self.journalKey] = nil
         return list.map { (x: JSONValue) -> JournalEntry in
             JournalEntry(kind: JournalEntry.Kind(rawValue: x["k"].string) ?? .note, messageID: x["id"].int, from: x["f"].string, title: x["t"].string,
                          body: x["b"].string, tone: x["tone"].string, companyID: x["co"].int, route: MessageRoute(rawValue: x["rt"].string) ?? .report)
         }
     }
     ```
  4. `note(_:tone:companyID:)` (line 97): after the duplicate `guard` on line 100 and before the `ev.count < 300` check, add `journal(JournalEntry(kind: .note, messageID: 0, from: "", title: text, body: "", tone: tone, companyID: companyID, route: .report))`. A duplicate line in the same week is not journalled (the early return stays first).
  5. `addMessage` (line 144): in `case .report:` add, after the `feedLine` call, `journal(JournalEntry(kind: .message, messageID: id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: .report))`. After `inbox.insert(m, at: 0)` (line 183) add `journal(JournalEntry(kind: .message, messageID: m.id, from: from, title: title, body: body, tone: tone, companyID: companyID, route: r))`. `case .drop` journals nothing.
  6. `EventJournalActions.swift` (NEW):
     ```swift
     import GameCore

     public extension GameEngine {
         /// What happened since the app last asked: messages and report lines, oldest first. Clears the journal.
         mutating func takeJournal() -> [JournalEntry] {
             var out: [JournalEntry] = []
             update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in out = s.takeJournal() }
             return out
         }
     }
     ```
     Add the imports the file needs (`Finance` for `FinanceContext`, as `DecisionAnswers.swift` does).
  7. `DecisionAnswers.swift`: `DecisionAnswer` (line 19) gains `public var tone: String = "n"` with the comment `/// "good", "bad" or "n": how the answer turned out, from the gamble and the lines it wrote.` Add to `enum DecisionStory` (same module, `grep -n "enum DecisionStory" native/Engine/Sources`) `static func tone(worked: Bool?, newTones: [String]) -> String`: returns `"bad"` when `worked == false` or `newTones.contains("bad")`; else `"good"` when `worked == true` or `newTones.contains("good")`; else `"n"`. In `answerDecision` (line 56), before the final `return`, compute `let newTones: [String] = newNotes.map { $0["tone"].string } + Self.feedAdded(feed, state.feedLines).map { $0.tone } + state.inbox.filter { !ids.contains($0.id) }.map { $0.tone }` and return `DecisionAnswer(applied: true, lines: lines, link: link, tone: DecisionStory.tone(worked: worked, newTones: newTones))`. The two `applied: false` returns keep the default tone.
  8. `EventJournalTests.swift` (NEW, `final class EventJournalTests: XCTestCase`), each test on `var e = try GameEngine.showcase(days: 45)` after `_ = e.takeJournal()`:
     - `testReportRouteMessageIsJournalledNotInboxed`: `e.update { s, _, _ in s.addMessage(from: "Market", title: "Rival opens next to Test", body: "b") }`; inbox count unchanged; `takeJournal()` returns exactly one entry with `kind == .message`, `route == .report`, `from == "Market"`.
     - `testInboxMessageIsJournalledWithItsID`: `addMessage(from: "Bank", title: "Loan back on track at X", body: "", tone: "good")` returns an id; the one journal entry carries that `messageID` and `route == .inbox`.
     - `testNoteIsJournalledOnceAWeek`: two `s.note("Same line", tone: "bad")` calls give one entry.
     - `testDropIsNotJournalled`: `addMessage(from: "Trophy wall", title: "T", body: "")` gives no entry.
     - `testTakeClears`: a second `takeJournal()` is empty.
     - `testJournalIsCapped`: 250 distinct notes give 200 entries, the last one is note 250.
     - `testAnswerTone`: `XCTAssertEqual(DecisionStory.tone(worked: false, newTones: ["good"]), "bad")`, `(nil, ["n", "bad"])` is `"bad"`, `(true, [])` is `"good"`, `(nil, ["good"])` is `"good"`, `(nil, ["n"])` is `"n"`.
     - `testRealAnswerHasATone`: take the first `e.state.inbox` message with `status == "open"` and non-empty `options` (fail if none), answer option 0 with `e.answerDecision(messageID:option:)`; `["good", "bad", "n"].contains(answer.tone)` and `answer.applied`.
  9. Run `swift test --filter EventJournalTests`, then the full suite in the background; compare its failures with the baseline file: the set must be identical.
- Beats: none (no motion).
- Reduce Motion: not applicable.
- Do not: journal `.drop` messages; change `MessageRoutes.classify`, `note`'s duplicate rule or any rule of the game; keep the journal across `takeJournal` calls; read the journal anywhere in the engine (it is for the app only); add `tone` as a required parameter (callers outside this file must still compile unchanged).
- Bugs to fix in passing: `Events/EventEngine.swift:354, 359` (expiry), `Events/CompanySale.swift:157` (sale), `Events/Startups.swift:456` (exit), `Businesses/WeatherEvents.swift:90` (storm damage), `Events/StrategicDecisions.swift:357` (strike), `Notices.swift:47, 51-53` (tender award, rich list and "Market" news routed to report only): all were invisible to the app; the journal makes each one routable.
- Proof: `swift test --filter EventJournalTests` passes on Linux; the full engine suite's failure list equals the baseline (attach both files' line counts in the commit body).
- Size: M

---

### 5-A2. Engine: one classifier from message to event row

- Goal: every message, report line, note and celebration the engine produces is recognised as one exact kind of event, so the right moment plays for it; the rules are tested on Linux.
- Files:
  - Create: `native/Engine/Sources/Simulation/EventRows.swift`, `native/Engine/Tests/LedgerTests/EventRowsTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-A1 (`JournalEntry`).
  2. In `EventRows.swift` declare `public enum EventRow: String, CaseIterable, Sendable` with exactly these cases, in this order (the raw value is the case name). Each line names the DESIGN.md 10.4 row it stands for.
     - Decisions (B1): `decisionCompany` (Company event with options), `decisionPack` (Pack event with options), `decisionFiller` (Daily Beat filler), `decisionStrategic` (Strategic decision), `decisionMisconduct` (Misconduct temptation), `decisionFollowUp` (Aftermath follow-up), `decisionAnswered` (Decision answered), `decisionExpired` (Decision expired unanswered), `managerHandled` (a decision a manager answered: "if a manager owns it, only a feed line").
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
     - Plan additions (10.4 last table): `cashLow`, `firstCompanyFounded`, `laterCompanyFounded`, `hireSigned`, `loanApproved`, `luxuryAcquired`, `purchasePaid`, `orderFilled`, `seasonClaimed`, `boxOpened`, `actionRefused`, `saveError`.
     - App plumbing (no 10.4 row; see "Needed from DESIGN.md"): `playerNotice` (a result line from `store.show`/`store.tell`), `returnRecap` (back after 15 minutes away), `otherNews` (a message no rule names), `silent` (shown elsewhere already), `alsoToday` (the folded moments page), `moreUpdates` (the "N more updates" toast).
  3. Add `public var isAppSourced: Bool` on `EventRow`: true for `daySales`, `bigPayment`, `decisionAnswered`, `prizeClaimed`, `gameOver`, `contractSigned`, `featureUnlocked`, `companyFeatureUnlocked`, `weeklyRecord`, `bigWeatherWarning`, every plan addition, and every app plumbing case except `otherNews` and `silent`. These are never returned by the classifier.
  4. `public struct EventFacts: Equatable, Sendable` with `source: Source` (`public enum Source: Sendable { case message, report, note }`), `from`, `title`, `body`, `kind`, `tone`, `status: String`, `hasOptions: Bool`, `ev: String` (`m.str("ev")`), `did: String` (`m.value("data")["id"].string`), `sev: Int`, `companyID: Int`, `filler: Bool` (`m.flag("filler")`), `pack: Bool` (`m.int("pk") == 1`). Initialisers: `public init(message m: Message)` (source `.message`); `public init(journal j: JournalEntry)` (source `.note` for a note, `.report` for a message entry with route `.report`; `kind` "info", `status` "done", `hasOptions` false, `ev`/`did` empty, `sev` 0); and a memberwise `public init(...)` for tests.
  5. `public enum EventRows` with:
     - `public static func row(_ f: EventFacts, state s: GameState) -> EventRow`. For `f.source == .note` it evaluates only the note rules N1 to N13 below and returns `.silent` when none matches (a report line that is not an event stays a report line). For other sources it evaluates rules 0 to 80 below, first match wins, and returns `.otherNews` when none matches. `company` below is `s.company(f.companyID)` and `name` is its `name`.
     - `public static func row(celebration c: Celebration) -> EventRow`: `c.kind == "trophy"` → `.trophy`; `c.art == "milestone.networth"` → `.netWorthThreshold`; `c.art == "milestone.streak"` → `.profitStreak`; `c.title.hasPrefix("Level ")` → `.levelUp`; `c.title.hasPrefix("New rank: ")` → `.newRank`; `c.kind == "goal" && c.art == "goal.career"` → `.careerGoal`; `c.kind == "goal"` → `.ladderGoal`; else → `.ambition`.
     - `public static func expiredTitle(_ note: String) -> String?`: for a note that starts with `No answer in time on "`, the text between the first and the second `"`; else nil.
  6. Note rules (source `.note`; `t` is the note text):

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

  7. Message and report rules (sources `.message` and `.report`; `t` is the title, `fr` the sender; `open` is `f.status == "open"`):

     | # | Row | Rule | Engine source |
     |---|---|---|---|
     | 0 | `managerHandled` | `f.hasOptions && !open` | `Events/EventPack.swift:276` (manager answered) |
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

     Rule 0 is evaluated first, before rule 1. Rules 16 to 19, 22, 23 and 28 also match open questions on purpose: those decisions are asked inside an alarm, not in a grid card. Rules 43, 58, 60, 61, 72 and 38 also match open questions; the app turns any open question whose row is drawn as an event card or a toast into a decision card that keeps the row's lead and cues (5-H step 3), so no question is ever shown without its answers.
  8. `EventRowsTests.swift` (NEW): `static let fixtures: [(EventRow, EventFacts)]` with one fixture per non-app-sourced row except `otherNews` and `silent` (which get their own tests), each built with the memberwise initialiser and the literal title from the engine source line in the tables (a comment on each fixture names that line). Tests:
     - `testEveryFixtureMatchesItsRow`: for each pair, `EventRows.row(facts, state: e.state) == row` on `GameEngine.showcase(days: 45)`; for N4, N5 and rules 71, 78, 79 set `companyID` to the first company's id and use its `name` in the text.
     - `testEveryEngineRowHasAFixture`: `Set(EventRow.allCases.filter { !$0.isAppSourced && $0 != .otherNews && $0 != .silent && $0 != .daySales })` equals the set of fixture rows.
     - `testManagerAnsweredIsNotAnAlarm`: facts with `ev: "p_fire_small"`, `hasOptions: true`, `status: "done"` give `.managerHandled`.
     - `testRivalBankruptcyIsNotYours`: `from: "Market"`, title `"Northline has gone bankrupt"` gives `.rivalBust`; `from: "Albion Ltd"`, the same suffix, gives `.companyBankrupt`.
     - `testUnknownNoteIsSilentAndUnknownMessageIsNews`.
     - `testCelebrations`: one `Celebration` per kind and art in `Simulation/PlayerLevel.swift:56`, `Simulation/Milestones.swift:33, 44`, `Simulation/Career.swift:200, 207`, `Simulation/PlayerGoals.swift:259`, `Events/Trophies.swift:173`, `Businesses/Ambitions.swift:219` maps to its row.
     - `testRealDayMessagesAllClassify`: run `e.nextDay()` 21 times, collect `e.takeJournal()` after each; every entry gives a row without crashing, and `Set(rows)` contains at least `.goodAutoEvent` or `.badAutoEvent` (sanity that the company events classify).
- Beats: none.
- Reduce Motion: not applicable.
- Do not: parse the body to classify (titles, senders, ids and flags only); match on English words that the engine does not write verbatim; reorder rules without rerunning the tests (several rules overlap on purpose, rule 0 and rules 2/3 most of all); return `isAppSourced` rows from `row(_:state:)`.
- Bugs to fix in passing: `Events/DailyBeat.swift:73` writes `filler` and nothing reads it (rule 77a); `Notices.swift:59-60` drops "Milestone: ..." from Ambition while `Businesses/Ambitions.swift:234` still writes a "... complete" mail for the same fact (rule 69 makes it `silent`).
- Proof: `swift test --filter EventRowsTests` passes on Linux; paste the count of fixtures (must equal the count of rows in the two tables above) in the commit body.
- Size: L

---

### 5-B. The event core: types, catalogue and the queue

- Goal: one place decides what the player sees for each event and when, so two things never fight for the screen and nothing waiting plays unseen.
- Files:
  - Create: `Design/Events/MBEvent.swift`, `Design/Events/MBEventCatalog.swift`, `Design/Events/MBEventCenter.swift`, `Design/Events/MBEventKit.swift`, `native/App/LedgerTests/MBEventCenterTests.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-A2 (`EventRow`). `MBEvent.swift` (NEW) holds the value types. Every type is `Equatable`; none holds a closure or a reference type.
     - `enum MBEventLevel: Int, Comparable { case toast, card, moment, alarm }` (DESIGN.md 10.1).
     - `enum MBEventFamily: String { case decision, moneyIn, moneyOut, personJoins, personLeaves, dealSigned, dealLost, breaks, law, debt, rival, weather, economy, reward, board, notice }` with `var tone: Color`, `var glyph: MBIcon` and `var painting: String?` exactly as the table in DESIGN.md 10.3; `.notice` is tone `MB.brassHi`, glyph `.info`, painting nil.
     - `enum MBEventTone { case good, bad, warn, info, neutral }` with `init(engineTone: String)` ("good" → good, "bad" → bad, "warn" → warn, "n" and anything else → info) and `var dot: Color` (good `MB.gain`, bad `MB.loss`, warn `MB.caution`, info `MB.info`, neutral `MB.brassHi`).
     - `enum MBEventComponent { case toast, eventCard, decisionCard, moment, alarm, receipt, sheet, inPlace, turn, none }`.
     - `enum MBPaintingUse { case none, band, behind }`.
     - `enum MBEventEdge { case plain, gold }` (gold = `MB.brassEdge`, the gold-edged card of decision 5.2).
     - `enum MBEventLead: Equatable { case glyph(MBIcon), portrait(FaceKey?, size: MBPortrait.Size, leaving: Bool), portraitWithCrest(FaceKey?, crest: MBArtKey?), crest(MBArtKey?, greyed: Bool), crestPair(MBArtKey?, MBArtKey?), picture(MBArtKey?) }`. A nil key draws the family glyph in a well instead (the art is missing).
     - `enum MBEventLink: Equatable { case company(Int, CompanySection?), app(PhoneApp), bank(BankAccountID, BankTab), inboxMessage(Int), groupEntity(companyID: Int, section: String), decision(DecisionLink), unlock(UnlockPrompt), goals, market(companyID: Int) }`.
     - `enum MBEventAction: Equatable { case answer(messageID: Int, option: Int), open(MBEventLink), dismiss }`.
     - `struct MBEventChoice: Equatable, Identifiable { var id: Int; var title: String; var cost: Double?; var style: Style; var action: MBEventAction; enum Style { case primary, secondary, hold } }`.
     - `enum MBMomentFigure: Equatable { case money(Double, currencyCode: String), rank(Int), count(Int, unit: String), level(Int) }`.
     - `struct MBMomentContent: Equatable` with `tag: String` (the `MBTag` text, "New contract · 2 Feb 2027"), `headline: String` (`momentTitle`), `leftName: String`, `leftRole: String`, `rightName: String?`, `rightRole: String?`, `centerArt: MBArtKey?` (one centred well: trophy art, portrait, item picture), `centerText: String?` (the level number when there is no art), `figureLabel: String`, `figure: MBMomentFigure`, `perLine: String?` ("a year · haulage for Thomas Services"), `wellLeft: String`, `wellRight: String`, `term: Term?` (`struct Term: Equatable { var done: Int; var total: Int }`), `copy: String`, `bold: [String]` (substrings of `copy` drawn in `bodyStrong` `MB.ink`), `landFeel: MBFeel` (default `.sealThud`), `landSounds: [MBSoundCue]` (default `[.stamp]`), `pages: [MBMomentContent]` (further pages, awards only), `closingList: [String]` (awards beyond the third).
     - `struct MBAlarmContent: Equatable` with `glyph: MBIcon`, `costLabel: String` (default "What it costs"), `cost: Double?`, `costSuffix: String?` (" a day" for a strike), `paragraph: String`, `ring: Ring?` (`struct Ring: Equatable { var fraction: Double; var label: String }`, the thinning ring), `portraits: [FaceKey]`, `tally: Tally?` (`struct Tally: Equatable { var yes: Double; var no: Double }`), `seal: String?` (Bankrupt, Seized, Sold), `picture: MBArtKey?`.
     - `struct MBEvent: Identifiable, Equatable` with the fields of DESIGN.md 10.1 (`id`, `level`, `family`, `title`, `text`, `amount`, `currencyCode`, `companyID`, `face`, `crest`, `layout`, `seal`, `painting`, `feel`, `sound`, `link`, `choices`, `messageID`) where `crest` is `MBArtKey?` and `link` is `MBEventLink?`, plus: `row: EventRow`, `component: MBEventComponent`, `tone: MBEventTone`, `size: MBMoneySize?`, `lead: MBEventLead`, `edge: MBEventEdge`, `caption: String?` (a small line above the title, "Follow-up"), `paintingUse: MBPaintingUse`, `moment: MBMomentContent?`, `alarm: MBAlarmContent?`, `arrivedDay: Int` (week × 7 + day), `persists: Bool` (an alarm kept across launches, step 6).
     - `struct MBTeamStrip: Equatable { var faces: [FaceKey]; var countBefore: Int; var countAfter: Int; var wageBefore: Double; var wageAfter: Double; var currencyCode: String }` and the field `team: MBTeamStrip?` on `MBEvent` (people join and leave cards, decision 5.3).
     - `struct MBEventPill: Equatable { var text: String; var up: Bool? }` (nil `up` is flat) and the field `pill: MBEventPill?` on `MBEvent`: an `MBPill` shown at the trailing end of an event card that has no amount (quarterly results, a new credit rating).
     - `enum MBEventSource: Equatable { case message(Message), journal(JournalEntry), celebration(Celebration), unlock(UnlockPrompt), payment(amount: Double, from: String, companyID: Int), cash(MBCashStage), weather(WeatherEvents.BigWarning), answer(Message, label: String, answer: DecisionAnswer, place: MBAnswerPlace, newContractIDs: [Int]), notice(title: String, text: String, tone: String, link: MBEventLink?), luxury(name: String, price: String), recap(title: String, lines: [String]), error(title: String, text: String), gameOver, factory }`: what an event was built from.
     - `struct MBEventSample { let row: EventRow; let make: @MainActor () -> MBEvent }`: a fixed example of one row for the gallery, the tests and the filmstrips (no engine).
     - `enum MBCashStage: Int { case ok, low, critical }`.
     - `enum MBGridEffect: Equatable { case alarmStrike(companyID: Int?, started: Date), powerDown(started: Date, cardCount: Int) }`.
     - `enum MBAnswerPlace { case home, elsewhere }`.
     - `enum MBEventPhase { case day, action, restore }` and `struct MBEventContext { let engine: GameEngine; let phase: MBEventPhase; let netWorthBefore: Double; var absoluteDay: Int { engine.state.week * 7 + engine.state.day } }`.
  2. `MBEventCatalog.swift` (NEW): `struct MBEventSpec: Equatable { var level: MBEventLevel; var family: MBEventFamily; var component: MBEventComponent; var feel: MBFeel?; var sound: MBSoundCue?; var painting: String?; var paintingUse: MBPaintingUse; var sizedMoney: Bool; var layout: MBMomentLayout?; var seal: String?; var glyph: MBIcon? }` and `enum MBEventCatalog { static func spec(_ row: EventRow) -> MBEventSpec }`, one `case` per `EventRow`, transcribed from DESIGN.md 10.4 (level, family, component, haptic as `feel`, sound, painting with "band" giving `.band` and a plain name giving `.behind`, "(size)" giving `sizedMoney: true` and the `.m` size as a placeholder that `MBEventKit.base` replaces). For rows with two cues ("`momentRise`, `sealThud`") `feel`/`sound` hold the first; the second belongs to `MBMomentContent.landFeel` / `landSounds`. Rows the table does not list:
     - `managerHandled`: toast, `.decision`, component `.toast`, no feel, sound `.toast`.
     - `bigWeatherWarning`: as 10.4 "Big weather warning".
     - `playerNotice`: toast, `.notice`, `.toast`, no feel, `.toast` (a `.bad` or `.warn` tone plays `.refuse` and `.refuse` instead, in `MBToastHost`).
     - `returnRecap`: card, `.notice`, `.eventCard`, `.cardLand`, `.toast`.
     - `otherNews`: toast, `.notice`, `.toast`, no feel, `.toast`.
     - `silent`, `daySales`: level toast, component `.none`, no cues (nothing is posted).
     - `alsoToday`: moment, `.reward`, `.moment`, `.momentRise`, `.momentRise`, no painting.
     - `moreUpdates`: toast, `.notice`, `.toast`, no feel, `.toast`, link `.app(.inbox)`.
     - `weeklyRecord`, `seasonClaimed`, `boxOpened`, `purchasePaid`, `orderFilled`: component `.inPlace` or `.receipt` as 10.4 says; the center never shows them (their stages post nothing); they exist for the gallery rows only.
     Add `static let paintingIDs: Set<String>` (the 30 ids of DESIGN.md 11.3) and `static func paintingExists(_ id: String) -> Bool`, cached once in a `static let` set built from `FileManager.default.fileExists(atPath: (Bundle.main.resourcePath ?? "") + "/Content/art/" + id + ".heic")` for each id.
  3. `MBEventKit.swift` (NEW), `@MainActor enum MBEventKit` with the helpers every family builder uses:
     - `static func base(_ row: EventRow, id: String, _ ctx: MBEventContext) -> MBEvent`: fills `level`, `family`, `component`, `feel`, `sound`, `painting` (nil when `!MBEventCatalog.paintingExists`), `paintingUse`, `layout`, `seal`, `tone` (`.info`), `lead` (`.glyph(spec.glyph ?? family.glyph)`), `edge` `.plain`, `arrivedDay`, empty strings and arrays.
     - `static func withSize(_ e: inout MBEvent, change: Double, netWorth: Double)`: sets `size = moneySize(change, netWorth)`; when `spec.sizedMoney` it sets `feel` to `.moneyIn(size)` or `.moneyOut(size)` by the sign and `sound` to `.coinIn(size)` / `.coinOut(size)`; when the size is nil (under 0.01% of net worth, DESIGN.md 8.3) both become nil.
     - `static func moneySize(_ change: Double, _ netWorth: Double) -> MBMoneySize?`: `r = abs(change) / max(1, abs(netWorth))`; `r < 0.0001` → nil; `< 0.001` → `.s`; `< 0.01` → `.m`; `< 0.05` → `.l`; else `.xl`.
     - `static func amount(in text: String, currency: Currency) -> Double?`: `let sy = currency.country.currencySymbol`; behind = the same test as `Currency.display` (`sy.count == 3 && sy.allSatisfy { $0.isUppercase && $0.isASCII } || sy == "kr" || sy == "zł"`); pattern `NSRegularExpression.escapedPattern(for: sy) + "([0-9][0-9,\u{00A0}]*)"` in front, or `"([0-9][0-9,\u{00A0}]*) " + escaped(sy)` behind; take the first match; strip `,` and U+00A0; `Double(digits) * currency.rate`; a U+2212 directly before the match makes it negative. Nil when nothing matches.
     - `static func currency(_ ctx: MBEventContext, companyID: Int) -> Currency`: `ctx.engine.state.company(companyID).map { ctx.engine.currency(for: $0) } ?? ctx.engine.homeCurrency`.
     - `static func companyCrest(_ ctx: MBEventContext, _ companyID: Int) -> MBArtKey?`: `.file("trade." + company.type)` for a company of the player, nil when none.
     - `static func rivalCrest(_ name: String) -> MBArtKey?`: `ArtLibrary.logoKey(for: name).map { MBArtKey.cell(sheet: "logos", cell: $0) }`.
     - `static func face(of m: Message, _ ctx: MBEventContext) -> FaceKey?`: `m.inboxFace(ctx.engine).flatMap { FaceKey($0) }` (helper in `Features/Inbox/InboxMailRow.swift:152`).
     - `static func face(named: String, companyID: Int, _ ctx: MBEventContext) -> FaceKey?`: the first `Person` in `ctx.engine.state.people.values` whose `name == named` (and `employerID == companyID` when one matches; else any with that name), mapped through `faceKey`.
     - `static func picture(_ ctx: MBEventContext, companyID: Int) -> MBArtKey?`: `CompanyCardSummary.make(company, in: ctx.engine).picture` (stage 4's summary, DESIGN.md 14.2).
     - `static func tag(_ word: String, _ ctx: MBEventContext) -> String`: `word + " · " + GameCalendar.dateString(week: ctx.engine.state.week)`.
     - `static func message(_ id: Int, _ ctx: MBEventContext) -> Message?`: `ctx.engine.state.inbox.first { $0.id == id }`.
     - `static func choices(of m: Message, _ ctx: MBEventContext) -> [MBEventChoice]`: one choice per `m.options` index i: title `ctx.engine.displayText(m.options[i]["l"].string, companyID: m.companyID)`, cost from `DecisionConfirm.confirmation(for: m, option: i).amount`, style `.hold` when that confirmation is `irreversible`, `.primary` for the last option when the message tone is "bad" and the option has no cost, else `.secondary`; action `.answer(messageID: m.id, option: i)`.
  4. `MBEventCenter.swift` (NEW): `@MainActor @Observable final class MBEventCenter`, created once in `LedgerApp` (5-W step 1) and put in the environment with `.environment(center)`; also `static let shared`, so `GameStore` (which is not a view) posts through `MBEventCenter.shared`. Stored state, all `private(set)` unless marked:
     - `toasts: [MBEvent]` (visible, at most 2, oldest first), `waitingToasts: [MBEvent]`, `cards: [MBEvent]` (event cards for Home, newest first; stage 4's `HomeSummary` reads it), `stage: MBEvent?` (the visible moment or alarm), `waitingAlarms: [MBEvent]`, `waitingMoments: [MBEvent]`, `pending: [MBEvent]` (buffered during the day turn), `morningLines: [MBEvent]` (toasts of the day, for the morning card and the recap), `outcomes: [Int: MBEvent]` (answers keyed by message id, read by `MBDecisionCard`), `cashStage: MBCashStage`, `gridEffect: MBGridEffect?`, `gameOverStarted: Date?`, `errorSheet: MBEvent?`, `homeBadge: Int`, `turning: Bool`, `dawnPassed: Bool`.
     - Settable: `taskOpen: Bool` (a sheet, confirm, box stage or founding flow is open; set by the event layer, 5-W), `briefingOpen: Bool` (the morning card or the week recap is on screen; set by stage 4's views or by 5-W step 9), `onHome: Bool` (Home tab at root; set by 5-W). Each `didSet` calls `pump()`.
  5. `post(_ e: MBEvent)`, applying DESIGN.md 10.2 exactly:
     - `component == .none`, `.inPlace`, `.receipt`, `.decisionCard`, `.turn`: return (stage 4 draws decision cards from the engine; the others are drawn by their own screens).
     - `gameOverStarted != nil`: return.
     - `row == .saveError`: `errorSheet = e`; return.
     - `turning`: append to `pending`; return.
     - `.toast`: merge rule (a toast with the same `title + text` visible or waiting, posted less than 3 s ago, is dropped; keep a `[String: Date]` of the last post times); append to `waitingToasts`; if `waitingToasts.count > 4`, replace all waiting toasts with one `MBEventKit`-built `.moreUpdates` toast whose text is "\(n) more updates" and whose link opens the Inbox.
     - `.card`: insert at index 0 of `cards`; play its cue now when `onHome` is true, else add 1 to `homeBadge` and play nothing; if the card names a `messageID` already in `cards`, replace that card instead of adding.
     - `.moment`: append to `waitingMoments`, then sort `waitingMoments` by `momentGroup(row)` then by arrival (group 0: `firstCompanyFounded`, `laterCompanyFounded`, `companySold`, `listed`, `startupExit`, `contractSigned`, `tenderWon`, `stakeBought`, `loanApproved`, `luxuryAcquired`, `startupFounded`; group 1: `netWorthThreshold`, `trophy`, `richList`, `richListTopTen`, `businessAwards`, `firstYear`; group 2: `levelUp`, `newRank`; group 3: `alsoToday`).
     - `.alarm`: append to `waitingAlarms`, oldest first.
     - Then `pump()`.
  6. `pump()` (private), in this order, returning after the first change of `stage`:
     1. `if turning || gameOverStarted != nil { return }`.
     2. `if stage == nil, let a = waitingAlarms.first, !taskOpen || a.row == .gameOver`: remove it, drop every visible toast (`toasts = []`, the host plays `toastOut`), set `gridEffect = .alarmStrike(companyID: a.companyID, started: .now)`, `stage = a`.
     3. `if stage == nil, waitingAlarms.isEmpty, !taskOpen, !briefingOpen, let m = waitingMoments.first`: remove it; `stage = m`.
     4. Toasts: `if stage == nil { while toasts.count < 2, !waitingToasts.isEmpty { toasts.append(waitingToasts.removeFirst()) } }`.
     A container's cue plays in its own `onAppear` (the toast host, the stage); `post` itself plays only a card's cue. A waiting event is not in the view tree, so it plays nothing (DESIGN.md 10.2, "Moments and alarms").
  7. `beginTurn()`: `turning = true; dawnPassed = false; toasts = []` (toasts on screen at 0.00 leave and are not shown again). `dawn()` (beat 1.05): `dawnPassed = true`; move every `.card` from `pending` into `cards` (newest first, cues not played: the turn's own cue covers them); call `dayTurned()`. `endTurn()` (beat 1.40): `turning = false`; every `.toast` left in `pending` goes to `morningLines` (keep the last 12); alarms go to `waitingAlarms`; moments: when more than 3, the first 2 after sorting go to `waitingMoments` and the rest become one `.alsoToday` moment whose `moment.closingList` holds each folded event's `title`; then `pending = []`; `pump()`.
  8. `dayTurned()`: remove each card with `absoluteDay - arrivedDay >= 2` (it leaves at the second day turn after it arrived); clear `outcomes`; `morningLines = []` is not done here (stage 4 clears it with `clearMorningLines()` when the morning card is dismissed).
  9. `resolve(_ id: String, choice: Int?)`: when `stage?.id == id`: `stage = nil`, `gridEffect = nil`; when that event `persists`, remove it from the stored alarms (step 11); then `pump()`. Running the chosen action is the caller's job (the alarm view calls `GameStore.perform(_:)` first, 5-W).
  10. `dismissToast(_ id:)`, `dismissCard(_ id:)`, `clearMorningLines()`, `markHomeSeen()` (`homeBadge = 0`, then plays nothing), `setCashStage(_:)` (stores it only), `setOutcome(_ e: MBEvent, messageID: Int)`, `outcome(for messageID: Int) -> MBEvent?`, `dismissError()`.
  11. Persisted alarms: `func storeAlarm(_ e: MBEvent, saveID: String)` and `func storedAlarms(saveID: String) -> [StoredAlarm]` with `struct StoredAlarm: Codable, Equatable { var row: String; var title: String; var text: String; var amount: Double?; var companyID: Int; var week: Int }`, kept in `UserDefaults` under `"ledger.alarms." + saveID` as JSON. Only events with `persists == true` (note-based alarms: `strike`, `stormDamage`) are stored; message-based alarms are rebuilt from the inbox (5-W step 7).
  12. `clearForGameOver(cardCount: Int)`: empty every queue, `toasts`, `cards`, `pending`, `morningLines`, `stage = nil`, `errorSheet = nil`, `gameOverStarted = .now`, `gridEffect = .powerDown(started: .now, cardCount: cardCount)`. `resetForNewGame()` sets everything back to its initial value (called by `GameStore.quitToMenu`).
  13. `MBEventCenterTests.swift` (NEW, `@MainActor final class MBEventCenterTests: XCTestCase`), each test on a fresh `MBEventCenter()` with events built by a local `func ev(_ row: EventRow, level: MBEventLevel, id: String) -> MBEvent` (no engine): at most two toasts visible and a third waits; five waiting toasts collapse into one `.moreUpdates`; the same toast twice within 3 s is one; an alarm drops visible toasts and takes the stage; an alarm waits while `taskOpen` and shows when it clears; `.gameOver` ignores `taskOpen`; a moment waits for `briefingOpen` to clear; a moment does not replace a moment; during `beginTurn` everything goes to `pending`, `dawn()` moves cards, `endTurn()` turns toasts into `morningLines` and folds the fourth and later moments into `.alsoToday`; a card leaves at the second `dayTurned()`; `clearForGameOver` empties all and later posts are ignored. These replace `PopupHostTests`, `PopupQueueTests` and `PopupSizingTests` once 5-W deletes the popup queue (DESIGN.md 15.3, last line).
- Beats: none of its own (the containers own them).
- Reduce Motion: not applicable.
- Do not: play a cue for a waiting event; let a toast appear over a moment or an alarm; interrupt a moment on screen with an alarm (it waits for the moment's dismissal); keep `MBEvent` closures; read `GameStore` from the center (the store pushes into it); use `Timer` or `Task.sleep` here (the toast host times toasts).
- Bugs to fix in passing: `Design/PopupQueue.swift:3-17` ranks a routine decision above an alarm about the company being sold; the new order is DESIGN.md 10.2. `GameStore.swift:129` (30 Nov) keeps `redAlerts` in memory only, so a quit loses the alarm: step 11 and 5-W step 7 keep every alarm across launches.
- Proof: `MBEventCenterTests` pass in the CI unit-test job (stage 0 runs `LedgerTests`); the run id goes into `native/design/polish/proof/stage-5/runs.txt`.
- Size: L

---

### 5-C. The toast

- Goal: routine results slide in as a gold-edged pill at the top for about two seconds and never block a tap.
- Files:
  - Create: `Design/Events/MBToast.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `MBToast.swift` holds `struct MBToast: View` (one toast) and `struct MBToastHost: View` (the stack), both reading `@Environment(MBEventCenter.self)`.
  2. `MBToast(event:)` anatomy exactly as DESIGN.md 6.8: capsule, 8 pt under the safe-area top, side margin 16, min height 44, max width 400, fill `MB.chromeTop` to `MB.chromeBottom`, edge `MB.brassEdge`, lift `.chrome`. Leading mark: an `MBPortrait(face:mood:nil, size: .xs)` when `event.face != nil`; else `MBCrestWell(art:size:)` at 28 pt when `event.crest != nil`; else the 6 pt tone dot (`event.tone.dot`, glow radius 4 of the same colour). Text: `event.title.isEmpty ? event.text : event.title + ": " + event.text`, `mbText(.caption)` weight 600 in `MB.ink`, `lineLimit(2)`.
  3. Money form (decision 5.2, "the amount appears large"): when `event.amount != nil` and `event.family` is `.moneyIn`, `.moneyOut` or `.reward`, the toast is min height 56 and shows the amount as `MBMoney(amount:currency:role: .cardFigure, kind: .change)` at the trailing end (sign and colour from 3.4), with the text in one line beside it. Other toasts with an amount use `smallFigure`.
  4. `MBToastHost`: a `VStack(spacing: 6)` of `center.toasts` at the top of the screen, `.frame(maxHeight: .infinity, alignment: .top)`, `.allowsHitTesting` only on the toasts themselves (the stack's empty space passes touches: give the stack `.contentShape(Rectangle().size(.zero))` and each toast its own `.contentShape(Capsule())`).
  5. Lifetime: each toast's `.task(id: event.id)` waits `Motion.sleep(duration)` then calls `center.dismissToast(event.id)` inside `withAnimation(MBMotion.resolved(.exit, context: motion))`. `duration = min(4.0, 2.0 + 0.4 * Double(max(0, characters - 40) / 40))` where `characters` is the shown text's count; doubled when `UIAccessibility.isVoiceOverRunning`.
  6. Entrance and exit: `.transition(.asymmetric(insertion: toastIn, removal: toastOut))` using the stage 2 named animations (`toastIn`: offset y -24 to 0, scale 0.96 to 1, opacity, on `MBMotion.enter`; `toastOut`: offset y 0 to -16, opacity to 0, on `MBMotion.exit`).
  7. Cue: in the toast's `onAppear` (the visible container, never in `post`): `MBHaptics.play(feel)` and `MBSound.play(sound)` from the event, where a `.bad` or `.warn` tone with `row == .playerNotice` or `.actionRefused` plays `.refuse` / `.refuse` instead (DESIGN.md 6.8 "Feedback").
  8. Gestures: tap: when `event.link != nil` call `store.open(link)` (5-W) then dismiss; else dismiss. Drag up more than 20 pt: dismiss. Nothing else.
  9. Accessibility: in `onAppear` post `AccessibilityNotification.Announcement(spokenText)` where `spokenText` is the shown text plus `MBMoneyFormat` `spoken` of the amount; the toast itself is `.accessibilityHidden(true)` (DESIGN.md 6.8).
- Beats (one toast):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `toastIn` starts (offset -24 to 0, scale 0.96 to 1) | the row's feel (none for good, info, neutral; `refuse` for a refusal; `moneyIn(size)` / `moneyOut(size)` for money toasts) | the row's sound (`toast`, `refuse`, `coinIn(size)`, `coinOut(size)`, `reward`, `outcomeGood`) |
  | about 400 | settled (spring 0.40 / 0.94) | none | none |
  | 2,000 to 4,000 | `toastOut` (offset to -16, fade) on `MBMotion.exit` | none | none |

- Reduce Motion: `MBMotion.resolved` returns `MBMotion.fade`: the toast fades in and out in 0.15 s with no offset or scale; cues unchanged.
- Do not: block touches outside the toast's own capsule; show a toast over a moment or alarm (the center already holds it back); add a close button; draw a "Done" heading; play a cue in `post`.
- Bugs to fix in passing: `Features/Root/GamePopups.swift:143-150` (plain `NoticePopup`, a blocking card with a "Done" button for a glance) is replaced by this toast; `GameStore.swift:678` (30 Nov) drops only an identical consecutive notice; the 3 s merge rule of 5-B replaces it.
- Proof: gallery rows `ev.playerNotice`, `ev.goodAutoEvent` and `ev.actionRefused` fired one after another (5-Q clip `testF50_Toasts`, `-ui-slow 4`): the strip shows two pills stacked 6 pt apart, the third arriving only after the first leaves, the money pill with a `cardFigure` amount; with `-ui-reduce-motion YES` (`testF51_ToastsReduced`) no frame shows a pill above its rest position.
- Size: M

---

### 5-D. The event card

- Goal: a notable event takes a card in the Home grid in its family's colour, glyph or face, and leaves by itself two days later.
- Files:
  - Create: `Design/Events/MBEventCard.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `struct MBEventCard: View, Equatable` with `let event: MBEvent` and `var onOpen: (MBEventLink) -> Void`, `var onDismiss: () -> Void`. Anatomy as DESIGN.md 6.8: `mbCard`, `.full`, `.fit`, min height 84 (120 when the lead is a `.l` portrait). A 2 pt accent line down the leading edge in `event.family.tone`. Edge `MB.brassEdge` instead of the card edge when `event.edge == .gold`.
  2. Lead (left, top-aligned), by `event.lead`:
     - `.glyph(icon)`: a 44 pt `mbWell` circle with `MBIconView(icon)` at 20 pt in the family tone.
     - `.portrait(face, size, leaving)`: `MBPortrait(face: face, mood: nil, size: size)`; `leaving == true` uses the portrait's leaving state (saturation 0, opacity 0.5).
     - `.portraitWithCrest(face, crest)`: `MBPortrait(.l)` with an `MBCrestWell(art: crest, size: 44)` overlapping its top-right by 14 pt.
     - `.crest(art, greyed)`: `MBCrestWell(art:size: 44)`, `.saturation(0)` and opacity 0.6 when greyed.
     - `.crestPair(a, b)`: two 44 pt crest wells, the second overlapping the first by 12 pt.
     - `.picture(art)`: an `MBArt(art)` 56 × 56, radius `MB.Radius.slot`.
  3. Body: optional `caption` (`micro`, `MB.inkFaint`) above; title `mbText(.name)`; one sentence `mbText(.caption)`, `lineLimit(2)`; trailing `MBMoney(amount:currency:role: .cardFigure, kind: .change)` when `amount != nil`.
     - When `event.amount == nil` and `event.pill != nil`: `MBPill(text: pill.text, direction: pill.up == true ? .up : pill.up == false ? .down : .flat)` at the trailing end instead.
  4. Picture band: when `event.paintingUse == .band` and `event.painting != nil`, the card gets an `MBPictureBand` of `MBArt(.painting(painting))` cropped 2 : 1 above the content (DESIGN.md 10.3, last paragraph), band height 84.
  5. Extras drawn under the sentence, only when present:
     - Choices: when `event.choices` is not empty, a row of `MBChip`s (at most 2), each running `onOpen` for `.open` actions (an E-card never carries `.answer`; questions are D-cards or alarms).
     - Seal: when `event.seal != nil` (for example "Renewed"), an `MBSeal` at the top-right, entering with `sealLand` 0.35 s after the card.
     - Team strip (when `event.team != nil`; people rows of 5-3 and 5-4): one row under the sentence: up to 5 `MBPortrait(size: .xs)` of `team.faces` overlapping by 8 pt, then "Team" `micro` `MB.inkFaint` with the count (`Text("\(count)")` in `rowFigure` with `.contentTransition(.numericText(value:))`, rolling from `countBefore` to `countAfter`), then "Wages a month" `micro` with `MBRollingFigure(value:currency:role: .rowFigure, kind: .cost)` rolling from `wageBefore` to `wageAfter`. The join and leave motions of decision 5.3 are in 5-3 and 5-4's beat tables; the card draws them from `event.lead` (`leaving`) and `event.team`.
  6. Gestures: tap runs `onOpen(link)` when `event.link != nil` (the host passes `store.open`), with `MBPressStyle`; swipe left more than 80 pt runs `onDismiss` (`center.dismissCard`) with `cardOut` to the left.
  7. The card plays no cue of its own (the center plays `cardLand` or the row's cue when it posts it while Home is visible; the dawn beat covers cards inserted during the turn).
  8. Accessibility: one element, label `title + ": " + text + (amount spoken)` and trait `.isButton` when it has a link (DESIGN.md 6.8: "Fine: food safety inspection, down 1,200 pounds. Button."); a "Dismiss" custom action.
  9. `static func == ` compares `event` only, so the grid skips redraws of unchanged cards.
- Beats (inserted while Home is visible):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn` (opacity 0 to 1, offset y 24 to 0, scale 0.96 to 1, `MBMotion.enter`); neighbours move by matched geometry | the row's feel (`cardLand` by default; `bigPayment`, `gavel`, `crack`, `dealLost`, `personJoin`, `personLeave`, `rumble`, `rewardRise`, `stamp`, `outcomeGood`, `outcomeBad` per 10.4) | the row's sound |
  | 120 | for a `.gold` edge: `edgeFlash` in `MB.brassHi` (in 0.12 s, hold 0.2 s, out 0.48 s) | none | none |
  | 350 | a seal, when present, lands with `sealLand` (no second cue: `sealLand`'s own cue is muted when the card's row already played one) | none | none |

- Reduce Motion: `cardIn` becomes a 0.15 s fade; the edge flash stays (it is a colour flash, DESIGN.md 7.2); the seal fades in.
- Do not: put an answer chip on an E-card; add a close button (swipe or the two-day rule removes it); make the card taller than its content (`.fit`); use `GeometryReader` inside the card.
- Bugs to fix in passing: `Core/GameStore+Popups.swift:72` (30 Nov) draws a non-bad alert from the Tax office or Your broker as an amber warning triangle; such rows now take their family tone (`.law` `MB.info`, `.economy` `MB.info`).
- Proof: gallery rows `ev.bigPayment`, `ev.inspectionFine`, `ev.rivalOpens`, `ev.managerResigns` on the showcase Home (5-Q screenshot `S5-cards`): four cards, one gold-edged with the windfall band (or no band while the painting is missing), one with a greyed portrait, one with two crests.
- Size: M

---

### 5-E. The moment

- Goal: a milestone rises as the black-glass card edged in glowing gold over the dimmed game, crests joined by a gold thread, a seal landing with a thud and the figure rolling to rest.
- Files:
  - Create: `Design/Events/MBMoment.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `MBMoment.swift` holds `enum MBMomentLayout { case contract, tender, sale, listing, exit, trophy, threshold, rank }` (DESIGN.md 6.9 table), `struct MBMomentStage: View` (reads `center.stage` when its level is `.moment`), `struct MBMomentCard: View` and the `momentRise` choreography as `struct MBMomentRise` (a `@State` phase machine driven by `keyframeAnimator` and `withAnimation` completions; no `Task.sleep` drives a visible value, DESIGN.md 7.10 rule 7; waits between beats use `Motion.sleep`, which the slow switch stretches).
  2. Stage layers, bottom to top, exactly as DESIGN.md 6.9: `MB.groundDeep`; the painting when `event.painting != nil && event.paintingUse == .behind` (`MBArt(.painting(id))`, aspect fill, top-aligned, opacity 0.55, masked to clear from 55% to 85% of the height); centre bloom; top and bottom glows; `MBRays`; three rings (radius 214, 268 dashed, 330); `MBGoldDust` far; `MBTag(text: moment.tag)` at y = 78; title `moment.headline` in `momentTitle` at y = 113 (gradient text #FFFDF7 to #EBDCBC, shadow `MB.brassHi` @28% radius 9); the card; `MBGoldDust` front; the copy (`body` weight 500 in `MB.inkSoft`, each `moment.bold` run in `bodyStrong` `MB.ink`, centred, 30 pt side margins); "Continue" `MBPrimaryButtonStyle(.large)` with the trailing arrow circle, 26 pt side margins, 50 pt above the bottom. Card size: 338 × 346 at y = 234 on 390 × 844; elsewhere width = screen − 52, vertically centred between title and copy.
  3. Card (`mbGlassCard()` gold edge), common parts as DESIGN.md 6.9: two `MBCrestWell` 78 overlapping the top edge by half (left 25 pt in: `event.crest`; right 25 pt in: the other party, carried in `event.lead` as `.crestPair(left, right)`); the gold thread (cubic sagging 27 pt, `MB.Stroke.thread`, gradient `MB.brass`, `MB.brassSpark`, `MB.brass`, a 4 pt blurred copy @70% rasterised once, a dashed echo 3 pt below @50%); `MBSeal(text: event.seal)` centred at y = 21; names row at y = 50 (`moment.leftName` / `moment.rightName` in `name`, roles in `overline` `MB.inkFaint`); `moment.figureLabel` in `overline` `MB.brass` at y = 106; the figure in `displayFigure` (gradient #FFFFFF to #F1E3C3, shadow `MB.brassHi` @34% radius 8); the underline (270 wide, 2 pt gradient stroke clear → `MB.brass` @80% → `MB.brassHi` → #FFF8E4, 5 pt blurred copy @75%, a four-point glint at its tip); `moment.perLine` in `caption` weight 600; the bottom well (58 high, `mbWell`) with `wellLeft` at the left, `wellRight` at the right and `MBTermCapsules(total:done:)` under them when `moment.term != nil`.
  4. Layout differences (DESIGN.md 6.9 table): `.trophy`, `.threshold`, `.rank` draw one centred 96 pt well instead of two crests and no thread (`MBArt(moment.centerArt)` inside, or `moment.centerText` in `displayFigure` for a level number); `.threshold` and `.rank` draw no seal (the tag carries it) unless `event.seal` is set (rich list top ten sets "Top ten"); `.listing` puts `MBIconView(.exchange)` in the right well instead of a crest.
  5. The figure by `moment.figure`: `.money(v, code)` is `MBRollingFigure(value: v, currency: code, role: .displayFigure, kind: .amount)` rolling from 0 with `.easeOut(duration: 0.7)` (DESIGN.md 7.6, "inside moments"); `.rank(n)` is `Text("No. \(n)")` with `.contentTransition(.numericText(value: Double(n)))`, counting from `n + 40` down to `n`; `.count(n, unit)` and `.level(n)` count from 0 to n with `numericText`, unit beside in `caption` `MB.inkFaint`.
  6. Pages: when `moment.pages` is not empty (business awards), Continue first moves to the next page: the card does `cardOut` to the left and the next page's card `cardIn` from the right, then that page plays beats 0.35 to 2.20 again (stage layers stay). After the last page, when `moment.closingList` is not empty, a final page shows the list as `MBRow`s inside one `mbGlassCard` ("Also won", one row per line). The `.alsoToday` moment uses that final-page form only: headline "Also today", rows from `closingList`.
  7. Dismiss: Continue, or a tap anywhere after the choreography has finished, calls `center.resolve(event.id, choice: nil)` with the exit of DESIGN.md 7.3 (card scale 1 to 0.96, offset y 0 to 24, opacity 0 on `exit`; stage fades 0.2 s). A tap during the choreography jumps to the last frame (every state set to its end value inside one `withAnimation(MBMotion.fade)`); the cues still due are not played.
  8. Prewarm: in the stage's `onAppear`, `await MBArtLoader.shared.prewarm([.painting(id)] + crests, pixelSize:)` is started before beat 0.00 completes; the painting layer fades in over 0.25 s when it arrives (it never delays the beats).
  9. Accessibility: modal (`.accessibilityAddTraits(.isModal)`); focus on the title; the card is one element read as DESIGN.md 6.9 ("Contract signed. Hughes Ltd and Thomas Services. Contract value 48,000 pounds a year. 12-month term, February 2027 to January 2028."): build the label from `headline`, the two names, `figureLabel`, the spoken figure, `perLine`, `wellLeft`, `wellRight`; then Continue. Escape gesture dismisses.
- Beats (`momentRise`, DESIGN.md 7.2; about 2.4 s; times from the stage becoming visible):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | scrim to full `MB.groundDeep` in 0.25 s; centre bloom rises (0.4 s); dust starts | `momentRise` | `momentRise` |
  | 150 | `MBTag` drops in (offset y -10, `enter`); title rises 12 pt and fades in (`enter`) | none | none |
  | 350 | card: scale 0.94 to 1, offset y 24 to 0 (`enter`); gold edge draws from top centre both ways (`trim`, 0.5 s `draw`); top flare fades in | none | none |
  | 600 | `crestPop` for both crests (one centred well for `.trophy`, `.threshold`, `.rank`) | (part of `momentRise`'s pattern at 0.60) | none |
  | 850 | thread draws from each crest to the middle (0.25 s `draw`); at 1,100 the ends meet and `sealLand` plays (no thread and no seal for single-well layouts) | `moment.landFeel` (`sealThud`; `bell` for a listing; `rewardRise` for trophy, level, rank; `figureLand` is kept for 1,800) | `moment.landSounds` (`stamp`; `signature` then `stamp` 120 ms later for a contract; `closingBell` for a listing; `reward` for trophy, level, rank) |
  | 1,100 | figure rolls from 0 to its value over 0.7 s | ticks from `moneyIn(size)` (money figures only) | none |
  | 1,800 | underline draws left to right (0.2 s), glint on its tip | `figureLand` | `figureLand` |
  | 2,000 | bottom well appears; `MBTermCapsules` 35 ms apart, the done ones light | none | none |
  | 2,200 | copy fades in (0.2 s); Continue arrives with `cardIn` and starts to breathe | none | none |
  | idle | rays turn, dust drifts, seal and underline tip shimmer (`rays`, `dust`, `sealShimmer`) | none | none |

  Haptic priority (DESIGN.md 8.4 rule 3) drops lower requests while `momentRise` plays; the seal's `sealThud` has higher priority and plays.
- Reduce Motion: one 0.15 s cross-fade straight to the final frame: no count-up (figure shows its value), no dust drift, no rays turning, no thread draw; `momentRise` and `landFeel` haptics and the `momentRise` and first `landSounds` cue still play, 0.15 s apart (DESIGN.md 7.2 RM).
- Do not: start any beat, cue or timer before the stage is visible; use confetti, coins or paper (decision 2.4 and 5.4); animate a shadow radius, blur or gradient stops per frame (blurred layers are rasterised once, DESIGN.md 7.10); run two particle layers beyond the two `MBGoldDust` layers of the stage; let a tap outside the card dismiss before the choreography ends (it skips to the end instead).
- Bugs to fix in passing: `Design/Celebration.swift:42` confetti and `Design/Celebration.swift:182-183` the reward roll that never rolls (`CountedFigure` does not count on first appearance); `Features/Reports/ReportPrompt.swift:125, 151` two trophy badges on one card. All three go with the old views in 5-W; the moment replaces them.
- Proof: 5-Q clips `testF52_MomentContract` (`ev.contractSigned`, `-ui-slow 4`, window 10 s): frames match the beat table (tag before card, crests at about 600 ms real time, seal at about 1,100, underline at 1,800, Continue at 2,200); `testF53_MomentReduced` (`-ui-reduce-motion YES`): no frame between the first faint frame and the final frame; screenshot `S5-moment-awards` after tapping Continue once on `ev.businessAwards` shows page 2.
- Size: L

---

### 5-F. The alarm

- Goal: a crisis drains the colour from the game, the card it is about pulses red and rises, then a red-and-gold alarm states what happened and what it costs, and waits for an answer.
- Files:
  - Create: `Design/Events/MBAlarm.swift`
  - Change: none
  - Delete: none
- Build:
  1. Requires 5-B. `MBAlarm.swift` holds `struct MBAlarmStage: View` (reads `center.stage` when its level is `.alarm`) and `struct MBAlarmCard: View`, and the `alarmStrike` choreography (the stage part; the grid part is 5-G).
  2. Stage: `MB.alarmGround`; the painting when present (`MBArt(.painting(id))`, aspect fill, top-aligned, opacity 0.45, `.saturation(0.8)`, masked clear from 50% to 80% of the height); a `RadialGradient` `MB.alarm` @22% to clear behind the card; `MBGoldDust` far only, at 40% opacity; no rays.
  3. Card: `mbGlassCard(edge: .alarm)` with shadow `MB.alarmGlow`, width = screen − 32. Top: a 64 pt well with `MBIconView(event.alarm.glyph)` at 30 pt in `MB.alarmHi`; title `event.title` in `momentTitle` `MB.alarmInk` (always the event's own title, never a shared one); the company as `MBCrestWell(art: event.crest, size: 44)` + its name in `name` (omitted when `companyID == nil`); when `alarm.picture != nil` an `MBPictureBand` of that picture (height 84) above the glyph well; "What it costs" (`alarm.costLabel`) in `overline` and `alarm.cost` as `MBRollingFigure(value: -cost, ..., role: .displayFigure, kind: .change)` rolling down from 0 in `MB.loss` with `alarm.costSuffix` in `caption` beside it; `alarm.paragraph` in `body`.
  4. Extras, each only when present: `alarm.ring` as `MBRingGauge(value: fraction, label: label, tone: .caution, size: 44, style: .thinning)` beside the cost with its label in `micro`; `alarm.portraits` as a row of up to 6 `MBPortrait(size: .s)` in the leaving state, overlapping by 10 pt, with "+N" for the rest (strike); `alarm.tally` as the `MBBoardTable` tally bar alone (8 pt capsule `MB.well`, yes fill `MB.litBrass` from the left, no fill `MB.inkFaint` from the right, 2 pt `MB.ink` tick at 50% with "50%" `micro`); `alarm.seal` as `MBSeal(text:)` with `tone: .alarm` under the title, landing with `sealLand` at beat 1,800 (its cue is muted: the alarm cue already played).
  5. Choices: each `event.choices` item full width, 8 pt apart: `.primary` → `MBPrimaryButtonStyle(.regular)`, `.secondary` → `MBSecondaryButtonStyle(.regular)`, `.hold` → `MBHoldButton(title:, doneTitle:, tone: .danger, action:)`; each shows its cost at the trailing end as `smallFigure`. No choices → one `MBPrimaryButtonStyle(.regular)` "Understood" with action `.dismiss`. A tap calls `store.perform(choice.action, for: event)` (5-W) and then `center.resolve(event.id, choice: choice.id)`.
  6. It cannot be dismissed by a tap outside, a swipe or the escape gesture.
  7. Exit: `cardOut` on `exit`; `center.resolve` clears `gridEffect`, and the grid regains colour in 0.3 s (5-G).
  8. Accessibility: modal; announcement `"Alarm: " + title`; the cost is read with its spoken amount; each choice a button whose label includes its cost.
- Beats (`alarmStrike`, DESIGN.md 7.2; the grid lines are drawn by 5-G):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | the game loses its colour (`saturation` 1 to 0, 0.3 s) | none | none |
  | 100 | on Home: the affected card's edge pulses `MB.alarm` twice (0.25 s each) and the card moves to the top (grid reorder on `MBMotion.enter`) | none | none |
  | 700 | stage fades in (0.2 s); the card arrives with `cardIn` | none | none |
  | 950 | the card settles | `alarm` (the heavy double thud) | `alarm` |
  | 1,100 | the cost rolls down from 0 (0.7 s); ring and portraits appear with `rowStagger` | none | none |
  | 1,800 | seal (when any) lands | none | none |

- Reduce Motion: stage and card fade in together in 0.15 s; the colour drain happens in 0.15 s; the cost shows its final value; haptic and sound kept.
- Do not: reuse one title for every alarm (the bug this replaces); allow dismissal without a choice; show toasts over the alarm; use `MB.alarm` anywhere outside this file and 5-G (DESIGN.md 2.8: alarm red is used nowhere else); interrupt a moment that is on screen.
- Bugs to fix in passing: `Features/Root/GamePopups.swift:257` hard-coded "About to be sold" title with the title repeated below (`:261`); `Features/Root/GamePopups.swift:267` "Open the company" has no accessibility identifier (every choice here gets `alarm-choice-<index>`); the alarm entrance used a 0.2 s fade only (`Design/PopupHost.swift:111-119`).
- Proof: 5-Q clip `testF54_Alarm` (`ev.aboutToBeSold`, `-ui-slow 4`, window 8 s): colour drains before the stage arrives, the title reads "Albion Ltd is about to be sold" (the sample's own title), the cost rolls down; `testF55_AlarmReduced`: no frame with a half-offset card; screenshot `S5-alarm-strike` (`ev.strike`) shows the row of greyed portraits and " a day" beside the cost.
- Size: M

---

### 5-G. Home grid reactions

- Goal: the Home grid itself answers the worst news: it greys out for an alarm with the affected company pulsing red at the top, and powers down card by card at the end of a career.
- Files:
  - Create: none
  - Change: `Design/Components/MBCardGrid.swift`
  - Delete: none
- Build:
  1. Requires 5-B and stage 4's `MBCardGrid`. In `MBCardGrid` add `@Environment(MBEventCenter.self) private var center` and `@Environment(\.mbMotion) private var motion`.
  2. Alarm strike: when `center.gridEffect` is `.alarmStrike(companyID, _)`: the whole grid gets `.saturation(0)` animated on `MBMotion.resolved(.fade, ...)` with duration 0.3 s (`.easeInOut(duration: 0.3)` read through `MBMotion.resolved`); the cell whose `MBGridItem.id == "company-\(companyID)"` keeps saturation 1 and gets an `MB.alarm` 2 pt edge overlay that pulses opacity 0 → 1 → 0 twice (0.25 s each, `keyframeAnimator`), starting 0.1 s after the effect began. Moving that card to the top is stage 4's order rule 1 (`HomeSummary` reads `center.stage?.companyID`); this package only draws.
  3. When `gridEffect` becomes nil the saturation returns to 1 over 0.3 s.
  4. Power down: when `gridEffect` is `.powerDown(started, cardCount)`: each cell, counted from the last item in array order to the first, gets `.saturation(0)` and `.brightness(-0.5)` animated `easeInOut(0.25)` with delay `Double(rank) * 0.09` where rank 0 is the bottom cell; ranks above 7 use the delay of rank 7. The cell with id `"networth"` (the hero, stage 4's id; `grep -n "networth" Features/Home` to confirm the id, and use the id found) gets `opacity(0)` at 0.90 s (`MBMotion.fade`), because the game-over stage draws its travelling copy (5-K).
  5. Nothing else changes in the grid.
- Beats: the grid lines of `alarmStrike` (0 and 100 ms) and of `powerDown` (0 to 0.88 s; 5-K holds the full table).
- Reduce Motion: alarm: the saturation change is a 0.15 s cross-fade and the edge shows steady (no pulse); power down: all cards dim together in 0.3 s.
- Do not: animate a shadow or blur on cells (DESIGN.md 7.10); reorder the grid here; touch any other file.
- Bugs to fix in passing: none recorded for this file.
- Proof: covered by `testF54_Alarm` (grey grid with one red-edged card in the frames before the stage) and `testF56_GameOver` (cards dim bottom to top).
- Size: S

---

### Rules for the family packages 5-1 to 5-15

- Each family package creates one file `Design/Events/Families/MB<Name>Events.swift` holding `@MainActor enum MB<Name>Events` with exactly two members: `static func build(_ row: EventRow, _ src: MBEventSource, _ ctx: MBEventContext) -> MBEvent?` (returns nil for a row it does not own) and `static let samples: [MBEventSample]` (one sample per owned row, fixed names and numbers, no engine). Some also add a factory (`enum MBEventFactory` extension in the same file) or change one more file, named in their Files line.
- `build` starts from `var e = MBEventKit.base(row, id: <id>, ctx)` and fills only the fields listed. Event ids: `"msg-\(messageID)"` for messages, `"note-\(abs(text.hashValue))-\(ctx.absoluteDay)"` for notes and report lines without an id, `"cele-\(c.id)"`, `"unlock-\(p.id)"`, `"pay-\(ctx.absoluteDay)"`, `"wx-\(w.countryCode)-\(w.week)-\(w.kind)"`, `"ans-\(m.id)"`, `"ui-\(UUID().uuidString)"` for notices and factories.
- Texts shown to the player come from the engine through `ctx.engine.displayText(_:companyID:)` and `.tidyMoney`; never write new English sentences except the titles and labels given here.
- An amount comes from `MBEventKit.amount(in: body or note text, currency: MBEventKit.currency(ctx, companyID:))` unless the package says otherwise; then `MBEventKit.withSize(&e, change: amount, netWorth: ctx.netWorthBefore)`.
- A row's decision-card look (the D-card lead, edge and caption) is not built here: 5-15 builds every D-card look.
- Every sample's `make` returns a complete event with sample names "Albion Ltd" (the player's company, crest `.file("trade.cafe")`), "Thomas Services" (the other party, crest `MBEventKit.rivalCrest("Thomas Services")`), "Maria Lopez" (a person, face `FaceKey("c12")`), currency "GBP", amounts as written in each package.
- Proof for every family package: the gallery row `ev.<row>` for each owned row fires through `MBEventCenter` at the row's real level (5-Q); the package lists the screenshots or strips that must show.

---

### 5-1. Money in

- Goal: money arriving is the event: the amount shows large, the figure it lands in rolls with a gain flash, the ticks and the coin tone grow with the sum, and a large payment gets a gold-edged card.
- Files:
  - Create: `Design/Events/Families/MBMoneyInEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `daySales`, `bigPayment`, `goodAutoEvent`, `dividendIn`, `quarterlyResults`, `startupExit`, `fundClosed`, `deferredSaleMoney`.
  1. `daySales`: return nil (the day turning and the morning card's "Profit today" tile carry it; DESIGN.md 10.4).
  2. `bigPayment` (source `.payment(amount, from, companyID)`): title "Payment from " + `from`; text: the company's name + " was paid in full."; `amount`, `currencyCode` of the company's currency; `companyID`; `lead = .glyph(.coinIn)`; `edge = .gold`; painting `moment.windfall` as `.band`; `link = .company(companyID, nil)`; `withSize`. Cue from the catalog (`bigPayment` / `till`), not the sized money cue.
  3. `goodAutoEvent` (message or journal): title = the message title; text = the first sentence of the body; amount from the body; `companyID`; `lead = .glyph(.coinIn)`; `link = .company(companyID, nil)`; `withSize`. When `e.size == .xl`: `level = .card`, `component = .eventCard`, `edge = .gold`, feel `.bigPayment`, sound `.till` (DESIGN.md 8.3: XL money in also posts a gold-edged card).
  4. `dividendIn` (note): title "Dividend"; text = the note; amount from the note; `companyID`; toast; `withSize`; `link = .groupEntity(companyID: companyID, section: "boardroom")` when `companyID != 0`.
  5. `quarterlyResults` (message): card; title = message title; text = first sentence of the body; `lead = .glyph(.exchange)`; `pill = MBEventPill(text: message.tone == "bad" ? "Below plan" : "On plan", up: message.tone == "bad" ? false : true)`; `link = .company(companyID, nil)`.
  6. `fundClosed` (message): card; title "Fund closed"; text = body; amount = the number after "got back " (regex `got back ([0-9]+)`, the fund writes raw whole numbers), as home currency; `tone` from the message; `lead = .glyph(.coinIn)`; `withSize`.
  7. `deferredSaleMoney` (note): toast; title ""; text = note; no amount; feel `.moneyIn(.m)`, sound `.coinIn(.m)`.
  8. `startupExit` (note `"Exit: <name> was acquired. Your stake pays <n> (<x>x)."`): moment, layout `.exit`, seal "Exit", painting `moment.exit` behind. `name` = text between "Exit: " and " was acquired"; `n` = regex `pays ([0-9]+)`; `x` = regex `\(([0-9.]+)x\)`. `moment`: tag `MBEventKit.tag("Exit", ctx)`, headline "Startup acquired", leftName `name`, leftRole "Your startup", rightName "Buyer", rightRole "Acquirer", figureLabel "Your stake pays", figure `.money(n, home code)`, perLine nil, wellLeft "Multiple on money in", wellRight `x + "x"`, copy `name + " was acquired. Your stake pays " + formatted n + "."`, bold `[name, formatted n]`. Crests: both nil (wells show the family glyph).
  9. `samples`: bigPayment 12,400 from Northgate Offices; goodAutoEvent "A client paid early" +3,200; goodAutoEvent XL +2,400,000 (gold card); dividendIn 18,000; quarterlyResults good; fundClosed got back 1,450,000; deferredSaleMoney; startupExit pays 640,000 (2.3x).
- Beats (a money toast during play; the moment rows use 5-E's table):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | toast enters with the amount in `cardFigure`; the engine value has already changed, so every visible `MBRollingFigure` of cash, net worth or the company's profit starts rolling with a `MB.gain` flash (in 120 ms, out 480 ms) and its `MBDeltaLabel` rises 12 pt over 900 ms | `moneyIn(size)`: S one tick, M two, L three, XL three plus a heavy one at 240 ms | `coinIn(size)` (`coin_in_s`, `_m`, `_l`; XL plays `_l`) |
  | 500 | figures settle (spring 0.50 / 0.82) | none | none |
  | 2,000 to 4,000 | toast leaves | none | none |

  Big payment card (posted at dawn, or at once during play): `cardIn` at 0 with `bigPayment` / `till`; `edgeFlash` in `MB.brassHi` at 120 ms.
- Reduce Motion: toast fades; figures cross-fade to their new value with the colour flash kept and the delta label fading in place; cues unchanged.
- Do not: fly coins, chips or receipts (decision 2.4); play the money cue a second time from a rolling figure (`MBRollingFigure` callers pass `feedback: false` for changes an event already announced; DESIGN.md 8.4 rule 1 also keeps one per frame); show a toast for a day's sales.
- Bugs to fix in passing: `GameStore.swift:194, 510-515` (30 Nov) `paymentNotice` computed and never drawn; `GameStore.swift:205-209, 516-521` `homeEvents` never drawn. Both are deleted by 5-W; this package's `bigPayment` row is what the player sees instead.
- Proof: `S5-money` screenshot after firing `ev.goodAutoEvent` from the Bank app (5-Q): the pill shows "+£3,200" in `cardFigure` and the balance is green mid-roll in the frame strip `testF60_MoneyIn` (`-ui-slow 4`).
- Size: M

---

### 5-2. Money out, and cash running low

- Goal: money leaving reads as clearly as money arriving, and the player sees the cash figure turn amber, then red, before the bank calls.
- Files:
  - Create: `Design/Events/Families/MBMoneyOutEvents.swift`, `Design/Events/MBCashTint.swift`
  - Change: `Features/Phone/BankAccountView.swift`
  - Delete: none
- Build: rows owned: `badAutoEvent`, `deliveryTrouble`, `supplierChange`, `contractPenalty`, `cashLow`, `purchasePaid`, `orderFilled`.
  1. `badAutoEvent`: as `goodAutoEvent` of 5-1 with `lead = .glyph(.coinOut)`; amount negative (the body's amount, sign forced to minus); XL becomes a card with `edge = .plain` (a gold edge is for money in only) and feel `.moneyOut(.xl)`, sound `.coinOut(.xl)`.
  2. `deliveryTrouble`, `supplierChange`: toast; title = message title; text = first sentence of body; `supplierChange` has `crest = MBEventKit.rivalCrest(message.from)` and no feel (catalog); `deliveryTrouble` sized by the body's amount when present, else feel `.moneyOut(.s)`.
  3. `contractPenalty`: toast; title = message title; text = body; amount from body, negative; `withSize`; `crest = rivalCrest(message.from)`.
  4. `cashLow` (source `.cash(stage)`, posted by 5-W when the stage rises): toast, tone `.warn`; `.low`: text "Cash is low. A bill waits until tomorrow."; `.critical`: text "Your account is below zero."; `link = .bank(.personal, .statements)`; feel `.cashLow`, sound `.cashLow`; for `.critical` set `e.caption = "twice"` and the toast host plays `.cashLow` twice 0.5 s apart when `caption == "twice"` (DESIGN.md 8.2: played twice when it turns red). Do not show `caption` text on a toast.
  5. `purchasePaid`, `orderFilled`: samples only (stage 8 draws `MBReceipt` and the Filled seal in place); `build` returns nil.
  6. `MBCashTint.swift` (NEW): `struct MBCashTint: ViewModifier` with `@Environment(MBEventCenter.self) private var center`, `let rest: Color`; body `content.foregroundStyle(color).animation(MBMotion.resolved(.flashIn, ...), value: center.cashStage)` where `color` is `rest` for `.ok`, `MB.caution` for `.low`, `MB.loss` for `.critical`; and `extension View { func mbCashTint(rest: Color) -> some View }`. Comment: `/// The player's cash figure: amber when a bill had to wait, red below zero.`
  7. `BankAccountView.swift:19` (30 Nov): the "Balance" `Figure` takes `tint: d.balance < 0 ? P.loss : P.ink`; replace that tint with `.mbCashTint(rest: P.ink)` applied to the figure view and drop the tint argument (keep `P.ink` as the argument if the initialiser requires one). Stage 8 rebuilds this screen and keeps `mbCashTint` on the balance hero.
  8. Home: `grep -n "cashTightLine" Features/Home/HomeView.swift`; when found, delete the line `if e.cashIsTight { cashTightLine }` and the `cashTightLine` property (the toast and the tinted figure replace the invisible warning).
  9. `samples`: badAutoEvent −2,800 "Fuel prices jumped"; deliveryTrouble "Delivery held at the border"; supplierChange "Northgate Foods raised its prices"; contractPenalty −4,000; cashLow low; cashLow critical.
- Beats: money-out toast as 5-1's table with `moneyOut(size)` (S one tick, M two falling, L three falling, XL plus a 0.15 s rumble) and `coinOut(size)`, the figures flashing `MB.loss`. Cash low:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | warn toast enters; the cash figure's colour moves to `MB.caution` on `flashIn` | `cashLow` | `cashLow` |
  | 500 | (critical only) the figure moves on to `MB.loss` | `cashLow` again | none |

- Reduce Motion: toast fades; the tint change is a colour change and stays.
- Do not: tint any figure other than the player's cash (net worth and company figures keep their colours); post `cashLow` again while the stage stays the same.
- Bugs to fix in passing: `GameStore.swift:478` (30 Nov) cash turning tight plays a warning haptic and sound and shows nothing; `Features/Home/HomeView.swift:25, 58-63` the only visible trace is one caption line on Home.
- Proof: launch `-showcase -ui-calm -ui-event ev.cashLow.critical` (5-Q adds the two sample ids `ev.cashLow.low` and `ev.cashLow.critical`, which also set `center.setCashStage`) then `-ui-open app:bank`: screenshot `S5-cash-red` shows the balance in `MB.loss` and the toast.
- Size: M

---

### 5-3. A person joins

- Goal: a person joining is a face: the portrait leads the card, then slides into the team strip while the headcount and the wage bill roll.
- Files:
  - Create: `Design/Events/Families/MBPeopleJoinEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `appointed`, `serviceStory`, `partnerJoins`, `hireSigned`.
  1. Team strip helper (private): for `companyID`, `faces` = up to 5 `FaceKey`s of the company's manager and staff from `ctx.engine.state.people[id]?.faceKey` (manager first, then staff in array order, skipping the newcomer); `countAfter = co.staff.count + (co.managerID == nil ? 0 : 1)`; `countBefore = countAfter - 1`; `wageAfter = co.staff.reduce(0) { $0 + $1.monthlyWage } + co.managerMonthlyWage`; `wageBefore = wageAfter - newcomerWage` where `newcomerWage` is the newcomer's `monthlyWage` (staff) or `co.managerMonthlyWage` (manager); currency code of the company's currency.
  2. `appointed`: card; title = message title; text = first sentence of body; the newcomer is the person in the message data (`sid`, `npc` or `pid`, as `inboxFace` reads them) or, for "X takes over Y", the company's manager; `face` and `lead = .portrait(face, size: .l, leaving: false)`; `team` from step 1; `link = .company(companyID, .staff)` (`grep -n "case staff" Features/Companies` for the `CompanySection` case name; use the one found).
  3. `serviceStory`: toast; title ""; text = message title; `face` from the message (`MBEventKit.face(of:ctx)`); no feel; sound `.toast`.
  4. `partnerJoins` (message "X joined Y"): card; `face = MBEventKit.face(named: X, companyID: 0, ctx)` (nil draws the glyph); lead `.portrait(face, size: .l, leaving: false)`; `team` nil; `link = .groupEntity(companyID: companyID, section: "boardroom")`.
  5. Factory for stage 7: `extension MBEventFactory { static func hireSigned(companyID: Int, personID: Int, ctx: MBEventContext) -> MBEvent }` (create `enum MBEventFactory {}` in this file; other packages add extensions): card, row `.hireSigned`, title the person's name + " joins " + company name; text the role; face, `.l` lead, `team` from step 1; `link = .company(companyID, .staff)`. Stage 7's Team screen does not post it (the portrait slides into the wall there); it posts only when the hire is signed from another screen.
  6. `samples`: appointed (Maria Lopez appointed as manager of Albion Ltd, team 6 → 7, wages 14,200 → 16,900), serviceStory, partnerJoins, hireSigned.
- Beats (card with a team strip):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; the portrait (96 pt) is in the lead | none | none |
  | 350 | the portrait's ring flashes `MB.brassHi` once (0.6 s, `MBPortrait` new state) | none | none |
  | 450 | a 28 pt copy of the face leaves the lead and travels to the end of the team strip (0.42 s, `MBMotion.zoom`); the strip's last face makes room (offset 8 pt, `enter`) | none | none |
  | 870 | the copy lands in the strip; the team count rolls n − 1 to n and the wage bill rolls to its new value | `personJoin` | `personJoin` |

  The card's arrival cue is replaced by the landing cue (the catalog's `personJoin` plays at 870, not at 0).
- Reduce Motion: the card fades in with the face already in the strip; count and wage cross-fade; cue at 0.
- Do not: use any of the 30 paintings (decision 5.3); invent a face when none is found (draw the `.personPlus` glyph well).
- Bugs to fix in passing: `Businesses/HierarchyHiring.swift:197` an appointment was a plain Inbox mail with no welcome moment (map B5); now a card with the face.
- Proof: strip `testF61_PersonJoins` (`ev.appointed`, `-ui-slow 4`): the 28 pt face travels from the lead to the strip between about 450 and 870 ms real time and the count reads 7 at the end.
- Size: M

---

### 5-4. A person leaves

- Goal: a person leaving greys out and slides away; a rival trying to take your best person pulls at their portrait.
- Files:
  - Create: `Design/Events/Families/MBPeopleLeaveEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `workerQuit`, `poachAttempt`, `managerResigns`, `retirement`, `strike`, `partnerLeaves`.
  1. `workerQuit` (note "X left Y."): card; title X + " left"; text = the note; `face = MBEventKit.face(named: X, companyID: companyID, ctx)`; `lead = .portrait(face, size: .m, leaving: true)`; `team` with counts reversed (`countBefore = countAfter + 1`, `wageBefore = wageAfter + the leaver's last wage`, or `wageBefore = wageAfter` when the wage is unknown); `link = .company(companyID, .staff)`.
  2. `managerResigns`, `retirement` (information form), `partnerLeaves`: card; title = message title; text = first sentence; face from the message or by name; `lead = .portrait(face, size: .l, leaving: true)`; `link` to the company's staff section (`partnerLeaves`: `.groupEntity(companyID:, section: "boardroom")`).
  3. `poachAttempt`: always a question; 5-15 draws the D-card with `lead = .portraitWithCrest(face, crest: MBEventKit.rivalCrest(<rival name>))` where the rival name is the message sender for "X wants to hire your manager" and the text after "A rival wants to hire " is the person. This package's `build` returns the event with that lead for 5-15 to read (`MBPeopleLeaveEvents.build` returns component `.decisionCard`).
  4. `strike` (note "Staff at Y went on strike for two weeks."): alarm; title "Strike at " + Y; `alarm = MBAlarmContent(glyph: .personMinus, costLabel: "What it costs", cost: lost daily revenue, costSuffix: " a day", paragraph: the note, ring: nil, portraits: up to 12 staff faces of Y, tally: nil, seal: nil, picture: nil)`; cost = `co.lastWeekRevenue / 7 * 0.6` (the strike caps output at 40%, `Events/StrategicDecisions.swift:357` `cap(&s, x, 0.4, 2)`); `choices = [Open the company (.secondary, .open(.company(id, .staff))), Understood (.primary, .dismiss)]`; `persists = true`.
  5. `samples`: workerQuit, poachAttempt (with the rival crest), managerResigns, retirement, strike (8 faces, 1,240 a day), partnerLeaves.
- Beats (leaving card):

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; portrait shown in colour | none | none |
  | 300 | the portrait desaturates to 0 and fades to 0.5 over 0.6 s (`MBMotion.fade` stretched by `.easeInOut(0.6)`) | `personLeave` (a fading 0.3 s rumble) | `personLeave` |
  | 600 | the portrait slides 12 pt to the left and the team count rolls down | none | none |

  Poach D-card (drawn by stage 4's card with 5-15's lead): at 400 ms after the card lands the crest moves 6 pt toward the portrait and back twice (keyframes 0, 6, 0, 6, 0 over 0.8 s), the portrait leans 3 degrees toward it and back: "the rival's crest pulls at the portrait". Cue `cardLand` / `toast` at 0.
  Strike alarm: 5-F's table.
- Reduce Motion: the portrait is grey from the first frame; no slide; no pull (the crest overlaps still).
- Do not: use a painting; show the poach as an alarm.
- Bugs to fix in passing: `Events/StrategicDecisions.swift:357` a strike was one red report line after a green "Done" (map D.14); now an alarm. `Events/EventEffects.swift:85` a quit was a report line only.
- Proof: `S5-strike` screenshot of `ev.strike`; strip `testF62_PersonLeaves` (`ev.managerResigns`): the portrait greys between 300 and 900 ms real time.
- Size: M

---

### 5-5. Deal signed

- Goal: signing, selling, listing and winning rise as the gold card moment with both crests, the gold thread and the seal; the biggest carry their painting.
- Files:
  - Create: `Design/Events/Families/MBDealSignedEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `offerReceived`, `bigMeetingOffer`, `stakeBought`, `contractOffer`, `contractSigned`, `contractRenewed`, `tenderWon`, `listed`, `companySold`, `startupFounded`, `firstCompanyFounded`, `laterCompanyFounded`, `loanApproved`.
  1. `offerReceived`, `bigMeetingOffer`, `contractOffer`: questions (D-cards, 5-15 builds the look). `bigMeetingOffer` is a mail today (`Events/BigMeeting.swift:95`, no options): return a card with `edge = .gold`, crest `rivalCrest(seller)`, painting `moment.contract` as band, text "An offer is on the table for 3 weeks.", `alarm`-free, `link = .inboxMessage(id)`; its "3-week expiry ring" is drawn by 5-15's look when the message is a question, and is omitted for this mail.
  2. `contractSigned` (source `.answer(..., newContractIDs:)` or factory): for each new contract id: `d = ctx.engine.contractDetail(companyID:contractID:)`; moment `.contract`, seal "Signed"; crests: company crest and `rivalCrest(d.contract.customer)`; `moment`: tag `tag("New contract", ctx)`, headline "Contract signed", leftName company name, leftRole "Your company", rightName `d.contract.customer`, rightRole "Client", figureLabel "Contract value", figure `.money(d.worthAYear, code)`, perLine "a year · " + `d.contract.name.lowercased()`, wellLeft "\(weeks / 4)-month term" with `weeks = d.contract.endWeek - d.contract.startWeek`, wellRight start month – end month from `GameCalendar.dateString(week:)` of start and end, term `Term(done: 0, total: max(1, weeks / 4))` capped at 12 capsules, copy "<company> signed a <n>-month <name> contract with <customer> worth <figure> a year.", bold `[company, customer, figure + " a year"]`, landSounds `[.signature, .stamp]`. Painting `moment.contract` behind only when this is the first contract of the career (`ctx.engine.state.companies.allSatisfy { VolumeContracts.contracts($0).count <= 1 }` and the player has no contract other than this one) or `d.worthAYear >= 0.05 * ctx.netWorthBefore` (size XL); else no painting.
  3. `contractRenewed`: card; title = message title; text = body; crest `rivalCrest(message.from)`; `seal = "Renewed"`; feel `.stamp`, sound `.stamp`.
  4. `tenderWon` (report "Award: <title>"): moment `.tender`, seal "Won", painting `moment.tender`; crests company and `rivalCrest(from)` (the buyer); headline "Tender won"; figureLabel "Award value"; figure = amount in the body when present, else `.count(points, unit: "points")` from regex `with ([0-9]+) points`; wellLeft "Start", wellRight "Now"; copy = the body.
  5. `listed`: moment `.listing`, seal "Listed", painting `moment.listed`, `landFeel = .bell`, `landSounds = [.closingBell]`; headline "Listed on the exchange"; figureLabel "Value at listing"; figure: shares × price from the body (`Its N shares trade from today at about P each`: regex `Its ([0-9,]+) shares` and the amount after "about "), `.money(N × P, code)`; wellLeft "You keep", wellRight the percentage from regex `You keep ([0-9]+)%`.
  6. `companySold` (note "Sold X for P to B."): moment `.sale`, seal "Sold", painting `moment.sold`; crests: the sold company's crest (look it up by name among `state.companies` with status `.sold`) and `rivalCrest(B)`; headline "Company sold"; figureLabel "Sale price"; figure P; wellLeft "Yours after debt and tax", wellRight P formatted (the note already carries the proceeds); copy = the note.
  7. `stakeBought`: moment `.contract`, seal "Acquired", painting `moment.acquire`; headline "Stake bought"; figure: the percentage as `.count(pct, unit: "%")` from regex `([0-9]+)%` (the note carries no money); rightName the target from the text.
  8. `startupFounded`: moment `.contract`, one crest (left nil → glyph), seal "Founded" (note ends " is founded as a company of yours.") or "Launched"; painting `moment.launch`; headline "Startup founded" / "Startup launched"; figure `.count(1, unit: "")` is not shown: use layout `.rank` with `centerText` = the first letter of the name; copy = the note.
  9. Factories for stages 6 and 8: `static func founded(companyID: Int, firstCompany: Bool, startupCost: Double, ctx:) -> MBEvent` (rows `.firstCompanyFounded` / `.laterCompanyFounded`: layout `.contract`, one crest, seal "Founded", figureLabel "Start-up cost", figure `.money(startupCost, code)`, painting `moment.founding` only when `firstCompany`, feel `.holdLand`, landFeel `.sealThud`, sound `.signature`, landSounds `[.stamp]`); `static func loanApproved(amount: Double, bankName: String, termMonths: Int, ctx:) -> MBEvent` (layout `.contract`, seal "Approved", crests nil / `.file("icon.bank")` when that file exists else nil, figureLabel "Loan", painting `moment.loan`, term `Term(done: 0, total: min(12, termMonths))`).
  10. `samples`: contractSigned (Hughes Ltd and Thomas Services, 48,000 a year, 12 months, Feb 2027 to Jan 2028: the mock-up), tenderWon, listed, companySold 2,400,000, stakeBought 40%, startupFounded, firstCompanyFounded, loanApproved 250,000, contractRenewed.
- Beats: 5-E's `momentRise` table; the row's `landFeel` and `landSounds` at 1,100 ms (contract: `sealThud` with `signature` then `stamp` 120 ms later; listing: `bell` with `closingBell`). Renewed card: 5-D's table with `stamp` / `stamp` at 0 and the seal at 350 ms.
- Reduce Motion: 5-E's.
- Do not: put a painting behind a later company's founding or a contract that is neither the first nor XL; draw coins, wax or paper.
- Bugs to fix in passing: `Events/CompanySale.swift:157` company sold was a report line only; `Events/Startups.swift:159, 170` founding and launch report lines only; `Notices.swift:47` ("Award: " is a report prefix, so a tender won never surfaced); `Events/PublicCompany.swift:80` listing showed a mail plus a trophy only if the trophy check ran that week.
- Proof: `testF52_MomentContract` (5-E) is this family's strip; screenshots `S5-moment-sold`, `S5-moment-listed` (painting behind when present, else the stage without it).
- Size: L

---

### 5-6. Deal lost

- Goal: a lost deal shows the same parties, greyed and torn away, without a moment.
- Files:
  - Create: `Design/Events/Families/MBDealLostEvents.swift`
  - Change: none
  - Delete: none
- Build: rows owned: `buyerWalked`, `contractLost`, `tenderLost`, `supplierEnded`.
  1. All four are cards with `lead = .crest(art, greyed: true)` where `art` is `rivalCrest` of the other party (the buyer named before " walked away", the message sender, the tender buyer, the supplier), painting `moment.deallost` as band for `buyerWalked`, `contractLost` and `supplierEnded` (not `tenderLost`, DESIGN.md 10.4); title = message title or, for notes, "Deal fell through"; text = first sentence; `link`: the company when `companyID != 0`.
  2. `samples`: one per row.
- Beats:

  | ms | What happens | Haptic | Sound |
  |---|---|---|---|
  | 0 | `cardIn`; the crest is in colour | `dealLost` | `dealLost` |
  | 200 | the crest desaturates and drops to 0.6 opacity over 0.4 s while it slides 6 pt down | none | none |

- Reduce Motion: the crest is greyed from the first frame.
- Do not: post a moment for a lost deal; tear paper (decision 2.4 and 1.3: no paper).
- Bugs to fix in passing: `Events/CompanySale.swift:98, 231`, `Events/GroupDeals.swift:66-67`, `Businesses/ProjectTenders.swift:237` were report lines only.
- Proof: `S5-deal-lost` screenshot (`ev.contractLost` on Home).
- Size: S
