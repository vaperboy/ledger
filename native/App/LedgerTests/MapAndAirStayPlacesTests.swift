import XCTest
import Simulation
@testable import Ledger

@MainActor
final class MapAndAirStayPlacesTests: XCTestCase {
    func testAPlaceSomeoneElseHoldsLeavesBothTheMapListAndAirStay() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 7, story: .fresh, tradeID: "cafe")
        let offer = try XCTUnwrap(e.placeDirectory().first { $0.fromCity })
        let held = CityHolder(placeID: offer.cityPlaceID, name: "Another player", mine: false, tenure: .own)
        let towns = [offer.countryCode + "." + offer.cityID: CityTownState(holders: [held])]
        XCTAssertFalse(OfferedPlace.all(e, towns: towns).contains { $0.id == offer.id })
        XCTAssertEqual(OfferedPlace.all(e, towns: towns).map(\.id), e.placeDirectory(towns: towns).map(\.id))
    }
}
