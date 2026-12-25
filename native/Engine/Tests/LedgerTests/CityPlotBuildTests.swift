import XCTest
import GameCore
import Property
@testable import Simulation

final class CityPlotBuildTests: XCTestCase {
    func testABuildingFinishedOnACityPlotKeepsItsCityAddress() throws {
        var e = try BuildTestSupport.engine()
        let country = e.state.homeCountryCode, city = BuildTestSupport.cityID(e)
        let read = try XCTUnwrap(e.cityMap(cityID: city, countryCode: country))
        let place = try XCTUnwrap(read.places.first { $0.status == .free && $0.place.kind == .emptyPlot && $0.place.area == .suburbs && $0.place.landM2 >= 400 })
        _ = e.buyCityPlace(placeID: place.id, cityID: city, countryCode: country, price: place.price)
        let plot = try XCTUnwrap(e.state.cityRecord(placeID: place.id)).ref
        XCTAssertEqual(plot.kind, .plot)
        _ = try e.startBuild(plot: plot, kind: .house, floors: 1, mode: .projectManager).get()
        for _ in 0..<200 where !e.state.buildProjects.isEmpty { BuildTestSupport.week(&e) }
        XCTAssertTrue(e.state.buildProjects.isEmpty)
        let built = try XCTUnwrap(e.state.cityRecord(placeID: place.id), "the finished building left its city plot").ref
        XCTAssertEqual(built.kind, .building)
        XCTAssertEqual(e.state.cityPlaceID(of: built), place.id)
        e.update { s, d, _ in s.settleCityPlaces(data: d) }
        XCTAssertEqual(e.state.cityPlaceID(of: built), place.id)
        XCTAssertEqual(e.cityMap(cityID: city, countryCode: country)?.places.first { $0.id == place.id }?.status, .mine)
    }
}
