import XCTest
import GameCore
import Simulation
@testable import Ledger

@MainActor
final class HomeTodayTests: XCTestCase {
    private func played() throws -> GameEngine {
        var e = try GameEngine.showcase(wealthy: false)
        let before = e
        let out = e.nextDay()
        _ = e.dayReportKept(from: before, fresh: out.newMessages)
        return e
    }

    func testHomeHasOneFixedOrderAndNoArrange() throws {
        XCTAssertEqual(HomePart.allCases, [.shortcuts, .businesses, .today, .profit, .goal, .season, .offer])
        let e = try played()
        let before = HomeSummary.make(e, cards: [], seasonReady: 0).parts
        UserDefaults.standard.set(Data(#"{"order":["offer","profit","businesses","shortcuts"],"hidden":["businesses"]}"#.utf8), forKey: "ledger.home.order")
        defer { UserDefaults.standard.removeObject(forKey: "ledger.home.order") }
        let after = HomeSummary.make(e, cards: [], seasonReady: 0).parts
        XCTAssertEqual(after, before)
        XCTAssertEqual(after, HomePart.allCases.filter { after.contains($0) })
        XCTAssertTrue(after.contains(.businesses))
    }

    func testTheTradingLineIsTheLastDayPlayed() throws {
        let e = try played()
        let last: Double = try XCTUnwrap(e.recentDayProfits.last)
        let line = try XCTUnwrap(HomeTodaySummary.trading(e))
        XCTAssertTrue(line.title.hasSuffix(e.homeCurrency.change(last)))
    }

    func testNoTradingLineBeforeADayIsPlayed() throws {
        let e = try GameEngine.showcase(wealthy: false)
        if e.recentDayProfits.isEmpty { XCTAssertNil(HomeTodaySummary.trading(e)) }
    }

    func testBusinessCardsCarryTodayAndAReason() throws {
        let e = try played()
        let s = HomeSummary.make(e, cards: [], seasonReady: 0)
        XCTAssertFalse(s.companies.isEmpty)
        for c in s.companies {
            XCTAssertEqual(c.today, e.companyDayProfits(companyID: c.id).last)
            XCTAssertLessThanOrEqual(c.faces.count, 3)
            if !c.isOpen { XCTAssertFalse(c.reason.isEmpty) }
        }
    }

    func testTheNextGoalIsAReadyOneOrTheClosestOne() throws {
        let e = try played()
        let entries = e.missionEntries(.day)
        guard let picked = HomeGoalSummary.pick(entries) else { return }
        XCTAssertFalse(picked.claimed)
        if entries.contains(where: { $0.ready }) {
            XCTAssertTrue(picked.ready)
        } else {
            XCTAssertEqual(picked.fraction, entries.filter { !$0.claimed }.map(\.fraction).max())
        }
    }

    func testTheSeasonCardIsGoneWhenTheSeasonIsOver() {
        let pass = SeasonModel.shared.pass
        let today: Int = SeasonCatalog.today()
        XCTAssertNil(HomeSeasonSummary.make(pass, today: today + 100_000))
        if let s = HomeSeasonSummary.make(pass, today: today) {
            XCTAssertEqual(s.tier, pass.tier)
            XCTAssertTrue((0...1).contains(s.fraction))
            if !s.nextTitle.isEmpty { XCTAssertGreaterThan(s.nextTier, s.tier) }
        }
    }
}
