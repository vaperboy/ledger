import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
@testable import Simulation

final class BuildMoneyScaleTests: XCTestCase {
    private struct HouseFigures {
        var plot: Double
        var buildCost: Double
        var worth: Double
        var monthlyRent: Double
    }

    private func houseFigures(_ e: GameEngine, district: String) throws -> HouseFigures {
        var g = e
        let city = BuildTestSupport.cityID(g)
        let offer = try XCTUnwrap(g.plotOffers(cityID: city, kind: .house).first { $0.district == district })
        let plot = try g.buyPlot(cityID: city, district: district, intendedKind: .house).get()
        let quote = try XCTUnwrap(g.buildQuote(plot: plot, kind: .house, floors: 1, luxury: 1, mode: .projectManager))
        let projectID = try g.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        BuildTestSupport.week(&g, count: quote.permitWeeks + quote.weeks + 4)
        let building = try XCTUnwrap(g.buildOverview().buildings.first)
        return HouseFigures(plot: offer.price, buildCost: quote.buildCost, worth: building.value, monthlyRent: building.fairRentPerUnit * Double(building.units))
    }

    func testLondonHouseCostsWhatComparablePremisesCost() throws {
        let e = try BuildTestSupport.engine()
        let country = try XCTUnwrap(e.data.countries["UK"])
        let city = try XCTUnwrap(country.cities.first { $0.id == BuildTestSupport.cityID(e) })
        let shop = try XCTUnwrap(e.data.catalog.tables.premises["shop"])
        let shopPerM2 = shop.pricePerM2 * pow(city.rent, 0.9) * e.state.economy.housing
        let centre = try houseFigures(e, district: "Riverside")
        let outskirts = try houseFigures(e, district: "Outskirts")
        print("LONDON HOUSE centre", centre, "outskirts", outskirts, "shop per m2", shopPerM2, "median wage", country.medianMonthlyWage)
        let hundredSquareMetres = shopPerM2 * 100
        XCTAssertGreaterThan(outskirts.worth, hundredSquareMetres * 0.3)
        XCTAssertLessThan(centre.worth, hundredSquareMetres * 1.5)
        XCTAssertGreaterThan(centre.worth, outskirts.worth)
        XCTAssertGreaterThan(outskirts.monthlyRent, country.medianMonthlyWage * 0.4)
        XCTAssertLessThan(centre.monthlyRent, country.medianMonthlyWage * 2)
        XCTAssertGreaterThan(centre.monthlyRent, outskirts.monthlyRent)
    }
}
