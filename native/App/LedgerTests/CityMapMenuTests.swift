import XCTest
import GameCore
import Property
import Countries
import Simulation
@testable import Ledger

@MainActor
final class CityMapMenuTests: XCTestCase {
    private func read() throws -> (engine: GameEngine, read: CityMapRead) {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        return (engine, try XCTUnwrap(engine.cityMap()))
    }

    func testTheListShowsTheCheapestFirstAndKeepsYoursApart() throws {
        var city = try read().read
        city.places[0].status = .mine
        let list = CityListRead.of(city.places)
        XCTAssertEqual(list.mine.map(\.id), [city.places[0].id])
        XCTAssertFalse(list.rent.isEmpty)
        XCTAssertFalse(list.buy.isEmpty)
        XCTAssertEqual(list.rent.map(\.asked), list.rent.map(\.asked).sorted())
        XCTAssertEqual(list.buy.map(\.asked), list.buy.map(\.asked).sorted())
        XCTAssertTrue(Set(list.rent.map(\.id)).isDisjoint(with: list.buy.map(\.id)))
    }

    func testTheSheetCountsMatchTheList() throws {
        let places = try read().read.places
        let ask = CityAskRead.of(places, jobs: 3, vans: 4)
        let list = CityListRead.of(places)
        XCTAssertEqual(ask.rent, list.rent.count)
        XCTAssertEqual(ask.buy, list.buy.count)
        XCTAssertEqual(ask.jobs, 3)
        XCTAssertEqual(ask.vans, 4)
    }

    func testAStreetIsFoundByItsName() throws {
        let places = try read().read.places
        let wanted = try XCTUnwrap(places.first)
        let found = CityAskRead.found(places, query: wanted.place.address, names: [:])
        XCTAssertTrue(found.contains { $0.id == wanted.id })
        XCTAssertTrue(CityAskRead.found(places, query: "  ", names: [:]).isEmpty)
    }

    func testMyPlacesSaysWhenYouOwnNothingAndAlwaysKeepsMyHome() throws {
        let found = try read()
        let mine = CityMyPlacesRead.of(found.engine, read: found.read)
        XCTAssertTrue(mine.rows.contains { $0.kind == .home })
        if mine.places == 0 { XCTAssertTrue(mine.summary.hasPrefix("You own no property yet.")) }
    }

    func testMoreSaysHowMuchOfTheCityIsTaken() {
        XCTAssertEqual(CityMoreRead(places: 3600, taken: 2412).headline, "Two of three places are taken")
        XCTAssertEqual(CityMoreRead(places: 3600, taken: 2412).free, 1188)
        XCTAssertEqual(CityMoreRead(places: 100, taken: 49).headline, "Half of the places are taken")
    }

    func testACompanyThatWorksFromHomeSharesTheHomeRow() {
        let row = CityMyPlacesRead.homeRow(placeID: "h", line: "Skogveien 9. You rent it.", workers: [CityHomeWorker(name: "Fjordlund Partners", profit: 4180)])
        XCTAssertEqual(row.kind, .home)
        XCTAssertEqual(row.title, "My home")
        XCTAssertEqual(row.line, "Skogveien 9. You rent it. Fjordlund Partners works here.")
        XCTAssertEqual(row.profit, 4180)
        XCTAssertNil(CityMyPlacesRead.homeRow(placeID: nil, line: nil, workers: []).profit)
    }

