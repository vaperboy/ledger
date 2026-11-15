import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Events
@testable import Simulation

/// Every first company starts on about the same footing: the same savings, a short grant, only the kit needed to open.
final class StarterBalanceTests: XCTestCase {
    struct Row {
        var trade: String
        var own = 0.0, grant = 0.0, loan = 0.0, kit = 0.0
        var staff = 0
        var nw: [Int: Double] = [:]
        var trophyWeeks: [Int] = []
    }

    static let checkWeeks = [0, 5, 12, 26]

    /// Plays one fresh start on defaults, giving each open question the answer it gets when left open.
    static func play(_ code: String, _ trade: String) throws -> Row {
        var e = try GameEngine.newGame(countryCode: code, playerName: "T", seed: 7, story: .fresh, tradeID: trade, companyName: "Test Co")
        var r = Row(trade: trade)
        let start = e.state.rest["start"] ?? .null
        r.own = start["own"].double; r.grant = start["grant"].double; r.loan = start["loan"].double
        if let co = e.state.companies.first { r.kit = CompanyFigures.equipmentBookValue(co); r.staff = co.staff.count }
        r.nw[0] = e.netWorth.total
        for w in 1...(checkWeeks.last ?? 0) {
            for _ in 0..<7 {
                _ = e.nextDay()
                for m in e.openDecisions where !m.options.isEmpty {
                    var k = 0
                    e.update { s, d, fc in k = EventEngine.passiveOption(of: m, s, data: d, context: fc) }
                    _ = e.answer(messageID: m.id, option: k)
                }
            }
            if ["cafe", "bakery"].contains(trade) && [0, 1, 2, 3, 4, 5].contains(w), let co = e.state.companies.first { let n = e.netWorth; print("DIAG NW \(code) \(trade) w\(w) coCash=\(Int(co.cash)) inv=\(Int(co.inventory)) kit=\(Int(CompanyFigures.equipmentBookValue(co))) bills=\(Int(CompanyFigures.billsOwed(co))) assets=\(Int(CompanyFigures.assets(co))) personal=\(Int(n.personal)) companies=\(Int(n.companies)) debt=\(Int(n.debt)) tax=\(Int(n.pendingTax)) luxury=\(Int(n.luxury))") }
            if checkWeeks.contains(w) { r.nw[w] = e.netWorth.total }
            if code == "NO", ["cafe", "bakery"].contains(trade), [1, 2, 5].contains(w), let co = e.state.companies.first {
                let lw = co.value("lastW")
                let wages: Int = Int(co.staff.reduce(0) { $0 + $1.monthlyWage })
                let parts: String = lw.object.keys.sorted().map { "\($0)=\(lw[$0].double.rounded())" }.joined(separator: " ")
                if code == "NO" && ["cafe", "bakery"].contains(trade) { print("STARTTRACE \(code) \(trade) w\(w) \(co.status.rawValue) staff=\(co.staff.map { $0.role }) wages/mo=\(wages) cash=\(Int(co.cash)) rev=\(Int(co.lastWeekRevenue)) units=\(Int(co.lastWeekUnits)) size=\(co.size) chose=\(co.num("chose")) goals=\(Gates.goalsDone(e.state)) lw: \(parts) pay=\(co.payables.mapValues { Int($0) })") }
            }
        }
        r.trophyWeeks = Trophies.entries(e.state).compactMap { $0.reachedWeek }
        return r
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    func testEveryStarterStartsOnAboutTheSameFooting() throws {
        for code in ["NO", "LT"] {
            var rows: [Row] = []
            for trade in TradeUnlocks.starterIDs {
                do { rows.append(try Self.play(code, trade)) } catch { XCTFail("\(code) \(trade) did not start: \(error)") }
            }
            let plain = try GameEngine.newGame(countryCode: code, playerName: "T", seed: 7)
            let cur = plain.homeCurrency
            let cap = plain.data.balance.firstYear.startGrantCapShare
            func k(_ v: Double) -> String { String(Int((v / cur.rate).rounded())) }
            var table = ["STARTERS \(code) trade own grant loan kit staff nw0 nw5 nw12 nw26"]
            for r in rows {
                table.append([r.trade, k(r.own), k(r.grant), k(r.loan), k(r.kit), String(r.staff)].joined(separator: " ") + " "
                             + Self.checkWeeks.map { k(r.nw[$0] ?? 0) }.joined(separator: " "))
            }
            print(table.joined(separator: "\n"))
            XCTAssertEqual(Set(rows.map { $0.own }).count, 1, "\(code): every starter brings the same savings")
            for w in [0, 5] {
                let mid = Self.median(rows.compactMap { $0.nw[w] })
                XCTAssertGreaterThan(mid, 0, "\(code) week \(w)")
                for r in rows {
                    let v = r.nw[w] ?? 0
                    XCTAssertEqual(v, mid, accuracy: abs(mid) * 0.3, "\(code) \(r.trade): net worth \(k(v)) at week \(w) against a median of \(k(mid))")
                }
            }
            for r in rows {
                XCTAssertLessThanOrEqual(r.grant, r.own * cap + 100, "\(code) \(r.trade): the grant stays a small share of the savings")
                XCTAssertTrue(r.trophyWeeks.allSatisfy { $0 >= Trophies.quietWeeks }, "\(code) \(r.trade): a trophy in the first weeks \(r.trophyWeeks)")
                XCTAssertLessThan(r.nw[26] ?? 0, (r.nw[0] ?? 0) * 3, "\(code) \(r.trade): half a year on defaults does not triple the start")
            }
        }
    }

    func testTheGrantCountsForNoGoal() throws {
        let e = try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 7, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        let grant = StartGrant.amount(e.state)
        XCTAssertGreaterThan(grant, 0)
        let plain = Valuation.netWorth(e.state, trades: e.data.catalog)
        let goals = Valuation.netWorth(e.state, trades: e.data.catalog, forGoals: true)
        XCTAssertEqual(plain.personal - goals.personal, grant, accuracy: 0.5)
    }

    func testTheGymWaitsForTheSecondCompanyLevel() throws {
        XCTAssertFalse(TradeUnlocks.isStarter("gym"))
        XCTAssertThrowsError(try GameEngine.newGame(countryCode: "NO", playerName: "T", seed: 7, story: .fresh, tradeID: "gym", companyName: "Test Co"))
        let gym = try XCTUnwrap(try TradeCatalog.bundled()["gym"])
        XCTAssertEqual(TradeUnlocks.feature(for: gym), .newCompany)
    }
}
