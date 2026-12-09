import XCTest
import GameCore
import Finance
import Property
@testable import Simulation

final class BuildPlotTests: XCTestCase {
    private func buy(_ e: inout GameEngine, _ city: String, _ district: String, _ kind: BuildingKind, sizeM2: Double? = nil) throws -> Plot {
        let ref = try e.buyPlot(cityID: city, district: district, intendedKind: kind, sizeM2: sizeM2).get()
        return try XCTUnwrap(e.state.plot(ref))
    }

    func testBuyingAPlotPaysTheDistrictPriceAndStoresThePlot() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let before = e.state.cash
        let ref = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let plot = try XCTUnwrap(e.state.plot(ref))
        XCTAssertEqual(plot.district, "Centre")
        XCTAssertEqual(plot.sizeM2, BuildTestSupport.rules(e).property.spec(for: .house).plotSizeM2)
        XCTAssertEqual(before - e.state.cash, plot.price, accuracy: 1)
        XCTAssertGreaterThan(plot.price, 0)
        XCTAssertEqual(e.state.plotsOwned().map(\.id), [plot.id])
        XCTAssertEqual(e.state.holdings.record(ref)?.owner, e.state.playerOwner)
        XCTAssertTrue(BuildTestSupport.gapsAreEmpty(e))
    }

    func testPlotPriceFollowsTheDistrictAndTheLandOfTheBuildingKind() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let centre = try buy(&e, city, "Centre", .house)
        let outskirts = try buy(&e, city, "Outskirts", .house)
        XCTAssertGreaterThan(centre.price, outskirts.price)
        let factory = try buy(&e, city, "Outskirts", .factory)
        let rules = BuildTestSupport.rules(e)
        let expected = PlotPricing.pricePerM2(cityPriceLevel: e.data.countries[e.state.homeCountryCode]!.cities.first { $0.id == city }!.rent, districtIndex: e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Outskirts"), landPriceFactor: rules.property.spec(for: .factory).landPriceFactor, tuning: rules.property) * factory.sizeM2
        XCTAssertEqual(factory.price, expected.rounded(), accuracy: 1)
    }

    func testABiggerPlotCanBeBoughtAndCostsMoreInProportion() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let small = try buy(&e, city, "Riverside", .house)
        let big = try buy(&e, city, "Riverside", .house, sizeM2: small.sizeM2 * 2)
        XCTAssertEqual(big.price, small.price * 2, accuracy: 2)
    }

    func testBuyingIsRefusedForUnknownCityDistrictOrTooLittleCash() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        XCTAssertEqual(e.buyPlot(cityID: "nowhere", district: "Centre", intendedKind: .house).failure, .unknownCity)
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Moon", intendedKind: .house).failure, .unknownDistrict)
        e.update { s, _, _ in Ledger.set(&s, to: 10) }
        let cash = e.state.cash
        XCTAssertEqual(e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).failure, .notEnoughCash)
        XCTAssertEqual(e.state.cash, cash)
        XCTAssertTrue(e.state.plotsOwned().isEmpty)
    }

    func testAFreshGameStoresTheDistrictsOfTheHomeCity() throws {
        let e = try BuildTestSupport.engine()
        let districts = e.state.districts(country: e.state.homeCountryCode, city: BuildTestSupport.cityID(e))
        XCTAssertEqual(Set(districts.map(\.name)), ["Centre", "Old Town", "Riverside", "Outskirts"])
        XCTAssertTrue(districts.allSatisfy { $0.valueIndex == $0.baseline })
    }

    func testDistrictValueMovesWeeklyTowardTheHousingMarketAndPlotsFollow() throws {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let ref = try e.buyPlot(cityID: city, district: "Centre", intendedKind: .house).get()
        let valueBefore = e.state.buildingValue(ref)
        let indexBefore = e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Centre")
        e.update { s, _, _ in s.economy.housing = 1.4 }
        BuildTestSupport.week(&e, count: 10)
        let indexAfter = e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Centre")
        XCTAssertGreaterThan(indexAfter, indexBefore)
        XCTAssertLessThanOrEqual(indexAfter, indexBefore * pow(1.03, 10))
        XCTAssertGreaterThan(e.state.buildingValue(ref), valueBefore)
        e.update { s, _, _ in s.economy.housing = 0.7 }
        BuildTestSupport.week(&e, count: 40)
        XCTAssertLessThan(e.state.districtIndex(country: e.state.homeCountryCode, city: city, name: "Centre"), indexAfter)
    }

    func testAStandardGameWithNothingBuiltStaysQuiet() throws {
        var e = try BuildTestSupport.engine()
        let cash = e.state.cash
        BuildTestSupport.week(&e, count: 5)
        XCTAssertEqual(e.state.cash, cash)
    }
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
