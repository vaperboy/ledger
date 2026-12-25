import XCTest
import Property
@testable import Simulation

final class CityDemandTests: XCTestCase {
    func testMapPricesAndRentsFollowTheAreaDemandTheServerSends() throws {
        let e = try GameEngine.newTestGame(countryCode: "NO", playerName: "T", seed: 7)
        let city = e.state.player.cityID
        let calm = try XCTUnwrap(e.cityMap(cityID: city, countryCode: "NO"))
        let busy = try XCTUnwrap(e.cityMap(cityID: city, countryCode: "NO", demandMille: [.centre: 1100]))
        let centre = calm.places.filter { $0.place.area == .centre }
        XCTAssertFalse(centre.isEmpty)
        for place in centre {
            XCTAssertEqual(busy.place(place.id)?.price, place.price * 1100 / 1000)
            XCTAssertEqual(busy.place(place.id)?.monthlyRent, place.monthlyRent * 1100 / 1000)
        }
        for place in calm.places where place.place.area != .centre {
            XCTAssertEqual(busy.place(place.id)?.price, place.price)
        }
        let town = CityTownState(demandMille: [.centre: 850])
        XCTAssertEqual(town.demandMille[.centre], 850)
    }
}
