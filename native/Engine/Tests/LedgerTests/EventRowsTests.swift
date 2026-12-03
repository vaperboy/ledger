import XCTest
import GameCore
@testable import Simulation

final class EventRowsTests: XCTestCase {
    static func fx(_ from: String, _ title: String, source: EventFacts.Source = .message, kind: String = "info", tone: String = "n", status: String = "done", options: Bool = false, ev: String = "", did: String = "", sev: Int = 0, co: Int = 0, filler: Bool = false, pack: Bool = false) -> EventFacts {
        EventFacts(source: source, from: from, title: title, body: "", kind: kind, tone: tone, status: status, hasOptions: options, ev: ev, did: did, sev: sev, companyID: co, filler: filler, pack: pack)
    }

    static let fixtures: [(EventRow, EventFacts)] = [
        (.decisionCompany, fx("Harbour Cafe", "Supplier offer", kind: "ask", status: "open", options: true)),
        (.decisionPack, fx("Harbour Cafe", "A visitor asks", kind: "ask", status: "open", options: true, pack: true)),
        (.decisionFiller, fx("Harbour Cafe", "Small choice", kind: "ask", status: "open", options: true, filler: true)),
        (.decisionStrategic, fx("Your advisor", "Expand abroad", kind: "ask", status: "open", options: true, did: "s_expand")),
        (.decisionMisconduct, fx("Your accountant", "Hide some income", kind: "ask", status: "open", options: true, did: "m_tax")),
        (.decisionFollowUp, fx("Harbour Cafe", "After the incident", kind: "ask", status: "open", options: true, ev: "aft_thanks")),
        (.decisionExpired, fx("", "No answer in time on \"Supplier offer\".", source: .note)),
        (.managerHandled, fx("Harbour Cafe", "Fire in the kitchen", kind: "ask", status: "done", options: true, ev: "p_fire_small")),
        (.goodAutoEvent, fx("@", "A good week", tone: "good", co: 1)),
        (.dividendIn, fx("", "Orbit paid a dividend of 100", source: .note)),
        (.quarterlyResults, fx("Stock exchange", "Quarterly results: Orbit")),
        (.companySold, fx("", "Sold Orbit for 100 to Brook", source: .note, tone: "good")),
        (.startupExit, fx("", "Exit: Spark", source: .note)),
        (.fundClosed, fx("Fund", "The fund has closed")),
        (.deferredSaleMoney, fx("", "The money still owed for Orbit arrived", source: .note)),
        (.badAutoEvent, fx("@", "A bad week", tone: "bad", co: 1)),
        (.taxAudit, fx("Tax office", "Audit finished for Orbit")),
        (.inspectionFine, fx("Inspector", "Inspection at Orbit")),
        (.deliveryTrouble, fx("Deliveries", "Parcel late")),
        (.stockLoss, fx("Your insurer", "Stock stolen")),
        (.supplierChange, fx("Orbit", "Acme raised its prices")),
        (.supplierEnded, fx("Orbit", "Supplier ended the supply")),
        (.payrollShort, fx("Orbit", "Payroll short at Orbit")),
        (.loanTrouble, fx("Bank", "Missed loan payment at Orbit")),
        (.loanOnTrack, fx("Bank", "Loan back on track at Orbit")),
        (.lendersWantCash, fx("Your lenders", "Lenders want cash")),
        (.overdraftExceeded, fx("Bank", "Overdraft limit exceeded")),
        (.aboutToBeSold, fx("Creditors", "Orbit is about to be sold")),
        (.companyBankrupt, fx("Orbit", "Orbit has gone bankrupt")),
        (.creditRatingCut, fx("Bank", "Your credit rating has been cut")),
        (.yearEndTax, fx("Tax office", "Tax bill of 100")),
        (.accountFrozen, fx("Your bank", "Account frozen at Orbit")),
        (.workerQuit, fx("", "Ann left @.", source: .note, tone: "bad", co: 1)),
        (.poachAttempt, fx("Rival", "A rival wants to hire Ann")),
        (.managerResigns, fx("Orbit", "Ann has resigned from Orbit")),
        (.appointed, fx("Orbit", "Ann appointed as manager")),
        (.serviceStory, fx("Orbit", "Ann: 5 years at Orbit", co: 1)),
        (.retirement, fx("Orbit", "Ann is retiring")),
        (.strike, fx("", "Staff at Orbit went on strike for two weeks.", source: .note)),
        (.partnerJoins, fx("Orbit partners", "Ann joined Orbit")),
        (.partnerLeaves, fx("Orbit partners", "Ann wants to sell")),
        (.offerReceived, fx("Brook Capital", "Offer for Orbit")),
        (.buyerWalked, fx("Rivals", "The deal did not go through")),
        (.bigMeetingOffer, fx("Brook Capital", "Big meeting: Orbit")),
        (.stakeBought, fx("Rivals", "You bought a rival")),
        (.contractRenewed, fx("Hughes Ltd", "Renewed: Hughes Ltd")),
        (.contractPenalty, fx("Hughes Ltd", "Penalty: Hughes Ltd")),
        (.contractLost, fx("Hughes Ltd", "Contract ended: Hughes Ltd")),
        (.tenderWon, fx("Council", "Award: Bridge works")),
        (.tenderLost, fx("Council", "Not awarded: Bridge works")),
        (.listed, fx("Stock exchange", "Orbit is now listed")),
        (.breakdown, fx("Orbit", "A machine broke", ev: "g_break")),
        (.ransomware, fx("Orbit", "Systems locked", ev: "p_ransomware")),
        (.fire, fx("Orbit", "Fire", ev: "p_fire_small")),
        (.healthScare, fx("Orbit", "Illness spreads", ev: "p_covid_style")),
        (.dataLeak, fx("Orbit", "Customer data has leaked from Orbit")),
        (.premisesDamage, fx("Orbit", "Water in the cellar", ev: "w_rain_leak")),
        (.lawsuit, fx("Orbit", "A customer is suing Orbit", kind: "ask", status: "open", options: true)),
        (.courtWon, fx("District court", "You won against Smith")),
        (.courtLost, fx("District court", "You lost against Smith")),
        (.suedByParty, fx("Orbit", "A claim arrives", kind: "ask", status: "open", options: true, did: "x_claim")),
        (.investigation, fx("Authorities", "Investigation at Orbit")),
        (.scandal, fx("News", "Scandal: Orbit")),
        (.rulesFavour, fx("Lobby", "The rules shift a little in Albion")),
        (.competitionAuthority, fx("Competition authority", "Prices under review")),
        (.antitrust, fx("Your advisor", "Competition filing", kind: "ask", status: "open", options: true, did: "t_antitrust")),
        (.licenceReview, fx("Orbit", "Licence under review", ev: "r_licence_review")),
        (.dirtyTrick, fx("Authorities", "Dirty trick traced")),
        (.tradeAssociation, fx("Guild", "Warning from Guild")),
        (.rivalOpens, fx("Market", "Nero opens next to Orbit")),
        (.rivalPriceCut, fx("Market", "Northline cut prices by 10%")),
        (.rivalBust, fx("Market", "Northline has gone bankrupt")),
        (.rivalGroupMove, fx("Market", "A rival is struggling")),
        (.outvotedSold, fx("Shareholders of Orbit", "Outvoted: Orbit")),
        (.marketEvent, fx("Market", "Demand is up")),
        (.marketCrashWarning, fx("Your broker", "Markets are shaky")),
        (.stormComing, fx("Weather service", "A storm is coming", kind: "ask", status: "open", options: true)),
        (.stormDamage, fx("", "Storm damaged Orbit: about 100", source: .note, tone: "bad")),
        (.weatherForecast, fx("Weather service", "Sunny week ahead")),
        (.countryEvent, fx("Economy", "Taxes change")),
        (.inflation, fx("Economy", "Prices are rising faster than expected")),
        (.macroShock, fx("Orbit", "A recession starts", ev: "m_recession")),
        (.richList, fx("News", "You are on the rich list")),
        (.richListTopTen, fx("News", "Top ten in Albion")),
        (.businessAwards, fx("Business awards", "Orbit wins an award", tone: "good")),
        (.top50, fx("News", "The Top 50 of Albion")),
        (.firstYear, fx("Your accountant", "Orbit has finished its first year")),
        (.annualReport, fx("Annual report", "Your year in review")),
        (.startupFounded, fx("", "Spark is launched.", source: .note)),
        (.emergencyBoard, fx("Emergency board meeting", "Cash is gone")),
        (.meetingItem, fx("Orbit board", "Ann put an item to the weekly meeting: a new van")),
        (.meetingResult, fx("Orbit board", "The weekly meeting decided")),
        (.shareholderQuestion, fx("Shareholders of Orbit", "A vote on the dividend")),
    ]

