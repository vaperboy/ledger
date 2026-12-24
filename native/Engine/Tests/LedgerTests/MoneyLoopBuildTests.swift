import XCTest
import GameCore
import Countries
import Finance
import Property
import Production
import PlayerMarket
@testable import Businesses
@testable import Simulation

final class MoneyLoopBuildTests: XCTestCase {
    func testTownGoodsBoughtAndSoldBackNeverEarnMore() throws {
        let base = try BuildTestSupport.engine()
        var probe = base
        let farm = BuildTestSupport.addBuilding(&probe, kind: .farm, insured: true)
        let rules = BuildTestSupport.rules(base)
        var checked = 0
        for good in rules.production.goods.prefix(60) {
            for quantity in [1.0, 37.0, 500.0] {
                var e = probe
                let a = MoneyLoop.book(e)
                guard case .success(let paid) = e.buyStockFromTown(good: good.id, quantity: quantity, building: farm) else { continue }
                MoneyLoop.noGain("\(good.id.rawValue) x\(quantity) bought from the town (cost \(MoneyLoop.money(paid)))", from: a, to: MoneyLoop.book(e))
                guard case .success(let got) = e.sellLeftoversToTown(building: farm, good: good.id) else { continue }
                checked += 1
                XCTAssertLessThanOrEqual(got, paid + 0.01, "\(good.id.rawValue) x\(quantity): paid \(MoneyLoop.money(paid)), got back \(MoneyLoop.money(got)) from the town the same week")
            }
        }
        XCTAssertGreaterThan(checked, 5)
    }

    func testTownSaleWithNegativeOrHugeQuantityPaysNoMoreThanTheStock() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm, insured: true)
        let bread = GoodID(rawValue: "bread")
        guard case .success(let paid) = e.buyStockFromTown(good: bread, quantity: 100, building: farm) else { return XCTFail("could not stock the farm") }
        for q in [-100.0, -1e9, 1e9, .infinity, .nan, 0.0] {
            var c = e
            let a = c.state.cash
            let got = (try? c.sellLeftoversToTown(building: farm, good: bread, quantity: q).get()) ?? 0
            XCTAssertLessThanOrEqual(c.state.cash - a, paid + 0.01, "selling quantity \(q) of 100 bought for \(MoneyLoop.money(paid)) paid \(MoneyLoop.money(got))")
            XCTAssertLessThanOrEqual(c.netWorth.total, e.netWorth.total + paid + 0.01)
        }
    }

    func testTownPurchaseWithTinyOrNegativeQuantityIsNotFreeStock() throws {
        var e = try BuildTestSupport.engine()
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm, insured: true)
        let bread = GoodID(rawValue: "bread")
        let a = MoneyLoop.book(e)
        for q in [-500.0, 1e-9, 0.004, 0.0] {
            _ = e.buyStockFromTown(good: bread, quantity: q, building: farm)
        }
        let paid = a.cash - e.state.cash
        let got = (try? e.sellLeftoversToTown(building: farm, good: bread).get()) ?? 0
        XCTAssertLessThanOrEqual(got, paid + 0.01, "tiny quantities cost \(MoneyLoop.money(paid)) and sold for \(MoneyLoop.money(got))")
    }

    func testPlotBoughtThenCountedAtNoMoreThanItsPrice() throws {
        let e0 = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e0)
        let country = e0.data.countries[e0.state.homeCountryCode]
        let districts = country?.cities.first { $0.id == city }.map { _ in ["Centre", "Outskirts", "Suburb", "Old Town", "Docks"] } ?? ["Centre"]
        var bought = 0
        for kind in BuildingKind.allCases {
            for name in districts {
                var e = e0
                let a = MoneyLoop.book(e)
                guard case .success = e.buyPlot(cityID: city, district: name, intendedKind: kind) else { continue }
                bought += 1
                let b = MoneyLoop.book(e)
                XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "plot for \(kind) in \(name): paid \(MoneyLoop.money(a.cash - b.cash)), net worth rose \(MoneyLoop.money(b.worth - a.worth))")
            }
        }
        XCTAssertGreaterThan(bought, 0, "no plot could be bought, district names unknown")
    }

    func testPlotSizeExtremesCostAtLeastWhatTheyAreWorth() throws {
        let e0 = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e0)
        for size in [-1000.0, 0.0, 1.0, 1e-6, 1e7] {
            var e = e0
            let a = MoneyLoop.book(e)
            guard case .success = e.buyPlot(cityID: city, district: "Centre", intendedKind: .house, sizeM2: size) else { continue }
            let b = MoneyLoop.book(e)
            XCTAssertLessThanOrEqual(b.worth, a.worth + MoneyLoop.tolerance, "plot size \(size): paid \(MoneyLoop.money(a.cash - b.cash)), net worth rose \(MoneyLoop.money(b.worth - a.worth))")
            XCTAssertLessThanOrEqual(b.cash, a.cash)
        }
    }

    func testPlotBoughtThenListedAtTheTopOfTheBandEarnsNoMore() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        var control = e
        for _ in 0..<35 { control.nextDay() }
        let cash0 = e.state.cash
        guard case .success(let plot) = e.buyPlot(cityID: city, district: "Centre", intendedKind: .house) else { return XCTFail("no plot") }
        let paid = cash0 - e.state.cash
        e.nextDay()
        let band = try XCTUnwrap(e.marketReference(asset: plot))
        XCTAssertFalse(e.listPlotForSale(plot: plot, price: band.highestPrice).isRefused)
        for _ in 0..<34 { e.nextDay() }
        let got = e.state.cash - control.state.cash + paid
        XCTAssertLessThanOrEqual(got, paid + MoneyLoop.tolerance, "plot paid \(MoneyLoop.money(paid)), got back \(MoneyLoop.money(got)) listed at \(MoneyLoop.money(band.highestPrice)) (reference \(MoneyLoop.money(band.referencePrice)))")
    }
}
