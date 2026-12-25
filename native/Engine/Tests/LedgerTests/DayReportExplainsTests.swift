import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Simulation

final class DayReportExplainsTests: XCTestCase {
    private func cafeEngine() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 50_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
        }
        return (e, id)
    }

    private func report(_ e: inout GameEngine) -> DayReport {
        let before = e
        let out = e.nextDay()
        return e.dayReportKept(from: before, fresh: out.newMessages)
    }

    private func warm(_ e: inout GameEngine, days: Int = 16) {
        for _ in 0..<days { e.nextDay() }
    }

    func testEveryMoneyLineOpensToTheThingsItIsMadeOf() throws {
        var (e, _) = try cafeEngine()
        var running: Set<String> = []
        for _ in 0..<28 {
            let r = report(&e)
            for line in r.lines {
                for business in line.businesses {
                    XCTAssertFalse(business.items.isEmpty, "\(line.id) on \(r.weekdayDate) opens to nothing")
                    XCTAssertEqual(business.items.reduce(0) { $0 + $1.amount }, business.amount, accuracy: 0.01, line.id)
                    XCTAssertFalse(business.items.contains { $0.label == business.name }, line.id)
                    if line.id == "other" { running.formUnion(business.items.map(\.label)) }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(running.count, 3, "\(running)")
        XCTAssertTrue(running.contains("Filings and bookkeeping"), "\(running)")
    }

    func testAOneOffPaidByHandDoesNotMakeRunningCostsBigger() throws {
        var (e, id) = try cafeEngine()
        warm(&e)
        var other = e
        other.update { s, _, _ in _ = Payments.companyPays(&s, companyID: id, amount: 40_000, category: "oth", label: "Job ad: Barista") }
        for _ in 0..<7 {
            let plain = report(&e)
            let paid = report(&other)
            for line in ["wages", "rent", "other"] {
                XCTAssertEqual(paid.lines.first { $0.id == line }?.amount ?? 0, plain.lines.first { $0.id == line }?.amount ?? 0,
                               accuracy: 1, "\(line) on \(paid.weekdayDate)")
            }
        }
    }

    func testALossSaysWhyInOneSentence() throws {
        var (e, id) = try cafeEngine()
        for _ in 0..<6 { _ = report(&e) }
        var losses = 0
        for _ in 0..<21 {
            e.update { s, _, _ in s.companies[s.companyIndex(id)!].quality = 1; s.companies[s.companyIndex(id)!].reputation = 1 }
            let r = report(&e)
            guard r.profit < -0.5, r.resultLines.contains(where: { $0.amount < 0 }) else { continue }
            losses += 1
            let why = r.why?.text ?? ""
            XCTAssertTrue(why.hasPrefix("You lost money because ") || why.hasPrefix("You lost money: "), "\(r.profit) on \(r.weekdayDate): \(why)")
        }
        XCTAssertGreaterThan(losses, 0)
    }

    func testAContractPaymentSaysWhoWhatAndHowMuch() throws {
        var (e, _) = try cafeEngine()
        e.update { s, _, _ in
            s.storeContract(PaymentContract(id: 9100, subject: .premises, title: "Shop on High Street", sellerName: "Estate Partners",
                                            lines: [ContractCostLine("price", "Price", 500_000)], startDay: s.contractDay - 1))
        }
        let r = report(&e)
        let line = try XCTUnwrap(r.lines.first { $0.id == "contracts" })
        XCTAssertFalse(line.countsInResult)
        let items = try XCTUnwrap(line.businesses.first).items
        XCTAssertFalse(items.isEmpty)
        XCTAssertTrue(items.contains { $0.label.contains("Estate Partners") }, "\(items.map(\.label))")
        XCTAssertEqual(items.reduce(0) { $0 + $1.amount }, line.amount, accuracy: 0.01)
    }

    func testTheCashChangeOpensToWhatMovedAndAddsUp() throws {
        var (e, id) = try cafeEngine()
        warm(&e, days: 8)
        for day in 0..<14 {
            if day == 3 { e.update { s, _, _ in _ = Payments.companyPays(&s, companyID: id, amount: 900, category: "oth", label: "Job ad: Barista") } }
            let r = report(&e)
            XCTAssertEqual(r.cashMoves.reduce(0) { $0 + $1.amount }, r.cashChange, accuracy: 1, r.weekdayDate)
            XCTAssertFalse(r.cashMoves.contains { $0.label == "Other money moved" }, "\(r.cashMoves.map(\.label))")
            if day == 3 { XCTAssertTrue(r.cashMoves.contains { $0.label.hasPrefix("Job ad: Barista") }, "\(r.cashMoves.map(\.label))") }
        }
    }

    func testTheSettledWeekIsItsOwnLineAndNotInRunningCosts() throws {
        var (e, _) = try cafeEngine()
        warm(&e)
        var other: [Double] = []
        for _ in 0..<14 {
            let r = report(&e)
            other.append(r.lines.first { $0.id == "other" }?.amount ?? 0)
        }
        XCTAssertLessThan((other.max() ?? 0) - (other.min() ?? 0), abs(other.min() ?? 0) * 0.5, "\(other)")
    }


    func testAGameSavedBeforeTheCostsWereKeptStillLoadsAndOpens() throws {
        var (e, id) = try cafeEngine()
        warm(&e)
        e.update { s, _, _ in
            let i = s.companyIndex(id)!
            var kept = s.companies[i].value(CompanyKey.dayAccrual)
            XCTAssertFalse(kept["fp"].isNull)
            kept["fp"] = .null
            s.companies[i].set(CompanyKey.dayAccrual, kept)
        }
        let data = try JSONEncoder().encode(e.state)
        e.update { s, _, _ in s = try! JSONDecoder().decode(GameState.self, from: data) }
        for _ in 0..<9 {
            let r = report(&e)
            for business in r.lines.flatMap(\.businesses) {
                XCTAssertFalse(business.items.isEmpty)
                XCTAssertEqual(business.items.reduce(0) { $0 + $1.amount }, business.amount, accuracy: 0.01)
            }
            XCTAssertEqual(r.resultLines.reduce(0) { $0 + $1.amount }, r.profit, accuracy: 0.01)
        }
    }
}
