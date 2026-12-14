import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation
@testable import Businesses

final class MoneyLoopDealerTests: XCTestCase {
    private func dealer(seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        guard case .success(let id) = e.startCompany(tradeID: "usedcar", cityID: e.state.player.cityID) else { throw SetupFailure("no used car dealer") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        e.update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
        return (e, id)
    }

    func testUsedCarAskedAtAbsurdPricesNeverSellsAboveAFairMargin() throws {
        let (base, id) = try dealer()
        var ran = 0
        for multiple in [1.0, 2.0, 5.0, 50.0, 1000.0] {
            var e = base
            var carID = 0
            e.update { s, _, _ in
                guard let i = s.companyIndex(id) else { return }
                _ = UsedCarDealer.addStock(&s, companyIndex: i, car: UsedCarDealer.YardCar(title: "Probe car", family: "car", fair: 200_000, wear: 0.25, visibleWear: 0.25, kilometres: 60_000), price: 180_000)
                carID = s.vehicleStock(of: id).last?["id"].int ?? 0
            }
            guard carID != 0 else { continue }
            XCTAssertEqual(e.setUsedCarPrice(companyID: id, carID: carID, price: 200_000 * multiple), .applied)
            for _ in 0..<(7 * 16) { e.nextDay() }
            for sale in e.usedCarSales(companyID: id) where sale.title == "Probe car" {
                ran += 1
                XCTAssertLessThanOrEqual(sale.price, 200_000 * 1.5, "car with a fair price of 200000 asked at \(200_000 * multiple) sold for \(sale.price), bought for \(sale.buyPrice)")
            }
        }
        XCTAssertGreaterThan(ran, 0, "no probe car sold at any price, probe did not judge anything")
    }

    func testUsedCarPriceOfZeroNegativeOrNotANumberIsRefused() throws {
        var (e, id) = try dealer()
        var carID = 0
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            _ = UsedCarDealer.addStock(&s, companyIndex: i, car: UsedCarDealer.YardCar(title: "Probe car", family: "car", fair: 200_000, wear: 0.25, visibleWear: 0.25, kilometres: 60_000), price: 180_000)
            carID = s.vehicleStock(of: id).last?["id"].int ?? 0
        }
        for price in [0.0, -1.0, -1e9, .nan, .infinity] {
            XCTAssertNotEqual(e.setUsedCarPrice(companyID: id, carID: carID, price: price), .applied, "price \(price) accepted")
        }
    }

    func testUsedCarBoughtInTheYardAndSoldAsIsTheSameWeekLosesMoney() throws {
        var (e, id) = try dealer()
        let a = MoneyLoop.book(e)
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            _ = UsedCarDealer.addStock(&s, companyIndex: i, car: UsedCarDealer.YardCar(title: "Probe car", family: "car", fair: 200_000, wear: 0.6, visibleWear: 0.6, kilometres: 60_000), price: 180_000)
        }
        let carID = try XCTUnwrap(e.state.vehicleStock(of: id).last?["id"].int)
        for _ in 0..<(7 * 3) { e.nextDay() }
        _ = e.sellUsedCarAsIs(companyID: id, carID: carID)
        _ = e.sellUsedCarAsIs(companyID: id, carID: carID)
        let b = MoneyLoop.book(e)
        XCTAssertLessThanOrEqual(b.cash - a.cash, 0, "a car bought for 180000 and sold as is twice moved cash by \(MoneyLoop.money(b.cash - a.cash))")
    }
}