    func testOnlyThePlaceRowsScrollSoTheButtonsStayInReach() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Build/CityMyPlaces.swift")
        let source = try String(contentsOf: root, encoding: .utf8)
        XCTAssertTrue(source.contains("CityMapCardFit(most: Self.rowsShare) { rows(read) }\n            doors"))
        XCTAssertLessThanOrEqual(CityMyPlacesCard.rowsShare, 0.3)
    }

    func testANewShopWithAPartyIsOneRowOfNews() throws {
        let changes = try JSONDecoder().decode([CityChange].self, from: Data("""
        [{"placeID":"a","kind":"opened","address":"A 1","distance":1,"at":1},{"placeID":"b","kind":"freed","address":"B 2","distance":1,"at":1}]
        """.utf8))
        let openings = try JSONDecoder().decode([CityOpeningNear].self, from: Data("""
        [{"placeID":"a","address":"A 1","company":"Lund Bakeri","openedAt":1,"visited":false}]
        """.utf8))
        XCTAssertEqual(CityNeighbours.once(changes, openings: openings).map(\.placeID), ["b"])
        XCTAssertEqual(CityNeighbours.once(changes, openings: []).count, 2)
    }

    func testOnlyChipsThatOpenSomethingCarryAChevron() {
        var choice = CityMapChoice()
        choice.pick(.rent)
        choice.pick(.customers)
        choice.pickVans()
        XCTAssertEqual(CityMapChipRead.of(choice).map(\.opens), [true, false, false])
        choice.pickJobs()
        XCTAssertEqual(CityMapChipRead.of(choice).first?.opens, true)
    }

    func testGreenGroundMeansOneThingAtATime() {
        XCTAssertEqual(CityMapPainter.ground(mine: false, matched: true, coloured: false), CityMapTones.go)
        XCTAssertNil(CityMapPainter.ground(mine: false, matched: true, coloured: true))
        XCTAssertEqual(CityMapPainter.ground(mine: true, matched: false, coloured: true), CityMapTones.glassLit)
    }

    func testTheColourOnTheGroundNeverBecomesOneWash() {
        let cells: [CityMapHeat] = (0..<12).flatMap { (x: Int) -> [CityMapHeat] in
            (0..<12).map { (y: Int) -> CityMapHeat in
                let at: CGPoint = CGPoint(x: Double(x) * 110, y: Double(y) * 55)
                return CityMapHeat(at: at, value: (x + y) % 2 == 0 ? 1 : 0)
            }
        }
        let zones = CityMapHeat.zones(cells, radius: 84)
        XCTAssertFalse(zones.isEmpty)
        XCTAssertLessThanOrEqual(zones.count, cells.count / 3)
        for (i, a) in zones.enumerated() {
            for b in zones.dropFirst(i + 1) { XCTAssertGreaterThanOrEqual(hypot((a.at.x - b.at.x) / 2, a.at.y - b.at.y), 84) }
        }
        XCTAssertTrue(CityMapHeat.zones([CityMapHeat(at: .zero, value: 0.5)], radius: 84).isEmpty)
    }

    func testPriceTagsNeverLieOnEachOtherAtAnyRank() {
        let row = (0..<12).map { CityMapPin(at: CGPoint(x: Double($0) * 80, y: Double($0 % 3) * 30), text: "1", kind: .plot, rank: 2) }
        let ranked = CityMapPin.ranked(row)
        let spacing: [CGSize] = [CGSize(width: 300, height: 180), CGSize(width: 170, height: 95), CGSize(width: 110, height: 55)]
        for level in 0..<3 {
            let shown = ranked.filter { $0.rank <= level }
            for (i, a) in shown.enumerated() {
                XCTAssertFalse(shown.dropFirst(i + 1).contains { abs($0.at.x - a.at.x) < spacing[level].width && abs($0.at.y - a.at.y) < spacing[level].height }, "level \(level)")
            }
        }
    }

    func testTheCardKnowsWhatKindOfPlaceWasTapped() {
        func kind(free: Bool = false, mine: Bool = true, home: Bool = false, floors: Bool = false, business: Bool = false, lease: Bool = false) -> CityCardKind {
            CityCardKind.of(free: free, mine: mine, isHome: home, floors: floors, business: business, lease: lease, floorM2: 240)
        }
        XCTAssertEqual(kind(free: true, mine: false), .free)
        XCTAssertEqual(kind(mine: false), .theirs)
        XCTAssertEqual(kind(home: true), .home)
        XCTAssertEqual(kind(floors: true), .building)
        XCTAssertEqual(kind(business: true, lease: true), .business)
        XCTAssertEqual(kind(), .rentedOut)
        XCTAssertEqual(kind(lease: true), .yours)
    }

    func testTheCardUsesTheWordsOfTheSheet() {
        let kept: NumberStyle = NumberStyle.home
        defer { NumberStyle.home = kept }
        NumberStyle.home = .english
        XCTAssertEqual(CityCardWords.offered(.shopBuilding, floorM2: 260, buying: false, address: "Sagveien 22"), "Shop to rent, Sagveien 22")
        XCTAssertEqual(CityCardWords.offer(buying: false, hard: false), "Empty now. The city rents it out.")
        XCTAssertEqual(CityCardWords.offer(buying: false, hard: true), "Hard to staff. The city rents it out.")
        XCTAssertEqual(CityCardWords.staffing(minutes: 48, askPercent: 12, hasStop: false).map(\.text),
                       ["No bus or tram nearby", "Staff travel about 48 minutes", "Staff ask about 12% more pay"])
        XCTAssertEqual(CityCardDetail.line([.contest, .party]), "your contest, opening party")
    }

    func testThePricesViewTagsFreePlacesOnly() {
        var made = CityMapContent(layer: .prices)
        made.pins = [CityMapPin(at: .zero, text: "17k", kind: .place, rank: 0, placeID: "free", tone: 0),
                     CityMapPin(at: CGPoint(x: 900, y: 900), text: "9k", kind: .place, rank: 0, placeID: "taken")]
        let ids = made.callouts(CityMapAsk(), step: CityMapStep(zoom: 0.8)).map(\.id)
        XCTAssertTrue(ids.contains("price.free"))
        XCTAssertFalse(ids.contains("price.taken"))
    }

    func testClosingAPlaceOpenedFromTheListReturnsToTheSameRows() {
        var trip = CityListTrip()
        trip.flip()
        trip.position = "row 40"
        trip.opened()
        XCTAssertFalse(trip.listed)
        trip.position = nil
        trip.closed()
        XCTAssertTrue(trip.listed)
        XCTAssertEqual(trip.position, "row 40")
    }

    func testAPlaceTappedOnTheMapClosesToTheMap() {
        var trip = CityListTrip()
        trip.closed()
        XCTAssertFalse(trip.listed)
        trip.flip()
        trip.opened()
        trip.leftForTheMap()
        trip.closed()
        XCTAssertFalse(trip.listed)
    }

    func testASwipeClosesTheCardFromTheEdgeOrDownwards() {
        XCTAssertTrue(CityCardSwipe.closes(from: CGPoint(x: 10, y: 500), by: CGSize(width: 120, height: 10), fits: false))
        XCTAssertTrue(CityCardSwipe.closes(from: CGPoint(x: 200, y: 500), by: CGSize(width: 5, height: 120), fits: true))
        XCTAssertFalse(CityCardSwipe.closes(from: CGPoint(x: 200, y: 500), by: CGSize(width: 5, height: 120), fits: false))
        XCTAssertFalse(CityCardSwipe.closes(from: CGPoint(x: 200, y: 500), by: CGSize(width: 120, height: 10), fits: true))
    }

    func testTheMapOpensByYourLastPlaceThenYourHomeThenTheCentre() {
        XCTAssertEqual(CityMapOpening.place(last: "a", home: "h", mine: ["a", "h"]), "a")
        XCTAssertEqual(CityMapOpening.place(last: "sold", home: "h", mine: ["a", "h"]), "h")
        XCTAssertEqual(CityMapOpening.place(last: nil, home: nil, mine: ["a", "b"]), "a", "Without a home here the map still stands on a place that is yours")
        XCTAssertNil(CityMapOpening.place(last: "sold", home: "h", mine: []))
        XCTAssertGreaterThanOrEqual(CityMapCalm.bundled.openZoom, CityMapCalm.bundled.closeFrom)
    }

    func testOnlySoManyPeopleAndCarsStandCloseTogether() throws {
        let city = try read().read
        let scene = CityMapScene(places: city.places, filtering: false, matches: { (_: CityPlaceRead) -> Bool in true },
                                 price: { (_: CityPlaceRead) -> String in "" }, light: CityMapLight(), serial: 1,
                                 life: CityMapLife(crowds: CityMapLife.crowds(city.places, hour: 12)))
        let zoom = CGFloat(CityMapCalm.bundled.openZoom)
        let window = CGRect(x: scene.heart.x - 195 / zoom, y: scene.heart.y - 422 / zoom, width: 390 / zoom, height: 844 / zoom)
        XCTAssertLessThanOrEqual(scene.people.filter { window.contains(scene.point($0.x, $0.y)) }.count, 120)
        XCTAssertLessThanOrEqual(scene.props.filter { $0.art.name.hasPrefix("car.") && window.contains(scene.point($0.x, $0.y)) }.count, 60)
        XCTAssertEqual(CityMapCrowdLimit.thin(Array(0..<20), cell: 6, most: 3) { _ in (x: 1, y: 1) }.count, 3)
    }

    func testYourHomeSaysItsCarsAsOnTheOlderCard() {
        XCTAssertEqual(CityCardWords.homeLine(cars: 4, outside: 2), "Your home, 4 cars, 2 parked outside")
        XCTAssertEqual(CityCardWords.homeLine(cars: 1, outside: 0), "Your home, 1 car")
        XCTAssertEqual(CityCardWords.homeLine(cars: 0, outside: 0), "Your home")
    }

    func testTheFactsOfACardAreOneLine() {
        let facts = [CityCardFact(value: "260 m2", words: "floor space"), CityCardFact(value: "17k", words: "rent a month", verdict: "cheap")]
        XCTAssertEqual(CityCardWords.factLine(facts), "260 m2 floor space \u{00B7} 17k rent a month, cheap")
    }

    func testAPlannedRoadRunsPastThePlaceTheCityNeeds() {
        let roads = [0, 100, 200, 300, 900].map { (x: Int) -> CityMapRoad in
            CityMapRoad(from: CGPoint(x: x, y: 0), bend: CGPoint(x: x, y: 5), to: CGPoint(x: x, y: 10), main: true, bridge: false)
        }
        XCTAssertEqual(CityMapScene.roadsBy([CGPoint(x: 90, y: 5)], roads: roads) { $0 }.map(\.bend.x), [100, 0, 200])
        XCTAssertTrue(CityMapScene.roadsBy([], roads: roads) { $0 }.isEmpty)
    }

    func testMyPlacesListsEverythingThePropertyListHad() {
        let ref = AssetRef(kind: .building, id: 1)
        let other = AssetRef(kind: .building, id: 2)
        func thing(_ ref: AssetRef, _ status: PropertyThingStatus, rent: Double = 0) -> PropertyThing {
            PropertyThing(ref: ref, projectID: nil, kind: nil, status: status, district: "Centre", value: 100, monthlyRent: rent,
                          unitsLet: 0, units: 1, floors: 1, sizeM2: 50, frozen: false)
        }
        var summary = BuildRootSummary()
        summary.cities = [PropertyCityView(id: "here", name: "Here", things: [thing(ref, .livedIn)]),
                          PropertyCityView(id: "there", name: "There", things: [thing(other, .rentedOut, rent: 40)])]
        XCTAssertEqual(summary.listed(.all, shown: [ref]).map(\.ref), [other])
        XCTAssertEqual(summary.listed(.buildings, shown: []).map(\.ref), [ref])
        XCTAssertEqual(summary.listed(.rentedOut, shown: []).map(\.ref), [other])
        XCTAssertEqual(summary.towns(summary.things, besides: "here"), ["build-building-2": "There"])
        XCTAssertEqual(summary.rent(other), 40)
        XCTAssertNil(summary.rent(ref))
    }

    func testAPlacePageLinkStaysWhereNoButtonOpensIt() {
        XCTAssertTrue(CityCardWords.needsSeeRow(kind: .free, listed: true, mine: false))
        XCTAssertTrue(CityCardWords.needsSeeRow(kind: .theirs, listed: true, mine: false))
        XCTAssertFalse(CityCardWords.needsSeeRow(kind: .rentedOut, listed: true, mine: true))
        XCTAssertTrue(CityCardWords.needsSeeRow(kind: .home, listed: false, mine: true))
        XCTAssertFalse(CityCardWords.needsSeeRow(kind: .business, listed: false, mine: true))
    }

    func testTheRentListSaysHowManyFit() {
        XCTAssertEqual(StayWords.fitting(count: 5, fitting: 2), "2 fit you.")
        XCTAssertEqual(StayWords.fitting(count: 5, fitting: 0), "None fits you yet.")
        XCTAssertEqual(StayWords.fitting(count: 1, fitting: 1), "It fits you.")
    }
}