    func testEveryFixtureMatchesItsRow() throws {
        let e = try GameEngine.showcase(days: 45)
        let s = e.state
        let first = try XCTUnwrap(s.companies.first)
        for (row, base) in Self.fixtures {
            var f = base
            if f.companyID != 0 || f.from == "@" {
                f.companyID = first.id
                f.from = f.from.replacingOccurrences(of: "@", with: first.name)
                f.title = f.title.replacingOccurrences(of: "@", with: first.name)
            }
            if row == .appointed { f.title = "Ann takes over " + first.name; f.companyID = first.id }
            XCTAssertEqual(EventRows.row(f, state: s), row, "\(row.rawValue): \(f.title)")
        }
    }

    func testEveryEngineRowHasAFixture() {
        let celebrationRows: Set<EventRow> = [.trophy, .netWorthThreshold, .profitStreak, .levelUp, .newRank, .careerGoal, .ladderGoal, .ambition]
        let wanted = Set(EventRow.allCases.filter { !$0.isAppSourced && $0 != .otherNews && $0 != .silent && $0 != .contractOffer && !celebrationRows.contains($0) })
        XCTAssertEqual(wanted, Set(Self.fixtures.map { $0.0 }))
        XCTAssertEqual(Self.fixtures.count, Set(Self.fixtures.map { $0.0 }).count)
    }

