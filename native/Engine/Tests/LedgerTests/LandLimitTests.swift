import XCTest
import GameCore
import Countries
import Property
@testable import Simulation

final class LandLimitTests: XCTestCase {
    private func buyCasinos(_ e: inout GameEngine, countryCode: String? = nil, cityID: String) -> [Result<AssetRef, BuildRefusal>] {
        (0..<40).map { _ in e.buyPlot(cityID: cityID, district: "Outskirts", intendedKind: .farm, countryCode: countryCode) }
    }

    func testBuyingUntilThePoolIsEmptyIsRefusedAndTakesNoMoney() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let released = try XCTUnwrap(e.landRead()).releasedM2
        let fits = Int(released / 20_000)
        let results = buyCasinos(&e, cityID: city)
        XCTAssertEqual(results.filter { if case .success = $0 { return true } else { return false } }.count, fits)
        let cash = e.state.cash
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm), .failure(.noLandLeft))
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertEqual(e.buyPlotRefusal(cityID: city, district: "Outskirts", kind: .farm), .noLandLeft)
        XCTAssertFalse(try XCTUnwrap(e.plotOffers(cityID: city, kind: .farm).first).fitsLand)
    }

    func testTwoCountriesHaveSeparatePools() throws {
        var e = try BuildTestSupport.engine()
        let norwayCity = try XCTUnwrap(e.data.countries["NO"]?.cities.first?.id)
        let norwayFits = Int(LandRules.minimumCountrySquareMetres * LandRules.releasedShare / 20_000)
        for _ in 0..<norwayFits { XCTAssertNoThrow(try e.buyPlot(cityID: norwayCity, district: "Outskirts", intendedKind: .farm, countryCode: "NO").get()) }
        XCTAssertEqual(e.buyPlot(cityID: norwayCity, district: "Outskirts", intendedKind: .farm, countryCode: "NO"), .failure(.noLandLeft))
        XCTAssertEqual(try XCTUnwrap(e.landRead(countryCode: "NO")).leftM2, 8_000)
        XCTAssertEqual(try XCTUnwrap(e.landRead()).share, 1)
        XCTAssertNoThrow(try e.buyPlot(cityID: BuildTestSupport.cityID(e), district: "Outskirts", intendedKind: .farm).get())
    }

    func testAnOldStateWithOwnedPlotsAndNoStoredFigureCountsThemAsUsed() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        _ = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get()
        _ = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        BuildTestSupport.addBuilding(&e, kind: .house)
        let buildingSize = try XCTUnwrap(e.state.buildingsOwned().first).plot.sizeM2
        e.update { s, _, _ in s.rest[StateKey.landUsed] = nil }
        let total = try XCTUnwrap(e.landRead()).releasedM2
        XCTAssertEqual(try XCTUnwrap(e.landRead()).leftM2, total - 20_250 - buildingSize)
        _ = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .house).get()
        XCTAssertEqual(try XCTUnwrap(e.landRead()).leftM2, total - 20_500 - buildingSize)
    }

    func testListingAPlotForSaleDoesNotRefillTheLand() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let plot = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get()
        let left = try XCTUnwrap(e.landRead()).leftM2
        XCTAssertFalse(e.listPlotForSale(plot: plot, price: try XCTUnwrap(e.state.plot(plot)).price).isRefused)
        XCTAssertEqual(try XCTUnwrap(e.landRead()).leftM2, left)
    }

    func testOnlyThirtyPercentIsOnSaleAndRaisingTheShareLetsBuyingContinue() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let read = try XCTUnwrap(e.landRead())
        XCTAssertEqual(read.releasedM2, read.totalM2 * 0.3, accuracy: 0.001)
        _ = buyCasinos(&e, cityID: city)
        XCTAssertLessThan(try XCTUnwrap(e.landRead()).leftM2, 20_000)
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm), .failure(.noLandLeft))
        e.update { s, _, _ in s.rest[StateKey.landReleased] = .object([s.homeCountryCode: .number(0.6)]) }
        XCTAssertNoThrow(try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get())
    }

    func testTheShareFallsAsLandIsBought() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        var shares = [try XCTUnwrap(e.landRead()).share]
        for _ in 0..<3 {
            _ = try e.buyPlot(cityID: city, district: "Outskirts", intendedKind: .farm).get()
            shares.append(try XCTUnwrap(e.landRead()).share)
        }
        XCTAssertEqual(shares.first, 1)
        XCTAssertEqual(shares, shares.sorted(by: >))
        XCTAssertLessThan(try XCTUnwrap(shares.last), 1)
    }
}
