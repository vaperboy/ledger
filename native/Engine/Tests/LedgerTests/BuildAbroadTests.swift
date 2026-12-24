import XCTest
import GameCore
import Countries
import Businesses
import Property
import Production
@testable import Simulation

final class BuildAbroadTests: XCTestCase {
    func testMaterialsCostWhatTheyCostWhereTheBuildingStands() throws {
        var e = try BuildTestSupport.engine()
        let city = try XCTUnwrap(e.data.countries["NO"]?.cities.first).id
        let size = BuildRules(state: e.state, data: e.data).property.spec(for: .house).plotSizeM2
        var ref = AssetRef(kind: .plot, id: 0)
        e.update { s, _, _ in
            let plot = Plot(id: s.makeID(), country: "NO", city: city, district: "Centre", sizeM2: size, price: 1_000_000)
            ref = plot.assetRef
            s.addPlot(plot, intendedKind: .house, value: 1_000_000)
        }
        let abroad = try XCTUnwrap(e.buildQuote(plot: ref, kind: .house, floors: 1, luxury: 1, mode: .projectManager))
        let index = try XCTUnwrap(e.data.countries["NO"]).costIndex
        let catalogue = try ProductionCatalogue.bundled()
        var expected = 0.0
        for material in abroad.materials {
            let list = try XCTUnwrap(catalogue.good(material.good)).basePrice * index * e.state.economy.inflationIndex
            expected += Double(material.needed) * GoodsMarket.price(e.state, material.good, countryCode: "NO", listPrice: list)
        }
        XCTAssertGreaterThan(expected, 0)
        XCTAssertEqual(abroad.materialCost, expected, accuracy: 0.01)
        XCTAssertNotEqual(index, try XCTUnwrap(e.data.countries["UK"]).costIndex)
        let started = try e.startBuild(plot: ref, kind: .house, floors: 1, mode: .projectManager).get()
        XCTAssertEqual(try XCTUnwrap(e.state.buildProject(started)).project.plan.materialCost, expected, accuracy: 0.01)
    }
}
