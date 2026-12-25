import XCTest
import Events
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


    func testAnOpenMuseumEarnsTicketsAndTellsWhenAPieceWasBought() throws {
        var e = try game()
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        let offer = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == .villa })
        let key = try e.buyHome(offerID: offer.id).get()
        XCTAssertTrue(e.setMuseumHome(key))
        XCTAssertEqual(e.museumTicketsAWeek, 0)
        var wines: [String] = []
        for _ in 0..<3 {
            let wine = try e.buyWine(HomeCatalog.wines[0].id).get()
            _ = try e.placeHomeThing(wine, home: key, room: .cellar).get()
            wines.append(wine)
        }
        XCTAssertEqual(e.museumTicketsAWeek, Double(3 * LateTuning.bundled.museum.ticket))
        let cash = e.state.cash
        e.runMuseumTickets()
        XCTAssertEqual(e.state.cash, cash + e.museumTicketsAWeek, accuracy: 0.5)
        XCTAssertEqual(e.museumTicketsLastWeek, e.museumTicketsAWeek)
        XCTAssertNotNil(e.homeVisit(key)?.things.first?.year)
        XCTAssertEqual(e.purchaseYear(wines[0]), GameCalendar.year(week: e.state.week))
    }

    func testAStadiumLiftEndsWhenItsEventIsOver() throws {
        var e = try game()
        let open = [CityLandmarkOpen(kind: "stadium", upkeepPaid: true)]
        e.noteCityLandmarks("NO.oslo", open: open, eventThisWeek: true, events: [1002], today: 1000)
        let lifted = 1 + LandmarkRules.effect(.stadium, upkeepPaid: true)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo", today: 1000), lifted, accuracy: 0.0001)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo", today: 1005), lifted, accuracy: 0.0001)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.oslo", today: 1006), 1)
        e.noteCityLandmarks("NO.bergen", open: open, eventThisWeek: false, events: [1020], today: 1000)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.bergen", today: 1000), 1)
        XCTAssertEqual(e.state.cityLandmarkLift("NO.bergen", today: 1019), lifted, accuracy: 0.0001)
    }

    func testAHostedEventBringsMoreCustomersOnItsDayInItsCityOnly() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        let company = try XCTUnwrap(e.state.company(id))
        let trade = try XCTUnwrap(e.data.catalog[company.type])
        let key = company.countryCode + "." + company.cityID
        func customers(_ e: GameEngine) throws -> Double {
            let now = try XCTUnwrap(e.state.company(id))
            return DemandModel.compute(now, trade, World(state: e.state, data: e.data)).customers
        }
        let today = TrustedClock.utcDay()
        let before = try customers(e)
        var elsewhere = e
        elsewhere.noteCityLandmarks("NO.bergen", open: [], eventThisWeek: true, events: [today], today: today)
        XCTAssertEqual(try customers(elsewhere), before, accuracy: 1e-6)
        var later = e
        later.noteCityLandmarks(key, open: [], eventThisWeek: true, events: [today + 2], today: today)
        XCTAssertEqual(try customers(later), before, accuracy: 1e-6)
        e.noteCityLandmarks(key, open: [], eventThisWeek: true, events: [today], today: today)
        XCTAssertEqual(try customers(e), before * (1 + LateTuning.bundled.events.eventDayFootfall), accuracy: before * 0.001)
        XCTAssertTrue(e.cityEffects(key).eventToday)
    }

    func testAMuseumInAHomeThatIsLetIsClosed() throws {
        var e = try game()
        let country = e.homeCountry.code
        let city = try XCTUnwrap(e.homeCities(countryCode: country).first)
        func buy(_ classID: HomeClassID) throws -> String {
            let offer = try XCTUnwrap(e.homeOffers(countryCode: country, cityID: city.id).first { $0.classID == classID })
            return try e.buyHome(offerID: offer.id).get()
        }
        _ = try buy(.studio)
        let key = try buy(.villa)
        XCTAssertTrue(e.setMuseumHome(key))
        let trophies = Array(Trophies.entries(e.state).map(\.id).prefix(3))
        e.update { s, _, _ in s.rest["ach28"] = .object(Dictionary(uniqueKeysWithValues: trophies.map { ($0, JSONValue.object(["w": .number(1)])) })) }
        for trophy in trophies { XCTAssertTrue(e.setMuseumTrophy(trophy, shown: true)) }
        XCTAssertTrue(e.museum().isOpen)
        let home = try XCTUnwrap(e.home(key))
        let rent = try XCTUnwrap(e.homeAverages(classID: home.classID, countryCode: home.countryCode, cityID: home.cityID)).rent
        _ = try e.letHome(key, monthlyRent: rent).get()
        XCTAssertFalse(e.museum().isOpen)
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
