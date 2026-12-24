import XCTest
import GameCore
import Finance
import Businesses
import Simulation

final class BoardReadsTests: XCTestCase {
    private func makeCompany(seed: Int) throws -> (engine: GameEngine, id: Int, key: String) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 300_000_000, why: "Test funds") }
        guard case .success(let id) = e.startCompany(tradeID: "cafe", cityID: e.state.player.cityID) else { throw SetupFailure("could not start a company") }
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id, try XCTUnwrap(e.boardKey(companyID: id)))
    }

    private func history(_ e: inout GameEngine, _ id: Int, _ months: [(Double, Double)]) {
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].activityHistory = months.enumerated().map { ActivityMonth(monthIndex: $0.offset, revenue: $0.element.0, profit: $0.element.1) } }
        }
    }

    func testQuarterReviewComparesWithTheQuarterBefore() throws {
        var (e, id, _) = try makeCompany(seed: 41)
        history(&e, id, [(1_000, 100), (1_000, 100), (1_000, 100), (1_100, 200), (1_100, 200), (1_100, 200)])
        let q = try XCTUnwrap(e.quarterReview(companyID: id))
        XCTAssertEqual(q.months, 3)
        XCTAssertEqual(q.profit, 600, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(q.profitBefore), 300, accuracy: 0.001)
        XCTAssertEqual(q.sales, 3_300, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(q.salesChange), 0.1, accuracy: 0.001)
        XCTAssertNil(q.rating)
    }

    func testAYoungCompanyHasNoComparison() throws {
        var (e, id, _) = try makeCompany(seed: 42)
        history(&e, id, [(500, 50)])
        let q = try XCTUnwrap(e.quarterReview(companyID: id))
        XCTAssertNil(q.profitBefore)
        XCTAssertNil(q.salesChange)
    }

    func testDividendFiguresAreAQuarterOfProfitAndYourShare() throws {
        var (e, id, key) = try makeCompany(seed: 43)
        e.update { s, _, _ in
            if let i = s.companyIndex(id) { s.companies[i].set("holders", .array([.object(["name": "Ann Partner", "pct": 20, "in": 0, "k27": "quiet", "sat": 60, "w0": 0])])) }
        }
        history(&e, id, [(40_000, 4_000), (40_000, 4_000), (40_000, 4_000)])
        let d = try XCTUnwrap(e.boardMeetingAgenda(keys: [key]).first { $0.kind == "dividend" })
        let f = e.boardOutlook(d)
        XCTAssertEqual(try XCTUnwrap(f.toOthers) + XCTUnwrap(f.yourShare), 3_000, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(f.yourPayout), 3_000 * e.state.company(id)!.ownership / 100, accuracy: 0.001)
        XCTAssertNil(f.monthlyGain)
        XCTAssertNil(f.monthsToEarnBack)
    }

    func testAVoteIsKeptInWhatWasDecided() throws {
        var (e, id, key) = try makeCompany(seed: 44)
        history(&e, id, [(40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000)])
        XCTAssertTrue(e.boardDecided(key: key).isEmpty)
        let d = try XCTUnwrap(e.boardMeetingAgenda(keys: [key]).first { $0.kind == "close" })
        XCTAssertEqual(try XCTUnwrap(e.boardOutlook(d).monthlyGain), 6_000, accuracy: 0.001)
        XCTAssertNotNil(e.voteOnBoardPoint(key: key, id: d.id, yes: false))
        let log = e.boardDecided(key: key)
        XCTAssertEqual(log.map { $0.title }, [d.title])
        XCTAssertEqual(log.first?.carried, false)
        XCTAssertEqual(log.first?.week, e.state.week)
    }

    private func partners(_ e: inout GameEngine, _ id: Int, _ pct: Double, profile: String = "div") {
        e.update { s, _, _ in
            if let i = s.companyIndex(id) {
                s.companies[i].ownership = 100 - pct
                s.companies[i].set("holders", .array([.object(["name": "Ann Partner", "pct": .number(pct), "sh": .number(pct * 10), "in": 0, "k27": .string(profile), "sat": 60, "w0": 0])]))
            }
        }
    }

    func testAPayoutIsOfferedFromSpareProfitAndPaysTheOthers() throws {
        var (e, id, key) = try makeCompany(seed: 45)
        partners(&e, id, 30)
        history(&e, id, Array(repeating: (40_000, 4_000), count: 12))
        let d = try XCTUnwrap(e.boardMeetingAgenda(keys: [key]).first { $0.kind == "payout" })
        let share = 1 - e.state.company(id)!.ownership / 100
        let amount = try XCTUnwrap(ManagerModel.payoutAmount(e.state, e.state.company(id)!, data: e.data))
        XCTAssertEqual(d.cost, (amount * share).rounded(), accuracy: 1)
        let cash = e.state.cash
        var carried = e
        carried.update { s, dt, c in _ = ManagerModel.decide(&s, d, approve: true, attended: true, data: dt, context: c) }
        XCTAssertEqual(carried.state.cash, cash - d.cost, accuracy: 1)
    }

    func testNoPayoutWithoutOtherOwnersOrProfit() throws {
        var (e, id, key) = try makeCompany(seed: 46)
        history(&e, id, Array(repeating: (40_000, 4_000), count: 12))
        XCTAssertFalse(e.boardMeetingAgenda(keys: [key]).contains { $0.kind == "payout" })
        partners(&e, id, 30)
        history(&e, id, Array(repeating: (40_000, -4_000), count: 12))
        XCTAssertFalse(e.boardMeetingAgenda(keys: [key]).contains { $0.kind == "payout" })
    }

    func testAFullPlaceAsksForMoreAndSaysWhenItEarnsBack() throws {
        var (e, id, key) = try makeCompany(seed: 47)
        partners(&e, id, 30)
        history(&e, id, Array(repeating: (40_000, 8_000), count: 3))
        XCTAssertFalse(e.boardDecisionList(key: key).contains { $0.kind == "eq" || $0.kind == "space" })
        let d = ManagerModel.BoardDecision(id: "eq:\(id)", key: key, kind: "eq", companyID: id, title: "Buy", effect: "", cost: 1_000, risk: "", advisor: "", recommends: true, reason: "")
        e.update { s, _, _ in
            if let i = s.companyIndex(id) {
                s.companies[i].lastWeek = WeekResult(units: 1_000, revenue: 5_000, accountRevenue: 0, cogs: 0, demand: 2_000, capacity: 1_000, utilization: 1, bottleneck: nil)
            }
        }
        let o = e.boardOutlook(d)
        let gain = 5.0 * 1_000 * 0.8 * 52 / 12 * 0.2
        XCTAssertEqual(try XCTUnwrap(o.monthlyGain), gain, accuracy: 0.01)
        XCTAssertEqual(o.monthsToEarnBack, 1)
    }

    func testCoOwnersSpeakFromTheirAimAndTheQuarter() throws {
        let good = QuarterReview(months: 3, profit: 100, profitBefore: 50, sales: 100, salesChange: 0.1, rating: nil)
        let bad = QuarterReview(months: 3, profit: -100, profitBefore: 50, sales: 100, salesChange: -0.1, rating: nil)
        XCTAssertEqual(CoOwnerView.make(name: "A", percent: 10, profile: "div", quarter: good).direction, "cash")
        XCTAssertEqual(CoOwnerView.make(name: "A", percent: 10, profile: "growth", quarter: good).direction, "growth")
        XCTAssertEqual(CoOwnerView.make(name: "A", percent: 10, profile: "growth", quarter: bad).direction, "lean")
        XCTAssertNotEqual(CoOwnerView.make(name: "A", percent: 40, profile: "quiet", quarter: good).line,
                          CoOwnerView.make(name: "A", percent: 10, profile: "quiet", quarter: good).line)
        var (e, id, _) = try makeCompany(seed: 48)
        XCTAssertTrue(e.coOwnerViews(companyID: id).isEmpty)
        partners(&e, id, 25)
        history(&e, id, Array(repeating: (40_000, 4_000), count: 3))
        XCTAssertEqual(e.coOwnerViews(companyID: id).map { $0.name }, ["Ann Partner"])
    }
}
