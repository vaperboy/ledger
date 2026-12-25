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
        let f = e.boardPointFigures(d)
        XCTAssertEqual(try XCTUnwrap(f.quarterPayout), 3_000, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(f.yourPayout), 3_000 * e.state.company(id)!.ownership / 100, accuracy: 0.001)
        XCTAssertNil(f.monthlyProfitChange)
    }

    func testAVoteIsKeptInWhatWasDecided() throws {
        var (e, id, key) = try makeCompany(seed: 44)
        history(&e, id, [(40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000), (40_000, -6_000)])
        XCTAssertTrue(e.boardDecided(key: key).isEmpty)
        let d = try XCTUnwrap(e.boardMeetingAgenda(keys: [key]).first { $0.kind == "close" })
        XCTAssertEqual(try XCTUnwrap(e.boardPointFigures(d).monthlyProfitChange), 6_000, accuracy: 0.001)
        XCTAssertNotNil(e.voteOnBoardPoint(key: key, id: d.id, yes: false))
        let log = e.boardDecided(key: key)
        XCTAssertEqual(log.map { $0.title }, [d.title])
        XCTAssertEqual(log.first?.carried, false)
        XCTAssertEqual(log.first?.week, e.state.week)
    }
}
