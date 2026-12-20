import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Events
@testable import Simulation

final class MoneyLoopCompanySaleRound2Tests: XCTestCase {
    private let strangePrices: [Double] = [-1, 0, .nan, .infinity, -.infinity]

    private func shop(seed: Int = 21) throws -> (GameEngine, Int) {
        var e = try MoneyLoop.rich(seed: seed, country: "UK")
        let id = ScenarioTests.start(&e, "cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].foundedWeek = s.week - 200
            s.companies[i].openedWeek = s.week - 200
            s.companies[i].activityHistory = (0..<12).map { ActivityMonth(monthIndex: $0, revenue: 60_000, profit: 9_000, retained: 0) }
        }
        return (e, id)
    }

    private func worthNeverRises(_ what: String, from a: MoneyLoopBook, to b: MoneyLoopBook, slack: Double = MoneyLoop.tolerance, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertLessThanOrEqual(b.worth, a.worth + slack, "\(what): net worth went from \(MoneyLoop.money(a.worth)) to \(MoneyLoop.money(b.worth)), a gain of \(MoneyLoop.money(b.worth - a.worth)); cash went from \(MoneyLoop.money(a.cash)) to \(MoneyLoop.money(b.cash))", file: file, line: line)
    }

    private func worth(_ e: GameEngine, _ id: Int) -> Double { CompanySale.estimatedValue(e.state, companyID: id, data: e.data) }

    @discardableResult
    private func sellStake(_ e: inout GameEngine, _ id: Int, percent: Int, price: Double, buyer: String = "Bea") -> Bool {
        var done = false
        e.update { s, d, c in
            if percent >= 100 { done = CompanySale.completeServerSale(&s, companyID: id, price: price, buyer: buyer, data: d, context: c) }
            else { done = CompanySale.completeServerStakeSale(&s, companyID: id, price: price, share: Double(percent) / 100 * (s.company(id)?.ownership ?? 0) / 100, buyer: buyer, data: d, context: c) }
        }
        return done
    }

