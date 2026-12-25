import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class CompanyTodayTests: XCTestCase {
    private static let trades = ["cafe", "kiosk", "bakery", "cleaning", "tutor", "hotel", "farm"]

    private func played(_ trade: String) throws -> (GameEngine, Int) {
        var e = try ScenarioTests.engine("UK", seed: 11)
        e.update { s, _, _ in Ledger.move(&s, 80_000_000, why: "Test funds") }
        let id = ScenarioTests.start(&e, trade)
        XCTAssertGreaterThan(id, 0, trade)
        for _ in 0..<10 { _ = e.nextDay() }
        return (e, id)
    }

    func testEveryTradeShowsTheSameWeekMoneyAsResultsOnEveryDay() throws {
        for trade in Self.trades {
            var (e, id) = try played(trade)
            for _ in 0..<8 {
                let week = try XCTUnwrap(e.companyWeek(companyID: id), trade)
                let results = try XCTUnwrap(e.businessResults(companyID: id), trade).lastSevenDays
                XCTAssertEqual(week.cameIn, results.sales, accuracy: 0.001, trade)
                XCTAssertEqual(week.left, results.estimatedProfit, accuracy: 0.001, trade)
                XCTAssertEqual(week.cameIn - week.wentOut, week.left, accuracy: 0.001, trade)
                _ = e.nextDay()
            }
        }
    }

    func testTheMonthAddsUpAndMatchesResults() throws {
        for trade in Self.trades {
            let (e, id) = try played(trade)
            let month = try XCTUnwrap(e.companyMonth(companyID: id), trade)
            let results = try XCTUnwrap(e.businessResults(companyID: id), trade).lastThirtyDays
            XCTAssertEqual(month.profit, results.estimatedProfit, accuracy: 0.001, trade)
            XCTAssertEqual(month.sales - month.pay - month.goods - month.rent - month.other, month.profit, accuracy: 0.001, trade)
        }
    }

    func testOfferWordsFitTheTrade() throws {
        let expected = ["cafe": "Menu and prices", "tutor": "Lessons and prices", "hotel": "Rooms and prices", "cleaning": "Services and prices", "kiosk": "Products and prices"]
        for (trade, title) in expected {
            let (e, id) = try played(trade)
            XCTAssertEqual(e.offerWords(companyID: id).title, title, trade)
        }
    }

    func testTheNeedIsNeverAskedForACompanyThatSellsEnough() {
        let words = OfferWords(title: "Lessons and prices", one: "lesson", many: "lessons")
        XCTAssertEqual(CompanyTodayWords.needLine(SalesNeed(sold: 1.1, needed: 32), words: words), "About 1 lesson sold. You need 32 a week.")
        XCTAssertNil(CompanyTodayWords.needLine(SalesNeed(sold: 40, needed: 32), words: words))
    }

    func testHeadlineSaysEarnedOrLost() {
        XCTAssertEqual(CompanyTodayWords.headline(left: -15042, traded: true), "You lost {money} in 7 days.")
        XCTAssertEqual(CompanyTodayWords.headline(left: 12400, traded: true), "You earned {money} in 7 days.")
        XCTAssertEqual(CompanyTodayWords.headline(left: 0, traded: false), "No full day yet.")
    }

    func testAManagedCompanyHasNoShortageToOrder() throws {
        var (e, id) = try played("cafe")
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("mgr", 999_999)
        }
        XCTAssertNil(e.supplyShortage(companyID: id))
    }

    func testSupplyWords() {
        XCTAssertEqual(CompanyTodayWords.running(SupplyShortage(names: ["Milk"], days: 1)), "Milk runs out tomorrow")
        XCTAssertEqual(CompanyTodayWords.running(SupplyShortage(names: ["A", "B", "C"], days: 0)), "3 supplies run out today")
        XCTAssertEqual(CompanyTodayWords.running(SupplyShortage(names: ["A", "B", "C"], days: 7)), "3 supplies run out in 7 days")
        XCTAssertEqual(CompanyTodayWords.list(["Accounting hours", "Legal hours", "Marketing hours"]), "Accounting hours, Legal hours and Marketing hours")
    }
}
