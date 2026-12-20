import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class StarterBalanceTests: XCTestCase {
    struct Row {
        var trade: String
        var seed: Int
        var own = 0.0, grant = 0.0
        var nw: [Int: Double] = [:]
        var bust = false
        var bustWeek: Int?
        var trophyWeeks: [Int] = []
    }

    static let ownerRunServices: Set<String> = ["barber", "handy", "webdev", "photo"]
    static let ownerRunWeekFiveShare = 7.0
    static let ownerRunHalfYearFactor = 10.0
    static let checkWeeks = [0, 5, 12, 26]
    static let seeds = [1, 2, 3]

    static func play(_ code: String, _ trade: String, seed: Int) throws -> Row {
        var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: seed, story: .fresh, tradeID: trade, companyName: "Test Co")
        var r = Row(trade: trade, seed: seed)
        let start = e.state.rest["start"] ?? .null
        r.own = start["own"].double; r.grant = start["grant"].double
        r.nw[0] = e.netWorth.total
        for w in 1...(checkWeeks.last ?? 0) {
            for _ in 0..<7 { _ = e.nextDay() }
            if r.bustWeek == nil, e.state.isGameOver || e.state.companies.contains(where: { $0.status == .bust }) { r.bustWeek = e.state.week }
            if checkWeeks.contains(w) { r.nw[w] = e.netWorth.total }
        }
        r.bust = e.state.isGameOver || e.state.companies.contains { $0.status == .bust }
        r.trophyWeeks = Trophies.entries(e.state).compactMap { $0.reachedWeek }
        return r
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    func testEveryStarterStartsOnAboutTheSameFootingAcrossSeeds() throws {
        for code in ["NO", "LT"] {
            var rows: [Row] = []
            for trade in TradeUnlocks.starterIDs {
                for seed in Self.seeds {
                    do { rows.append(try Self.play(code, trade, seed: seed)) } catch { XCTFail("\(code) \(trade) seed \(seed) did not start: \(error)") }
                }
            }
            let plain = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: Self.seeds[0])
            let cur = plain.homeCurrency
            let cap = plain.data.balance.firstYear.startGrantCapShare
            func k(_ v: Double) -> String { String(Int((v / cur.rate).rounded())) }
            let trades = TradeUnlocks.starterIDs
            func tradeMedian(_ trade: String, _ w: Int) -> Double { Self.median(rows.filter { $0.trade == trade }.compactMap { $0.nw[w] }) }
            var table = ["STARTERS \(code) median over seeds \(Self.seeds): trade nw0 nw5 nw12 nw26"]
            for t in trades { table.append(([t] + Self.checkWeeks.map { k(tradeMedian(t, $0)) }).joined(separator: " ")) }
            print(table.joined(separator: "\n"))
            for seed in Self.seeds {
                XCTAssertEqual(Set(rows.filter { $0.seed == seed }.map { $0.own }).count, 1, "\(code) seed \(seed): every starter brings the same savings")
            }
            for w in [0, 5] {
                let mid = Self.median(trades.map { tradeMedian($0, w) })
                XCTAssertGreaterThan(mid, 0, "\(code) week \(w)")
                for t in trades {
                    let v = tradeMedian(t, w)
                    let share = Self.ownerRunServices.contains(t) && w == 5 ? Self.ownerRunWeekFiveShare : 0.3
                    XCTAssertEqual(v, mid, accuracy: abs(mid) * share, "\(code) \(t): median net worth \(k(v)) at week \(w) against \(k(mid)) for all starters")
                }
            }
            for t in trades {
                let factor = Self.ownerRunServices.contains(t) ? Self.ownerRunHalfYearFactor : 3.0
                XCTAssertLessThan(tradeMedian(t, 26), tradeMedian(t, 0) * factor, "\(code) \(t): half a year on defaults does not multiply the start by \(factor)")
            }
            for r in rows {
                XCTAssertLessThanOrEqual(r.grant, r.own * cap + 100, "\(code) \(r.trade) seed \(r.seed): the grant stays a small share of the savings")
                XCTAssertTrue(r.trophyWeeks.allSatisfy { $0 >= Trophies.quietWeeks }, "\(code) \(r.trade) seed \(r.seed): a trophy in the first weeks \(r.trophyWeeks)")
            }
            for t in trades {
                let weeks = rows.filter { $0.trade == t }.map { Double($0.bustWeek ?? Int.max) }
                XCTAssertGreaterThanOrEqual(Self.median(weeks), 8, "\(code) \(t): the median shop goes bankrupt in week \(Int(Self.median(weeks))), before the warnings could come")
            }
            let untouchedBust = rows.filter { $0.bust }.count
            XCTAssertGreaterThan(untouchedBust, rows.count / 5, "\(code): a shop nobody tends is not a free income, \(untouchedBust) of \(rows.count) went under")
        }
    }

    func testTheGrantCountsForNoGoal() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        let grant = StartGrant.amount(e.state)
        XCTAssertGreaterThan(grant, 0)
        let plain = Valuation.netWorth(e.state, trades: e.data.catalog)
        let goals = Valuation.netWorth(e.state, trades: e.data.catalog, forGoals: true)
        XCTAssertEqual(plain.personal - goals.personal, grant, accuracy: 0.5)
    }

    func testTheGymWaitsForTheSecondCompanyLevel() throws {
        XCTAssertFalse(TradeUnlocks.isStarter("gym"))
        XCTAssertThrowsError(try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 7, story: .fresh, tradeID: "gym", companyName: "Test Co"))
        let gym = try XCTUnwrap(try TradeCatalog.bundled()["gym"])
        XCTAssertEqual(TradeUnlocks.feature(for: gym), .newCompany)
    }
}
