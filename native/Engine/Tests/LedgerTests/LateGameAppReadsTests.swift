import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
import LateGame
@testable import Simulation

final class LateGameAppReadsTests: XCTestCase {
    private func game() throws -> GameEngine { try BuildTestSupport.engine(seed: 7, cash: 20_000_000_000) }

    func testLandmarksLiftCityCustomersOnlyWhenTheyShould() throws {
        var e = try game()
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo"), 1)
        let open = [CityLandmarkOpen(kind: "stadium", upkeepPaid: true), CityLandmarkOpen(kind: "airport", upkeepPaid: true)]
        e.noteCityLandmarks("NO.oslo", open: open, eventThisWeek: false)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo"), 1 + LandmarkRules.effect(.airport, upkeepPaid: true), accuracy: 0.0001)
        e.noteCityLandmarks("NO.oslo", open: open, eventThisWeek: true)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo"), 1 + LandmarkRules.effect(.airport, upkeepPaid: true) + LandmarkRules.effect(.stadium, upkeepPaid: true), accuracy: 0.0001)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.bergen"), 1)
        e.noteCityLandmarks("NO.oslo", open: [], eventThisWeek: false)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo"), 1)
    }

    func testAMuseumIsAHomeYouOwnAndVisitorsSeeIt() throws {
        var e = try game()
        XCTAssertFalse(e.setMuseumHome("b999999"))
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        let offer = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == .house })
        let key = try e.buyHome(offerID: offer.id).get()
        XCTAssertNil(e.homeVisit(key)?.museum)
        XCTAssertTrue(e.setMuseumHome(key))
        XCTAssertEqual(e.museum().homeKey, key)
        XCTAssertEqual(e.homeVisit(key)?.museum, true)
        XCTAssertFalse(e.setMuseumTrophy("not-a-trophy", shown: true))
        XCTAssertTrue(e.setMuseumHome(nil))
        XCTAssertNil(e.museum().homeKey)
        XCTAssertNil(e.homeVisit(key)?.museum)
    }
}