    func testSaleOfNoMoreThanTheCompanyIsWorthLeavesNetWorthNoHigher() throws {
        for percent in [10, 30, 51, 100] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            sellStake(&e, id, percent: percent, price: (worth(e, id) * Double(percent) / 100 / 1000).rounded(.down) * 1000)
            worthNeverRises("\(percent)% sold at its estimated value", from: a, to: MoneyLoop.book(e))
        }
    }

    func testSellingAPartThenBuyingItBackTheSameWeekNeverRaisesNetWorth() throws {
        for percent in [10, 30, 49, 51, 80] {
            for markup in [0.5, 1.0] {
                var (e, id) = try shop()
                let a = MoneyLoop.book(e)
                guard sellStake(&e, id, percent: percent, price: (worth(e, id) * Double(percent) / 100 * markup / 1000).rounded(.down) * 1000) else { continue }
                guard let price = e.buyBackPrice(companyID: id, holder: "Bea") else { XCTFail("\(percent)% sold to Bea but no buy-back price"); continue }
                XCTAssertTrue(e.buyBackStake(companyID: id, holder: "Bea"), "buy-back at \(MoneyLoop.money(price)) was refused")
                worthNeverRises("sold \(percent)% at \(markup) of value and bought it back for \(MoneyLoop.money(price))", from: a, to: MoneyLoop.book(e))
                XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
            }
        }
    }

    func testBuyingBackAStakeTwiceOrFromAStrangerChangesNothingTheSecondTime() throws {
        var (e, id) = try shop()
        sellStake(&e, id, percent: 30, price: worth(e, id) * 0.3)
        XCTAssertTrue(e.buyBackStake(companyID: id, holder: "Bea"))
        let a = MoneyLoop.book(e)
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: "Bea"))
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: "Nobody"))
        XCTAssertFalse(e.buyBackStake(companyID: id, holder: ""))
        XCTAssertFalse(e.buyBackStake(companyID: -1, holder: "Bea"))
        XCTAssertEqual(MoneyLoop.book(e).cash, a.cash, accuracy: 0.01)
        XCTAssertEqual(MoneyLoop.book(e).worth, a.worth, accuracy: 1)
    }

    func testBuyBackPriceIsNeverBelowTheStakeValue() throws {
        var (e, id) = try shop()
        sellStake(&e, id, percent: 40, price: worth(e, id) * 0.4)
        let holder = try XCTUnwrap(e.owners(companyID: id).first { $0.name == "Bea" })
        let price = try XCTUnwrap(e.buyBackPrice(companyID: id, holder: "Bea"))
        XCTAssertGreaterThanOrEqual(price, worth(e, id) * holder.pct / 100 - 1000, "buy-back price \(MoneyLoop.money(price)) is below the \(MoneyLoop.money(holder.pct))% stake of a company worth \(MoneyLoop.money(worth(e, id)))")
    }

    func testClosingThenReopeningACompanyRepeatedlyNeverPaysOrSavesMoney() throws {
        for weeks in [1, 4, 52, 100_000, 0, -3] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            for _ in 0..<5 {
                _ = e.closeCompany(companyID: id, weeks: weeks)
                _ = e.reopenCompany(companyID: id)
            }
            MoneyLoop.noGain("close for \(weeks) weeks and reopen, five times", from: a, to: MoneyLoop.book(e))
            XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        }
    }

    func testClosingAndReopeningWithRentGivenUpNeverReturnsMoreThanItCosts() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        _ = e.closeCompany(companyID: id, weeks: 4, giveUpRent: true, pauseSubscriptions: true)
        _ = e.reopenCompany(companyID: id)
        MoneyLoop.noGain("close with the rent given up and reopen", from: a, to: MoneyLoop.book(e))
    }

    func testReopeningAnOpenCompanyOrAWoundUpOneChangesNothing() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        XCTAssertEqual(e.reopenCompany(companyID: id), .notOpen)
        XCTAssertEqual(e.reopenCompany(companyID: -1), .unknown)
        MoneyLoop.noGain("reopening an open company", from: a, to: MoneyLoop.book(e))
        sellStake(&e, id, percent: 100, price: worth(e, id))
        let b = MoneyLoop.book(e)
        _ = e.reopenCompany(companyID: id)
        _ = e.closeCompany(companyID: id, weeks: 3)
        MoneyLoop.noGain("reopening a sold company", from: b, to: MoneyLoop.book(e))
        XCTAssertNotEqual(e.state.company(id)?.status, .open, "a sold company came back to life")
    }

    func testWindingUpACompanyTwiceOrThenReopeningPaysOnceAndNeverRaisesNetWorth() throws {
        var (e, id) = try shop()
        let a = MoneyLoop.book(e)
        XCTAssertTrue(e.windUpCompany(companyID: id), "the shop could not be wound up, probe cannot judge")
        let b = MoneyLoop.book(e)
        worthNeverRises("winding up a company at its estimate", from: a, to: b)
        XCTAssertFalse(e.windUpCompany(companyID: id))
        _ = e.reopenCompany(companyID: id)
        worthNeverRises("winding up again and reopening", from: b, to: MoneyLoop.book(e))
    }

    func testServerSaleCompletedAtAPriceThatIsNotAPriceMovesNoMoney() throws {
        for price in [-1, .nan, .infinity, -.infinity] as [Double] {
            var (e, id) = try shop()
            let a = MoneyLoop.book(e)
            e.update { s, d, c in
                XCTAssertFalse(CompanySale.completeServerSale(&s, companyID: id, price: price, buyer: "Zed", data: d, context: c))
                XCTAssertFalse(CompanySale.completeServerStakeSale(&s, companyID: id, price: price, share: 0.3, buyer: "Zed", data: d, context: c))
            }
            let b = MoneyLoop.book(e)
            XCTAssertEqual(b.cash, a.cash, accuracy: 0.01, "server sale at \(price) moved cash")
            XCTAssertTrue(e.state.company(id)?.status.isLive == true, "server sale at \(price) sold the company")
        }
    }

}
