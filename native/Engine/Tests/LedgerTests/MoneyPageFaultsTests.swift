import XCTest
import GameCore
@testable import Finance
import Businesses
import Investments
@testable import Simulation

final class MoneyPageFaultsTests: XCTestCase {
    func testWhereTheMoneyGoesAddsUpToWhatWentOut() throws {
        var e = try ScenarioTests.engine("UK")
        _ = ScenarioTests.start(&e, "cafe")
        for _ in 0..<15 { _ = e.nextDay() }
        let statement = try XCTUnwrap(e.bankStatement(.personal, kind: .week))
        XCTAssertEqual(statement.spending.reduce(0) { $0 + $1.amount }, statement.moneyOut, accuracy: 1)
        XCTAssertFalse(statement.spending.contains { $0.id == "dep" || $0.label.hasPrefix("Wear") })
    }

    func testTheBookkeepingCostHasOneName() {
        XCTAssertEqual(GameEngine.costLabels.first { $0.key == "acc" }?.label, "Bookkeeping")
        XCTAssertEqual(Payments.categoryNames["acc"], "Bookkeeping")
    }

    func testAMarketPurchaseSaysWhatWasBought() throws {
        _ = try ScenarioTests.engine("NO")
        let good = try XCTUnwrap(GoodsUse.catalogue?.goods.first)
        XCTAssertEqual(GameState.marketLabel(.purchase, paying: true, goods: good.id), "\(good.name) bought")
        XCTAssertEqual(GameState.marketLabel(.purchase, paying: false, goods: good.id), "\(good.name) sold")
    }

    func testTheNextPayRunCountsEveryRunBeforePayday() {
        let start = Payday.dayNumber(week: 0, day: 0)
        for company in 0..<7 {
            let today = start + 3
            let payday = today + 13
            let runs = (today + 1...payday).filter { ($0 - start) % 7 == GameCalendar.slot(ofCompany: company) }.count
            XCTAssertEqual(GameEngine.payRuns(ofCompany: company, after: today, through: payday), runs)
            XCTAssertGreaterThanOrEqual(runs, 1)
        }
        XCTAssertEqual(GameEngine.payRuns(ofCompany: 1, after: start, through: start + 14), 2)
    }
}

final class SeatedTradesTests: XCTestCase {
    func testOnlyPlacesWhereGuestsSitDownHaveSeats() throws {
        let e = try ScenarioTests.engine("NO")
        for id in ["cafe", "cinema", "restaurant"] {
            let bd = try XCTUnwrap(e.data.catalog[id])
            XCTAssertNotNil(PlaceFigures.seats(squareMetres: 200, extra: 0, bd), id)
        }
        for id in ["gym", "hotel", "nursery", "carehome"] {
            let bd = try XCTUnwrap(e.data.catalog[id])
            XCTAssertNil(PlaceFigures.seats(squareMetres: 200, extra: 0, bd), id)
        }
    }
}

final class PaybackPeriodTests: XCTestCase {
    func testAPlaceThatHasBeenLosingForAMonthIsNotPayingBack() throws {
        let e = try ScenarioTests.engine("NO")
        let days = Array(repeating: 1_000.0, count: 26) + Array(repeating: -100.0, count: 30)
        let back = StorePayback.make(cost: 100_000, earned: days.reduce(0, +), days: days, currency: e.homeCurrency)
        XCTAssertNil(back.monthsLeft)
        XCTAssertEqual(back.monthly ?? 0, -3_000, accuracy: 0.01)
        XCTAssertTrue(back.text.contains("losing money right now"), back.text)
    }
}

final class IndexFundTimingTests: XCTestCase {
    func testTheIndexFundMovesInTheSameStepAsTheIndex() throws {
        let e = try ScenarioTests.engine("NO")
        var s = e.state
        for _ in 0 ..< 8 {
            let index = s.rest["idx"]?.double ?? 100
            let fund = s.rest["fundPx"]?["idx"].double ?? 100
            Markets.weekly(&s)
            let move = (s.rest["idx"]?.double ?? 0) / index
            let fundMove = (s.rest["fundPx"]?["idx"].double ?? 0) / fund
            XCTAssertEqual(fundMove, move - 0.0002, accuracy: 0.000001)
            let held = s.rest["fundPx"]?["idx"].double ?? 0
            Markets.fundsWeekly(&s)
            XCTAssertEqual(s.rest["fundPx"]?["idx"].double ?? 0, held, accuracy: 0.000001)
        }
    }
}