    func testManagerAnsweredIsNotAnAlarm() throws {
        let s = try GameEngine.showcase(days: 45).state
        XCTAssertEqual(EventRows.row(Self.fx("Orbit", "Fire", kind: "ask", status: "done", options: true, ev: "p_fire_small"), state: s), .managerHandled)
    }

    func testRivalBankruptcyIsNotYours() throws {
        let s = try GameEngine.showcase(days: 45).state
        XCTAssertEqual(EventRows.row(Self.fx("Market", "Northline has gone bankrupt"), state: s), .rivalBust)
        XCTAssertEqual(EventRows.row(Self.fx("Albion Ltd", "Northline has gone bankrupt"), state: s), .companyBankrupt)
    }

    func testUnknownNoteIsSilentAndUnknownMessageIsNews() throws {
        let s = try GameEngine.showcase(days: 45).state
        XCTAssertEqual(EventRows.row(Self.fx("", "Nothing in particular", source: .note), state: s), .silent)
        XCTAssertEqual(EventRows.row(Self.fx("Someone", "Nothing in particular"), state: s), .otherNews)
    }

    func testAppSourcedRowsAreNeverReturned() {
        for (row, _) in Self.fixtures { XCTAssertFalse(row.isAppSourced) }
    }

    func testExpiredTitle() {
        XCTAssertEqual(EventRows.expiredTitle("No answer in time on \"Supplier offer\"."), "Supplier offer")
        XCTAssertNil(EventRows.expiredTitle("Something else"))
    }

    func testCelebrations() {
        func c(_ kind: String, _ title: String, _ art: String) -> Celebration { Celebration(id: 1, kind: kind, title: title, detail: "", reward: "", week: 1, art: art) }
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "Level 3", "milestone.rank")), .levelUp)
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "Net worth passed 1,000", "milestone.networth")), .netWorthThreshold)
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "5 profitable weeks in a row", "milestone.streak")), .profitStreak)
        XCTAssertEqual(EventRows.row(celebration: c("goal", "Open a shop", "goal.career")), .careerGoal)
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "New rank: Merchant", "milestone.rank")), .newRank)
        XCTAssertEqual(EventRows.row(celebration: c("goal", "First profit", "goal.first_profit")), .ladderGoal)
        XCTAssertEqual(EventRows.row(celebration: c("trophy", "Early bird", "trophy.work")), .trophy)
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "Grow to five shops", "ambition.empire")), .ambition)
        XCTAssertEqual(EventRows.row(celebration: c("milestone", "Empire II complete", "ambition.empire")), .ambition)
    }

    func testRealDaysAllClassify() throws {
        var e = try GameEngine.showcase(days: 45)
        var rows = Set<EventRow>()
        for _ in 0..<21 {
            e.nextDay()
            for j in e.takeJournal() { rows.insert(EventRows.row(EventFacts(journal: j), state: e.state)) }
        }
        XCTAssertTrue(rows.contains(.goodAutoEvent) || rows.contains(.badAutoEvent))
    }
}
