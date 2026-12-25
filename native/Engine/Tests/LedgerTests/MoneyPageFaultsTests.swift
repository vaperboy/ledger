import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class MoneyPageFaultsTests: XCTestCase {
    func testWhereTheMoneyGoesAddsUpToWhatWentOut() throws {
        var e = try ScenarioTests.engine("GB")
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
