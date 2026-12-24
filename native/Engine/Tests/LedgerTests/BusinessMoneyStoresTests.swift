import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class BusinessMoneyStoresTests: XCTestCase {
    private static let days = 400
    private static let cashKeys: Set<String> = ["cash", "cash0", "retained", "ret", "balance", "bal", "account", "treasury"]

    private final class Moves {
        var all = 0.0
        var byBusiness: [Int: Double] = [:]
        var count: [Int: Int] = [:]
        func clear() { all = 0; byBusiness = [:]; count = [:] }
    }

    private struct Plan {
        var country: String
        var trades: [String]
        var seed: Int
    }

    private func cafe() throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        let id = ScenarioTests.start(&e, "cafe")
        ScenarioTests.play(&e, days: 90)
        XCTAssertEqual(e.state.company(id)?.status, .open)
        return (e, id)
    }

    private func ledgerTotal(_ s: GameState, _ id: Int) -> Double {
        AccountingLedger.rows(s, businessID: id).reduce(0) { (sum: Double, r: AccountingLedger.Row) -> Double in sum + r.amount }
    }

    private func booked(_ s: GameState) -> [String: Double] {
        s.companies.reduce(into: [:]) { (out: inout [String: Double], co: Company) in
            for (k, v) in co.activity.total { out[k, default: 0] += v }
        }
    }

    private func largestDifference(_ a: [String: Double], _ b: [String: Double]) -> Double {
        Set(a.keys).union(b.keys).map { (k: String) -> Double in abs((a[k] ?? 0) - (b[k] ?? 0)) }.max() ?? 0
    }

    func testMoneyMovedForABusinessChangesTheAccountAndTheLedgerAndNothingOnTheBusiness() throws {
        var (e, id) = try cafe()
        let before = e.state
        e.update { s, _, _ in Payments.companyReceives(&s, companyID: id, amount: 5_000, category: nil, label: "Refund") }
        XCTAssertEqual(e.state.cash - before.cash, 5_000, accuracy: 0.01)
        XCTAssertEqual(ledgerTotal(e.state, id) - ledgerTotal(before, id), 5_000, accuracy: 0.01)
        XCTAssertEqual(e.state.company(id)?.raw, before.company(id)?.raw)
        XCTAssertEqual(e.state.books, before.books)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testAResultWithoutAPaymentChangesTheBooksAndMovesNoMoney() throws {
        var (e, id) = try cafe()
        let before = e.state
        let wearBefore = try XCTUnwrap(before.company(id)).activity.total["dep"] ?? 0
        e.update { s, _, _ in Payments.book(&s, companyID: id, category: "dep", amount: 700) }
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertEqual(ledgerTotal(e.state, id), ledgerTotal(before, id))
        XCTAssertEqual((e.state.company(id)?.activity.total["dep"] ?? 0) - wearBefore, 700, accuracy: 0.01)
        XCTAssertEqual((e.state.books.total["dep"] ?? 0) - (before.books.total["dep"] ?? 0), 700, accuracy: 0.01)
    }

    func testCashChangedOutsideTheLedgerIsReportedAsAGap() throws {
        var (e, _) = try cafe()
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        e.update { s, _, _ in s.cash += 500 }
        let gap = try XCTUnwrap(Ledger.gaps(e.state).first)
        XCTAssertEqual(gap.holder, "me")
        XCTAssertEqual(gap.difference, 500, accuracy: 0.01)
    }

    func testABoughtBusinessBringsItsPastWithoutChangingThePlayersBooks() throws {
        var (e, id) = try cafe()
        let past = try XCTUnwrap(e.state.company(id)).activity.total
        XCTAssertGreaterThan(past["rev"] ?? 0, 0)
        XCTAssertEqual(largestDifference(e.state.books.total, booked(e.state)), 0, accuracy: 0.01)
        let package = try XCTUnwrap(CompanyPackage.export(e.state, companyID: id, data: e.data))
        let before = e.state
        e.update { s, _, _ in _ = CompanyPackage.add(&s, package: package) }
        XCTAssertEqual(e.state.companies.count, before.companies.count + 1)
        XCTAssertEqual(e.state.books, before.books)
        XCTAssertEqual(e.state.cash, before.cash)
        XCTAssertEqual((booked(e.state)["rev"] ?? 0) - (e.state.books.total["rev"] ?? 0), past["rev"] ?? 0, accuracy: 0.01)
    }

    func testAccountLedgerAndBooksAgreeEveryDayForFourHundredDays() throws {
        let plans: [Plan] = [
            Plan(country: "UK", trades: ["cafe", "barber"], seed: 11),
            Plan(country: "NO", trades: ["bakery", "handy"], seed: 23),
            Plan(country: "US", trades: ["cleaning", "cardealer"], seed: 37),
        ]
        for p in plans { try play(p) }
    }

    private func play(_ p: Plan) throws {
        let name = "\(p.trades) \(p.country) seed \(p.seed)"
        var e = try GameEngine.newTestGame(countryCode: p.country, playerName: "Sim", seed: p.seed)
        e.update { s, _, _ in Ledger.move(&s, 40_000_000, why: "Test funds") }
        let ids = p.trades.map { (t: String) -> Int in ScenarioTests.start(&e, t) }
        XCTAssertFalse(ids.contains(0), name)
        let moves = Moves()
        Ledger.observer = { amount, business in
            moves.all += amount
            if let business { moves.byBusiness[business, default: 0] += amount; moves.count[business, default: 0] += 1 }
        }
        defer { Ledger.observer = nil }
        var faults: [String] = []
        var movesSeen = 0
        for day in 1...Self.days {
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            moves.clear()
            let cash = e.state.cash
            let ledger = Dictionary(uniqueKeysWithValues: ids.map { (id: Int) -> (Int, Double) in (id, ledgerTotal(e.state, id)) })
            let out = e.nextDay()
            let s = e.state
            func check(_ what: String, _ a: Double, _ b: Double, within: Double) {
                if abs(a - b) > within { faults.append("day \(day) \(what): \(a) against \(b)") }
            }
            check("account", s.cash - cash, moves.all, within: 0.01)
            for id in ids {
                let moved = moves.byBusiness[id] ?? 0
                movesSeen += moves.count[id] ?? 0
                check("ledger of \(id)", ledgerTotal(s, id) - (ledger[id] ?? 0), moved, within: 0.01)
                let lines = s.statement.filter { (l: StatementLine) -> Bool in l.isBusinessFlow && l.companyID == id && l.week == s.week && l.day == s.day }
                check("statement of \(id)", lines.reduce(0) { (sum: Double, l: StatementLine) -> Double in sum + l.amount }, moved, within: 0.5 * Double(moves.count[id] ?? 0) + 0.01)
            }
            check("books", largestDifference(s.books.total, booked(s)), 0, within: 0.01)
            if !Ledger.gaps(s).isEmpty { faults.append("day \(day) gaps \(Ledger.gaps(s))") }
            if out.gameOver { XCTFail("\(name): game over on day \(day)"); break }
        }
        XCTAssertGreaterThan(movesSeen, Self.days, name)
        XCTAssertEqual(faults.count, 0, "\(name): \(faults.prefix(5))")
        for co in e.state.companies {
            let keys = Set(co.raw.keys).union(co.value("act").object.keys)
            XCTAssertEqual(keys.intersection(Self.cashKeys), [], "\(name): \(co.name)")
        }
    }
}
