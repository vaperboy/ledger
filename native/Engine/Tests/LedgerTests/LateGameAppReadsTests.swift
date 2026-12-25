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
        let offer = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == .villa })
        let key = try e.buyHome(offerID: offer.id).get()
        XCTAssertTrue(e.setMuseumHome(key))
        XCTAssertFalse(e.museum().isOpen)
        XCTAssertNil(e.homeVisit(key)?.museum)
        var wines: [String] = []
        for _ in 0..<3 {
            let wine = try e.buyWine(HomeCatalog.wines[0].id).get()
            _ = try e.placeHomeThing(wine, home: key, room: .cellar).get()
            wines.append(wine)
        }
        XCTAssertTrue(e.museum().isOpen)
        XCTAssertEqual(e.museum().theme, MuseumTheme(word: "wine", count: 3, needed: 3))
        XCTAssertEqual(e.homeVisit(key)?.museum, true)
        guard case .failure = e.sellWine(wines[0]) else { return XCTFail("a shown bottle was sold") }
        XCTAssertFalse(e.setMuseumTrophy("not-a-trophy", shown: true))
        XCTAssertTrue(e.setMuseumHome(nil))
        XCTAssertNil(e.museum().homeKey)
        XCTAssertNil(e.homeVisit(key)?.museum)
        _ = try e.sellWine(wines[0]).get()
    }
}

final class MuseumLendingTests: XCTestCase {
    func testALentPieceCannotBeSoldOrShownUntilItComesBack() throws {
        var e = try BuildTestSupport.engine(seed: 7, cash: 1_000_000_000)
        let wine = try e.buyWine(HomeCatalog.wines[0].id).get()
        XCTAssertNotNil(e.museumLendable(wine))
        XCTAssertTrue(e.lendToMuseum(wine, until: "2027-01-10"))
        XCTAssertEqual(e.lentUntil(wine), "2027-01-10")
        XCTAssertFalse(e.lendToMuseum(wine, until: "2027-02-01"))
        XCTAssertThrowsError(try e.sellWine(wine).get())
        e.bringBackLoans(today: "2027-01-10")
        XCTAssertEqual(e.lentUntil(wine), "2027-01-10")
        e.bringBackLoans(today: "2027-01-11")
        XCTAssertNil(e.lentUntil(wine))
        XCTAssertNoThrow(try e.sellWine(wine).get())
    }
}
