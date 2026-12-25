import XCTest
import CoreGraphics
import GameCore
import Property
import Simulation
@testable import Ledger

@MainActor
final class CityMapDetailTests: XCTestCase {
    func testWholeCityAreaAndStreetShowMoreAsYouComeCloser() {
        XCTAssertEqual(CityMapDetail.of(zoom: 0.1), .city)
        XCTAssertEqual(CityMapDetail.of(zoom: 0.7), .area)
        XCTAssertEqual(CityMapDetail.of(zoom: 1.2), .street)
        XCTAssertNil(CityMapDetail.pinRank(zoom: 0.2))
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 0.6), 0)
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 1.0), 1)
        XCTAssertEqual(CityMapDetail.pinRank(zoom: 2.0), 2)
    }

    func testCrowdedPriceTagsThinOutAndOwnPlacesAlwaysShow() {
        let crowd = (0..<50).map { CityMapPin(at: CGPoint(x: Double($0), y: 0), text: "1M", kind: .plot, rank: 2) }
        let mine = CityMapPin(at: .zero, text: "", kind: .home, rank: 2)
        let ranked = CityMapPin.ranked(crowd + [mine])
        XCTAssertEqual(ranked.filter { $0.rank == 0 && $0.kind == .plot }.count, 1)
        XCTAssertEqual(ranked.last?.rank, 0)
    }

    func testHeatIsGatheredIntoCellsWithTheirAverage() {
        let cells = CityMapHeat.cells([(at: CGPoint(x: 1, y: 1), value: 0.2), (at: CGPoint(x: 3, y: 1), value: 0.6), (at: CGPoint(x: 900, y: 900), value: 1)])
        XCTAssertEqual(cells.count, 2)
        XCTAssertEqual(cells.map(\.value).min() ?? 0, 0.4, accuracy: 0.0001)
    }

    func testTheMapIsDrawnInDaylightAtNightAndInWinter() {
        for (hour, month) in [(23, 1), (3, 12), (20, 2), (12, 7)] {
            XCTAssertEqual(CityMapLight.at(hour: hour, month: month), CityMapLight(), "hour \(hour) month \(month)")
        }
        XCTAssertFalse(CityMapLight().evening)
        XCTAssertFalse(CityMapLight().winter)
    }

    func testLongPriceTagsNeverLieOnEachOther() {
        let row = (0..<12).map { CityMapPin(at: CGPoint(x: Double($0) * 40, y: Double($0 % 3) * 12), text: "Buy 484.8k kr a month", kind: .plot, rank: 2) }
        let ranked = CityMapPin.ranked(row)
        for (level, zoom) in CityMapPin.lowestZoom.enumerated() {
            let shown = ranked.filter { $0.rank <= level }.map { $0.box(unit: 1 / zoom) }
            for (i, box) in shown.enumerated() {
                XCTAssertFalse(shown.dropFirst(i + 1).contains { $0.intersects(box) }, "rank \(level)")
            }
        }
    }

    func testLayerTagsGiveWayToEachOtherAndToYourPin() {
        let mine = CityMapPin(at: .zero, text: "", kind: .business, rank: 0)
        let tags = [CityMapTag(at: CGPoint(x: 0, y: 20), text: "Home -19%", tone: .bad),
                    CityMapTag(at: CGPoint(x: 900, y: 0), text: "Home -8%", tone: .bad),
                    CityMapTag(at: CGPoint(x: 905, y: 0), text: "Home -6%", tone: .bad)]
        XCTAssertEqual(CityMapPin.clear(tags, around: [mine]).map(\.text), ["Home -8%"])
    }

    func testAColourLayerStaysAFewSoftZonesWithAFewMarks() {
        XCTAssertFalse(CityMapHeat.shows(0.5))
        XCTAssertTrue(CityMapHeat.shows(0))
        XCTAssertTrue(CityMapHeat.shows(1))
        XCTAssertLessThan(CityMapPainter.washRadius, 100)
        var cells: [CityMapHeat] = []
        for x in 0..<8 { for y in 0..<15 { cells.append(CityMapHeat(at: CGPoint(x: Double(x) * 110, y: Double(y) * 55), value: 1)) } }
        XCTAssertLessThanOrEqual(CityMapHeat.marks(cells).count, 9)
        XCTAssertTrue(CityMapHeat.marks([CityMapHeat(at: .zero, value: 0.5)]).isEmpty)
    }

    func testAStreetNameIsDrawnIntoEveryTileItReaches() {
        let tile = CGRect(x: 0, y: 0, width: 256, height: 256)
        XCTAssertTrue(CityMapPainter.nameReach(tile).contains(CGPoint(x: 400, y: 100)))
    }

    func testPriceTagsSayBuyOrAMonthInPlainWords() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        let city = try XCTUnwrap(engine.cityMap())
        let plot = try XCTUnwrap(city.places.first { $0.status == .free && $0.place.floorM2 == 0 })
        let shop = try XCTUnwrap(city.places.first { $0.status == .free && $0.place.floorM2 > 0 && $0.place.kind != .house })
        XCTAssertTrue(CityMapText.tag(plot, currency: engine.homeCurrency).hasPrefix("Buy "))
        XCTAssertTrue(CityMapText.tag(shop, currency: engine.homeCurrency).hasSuffix(" a month"))
        XCTAssertEqual(CityMapText.state(shop), "Empty. The city rents it out.")
        XCTAssertEqual(CityMapText.state(plot), "Free plot")
        XCTAssertTrue(CityPlaceWords.heading(shop).contains(" to rent, "))
        XCTAssertTrue(CityPlaceWords.heading(plot).hasPrefix("Empty plot, "))
    }

    func testAPlaceOfYoursSaysWhatYouPay() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        let city = try XCTUnwrap(engine.cityMap())
        var shop = try XCTUnwrap(city.places.first { $0.place.floorM2 > 0 })
        shop.status = .mine
        shop.holder = CityHolder(placeID: shop.id, name: "Tester", mine: true, tenure: .lease)
        XCTAssertEqual(CityMapText.state(shop), "You rent this")
        XCTAssertTrue(CityMapText.figure(shop, currency: engine.homeCurrency, paid: 500).hasSuffix(" a month"))
        shop.holder?.tenure = .own
        XCTAssertEqual(CityMapText.state(shop), "You own this")
        XCTAssertEqual(CityMapText.figure(shop, currency: engine.homeCurrency, paid: 500), "Yours")
    }

    func testIdenticalFreePlacesShareOneRow() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Tester", seed: 4242)
        let city = try XCTUnwrap(engine.cityMap())
        let office = try XCTUnwrap(city.places.first { $0.status == .free && $0.place.floorM2 > 0 })
        var twin = office
        twin.place.id += ".twin"
        var dearer = twin
        dearer.place.id += ".dearer"
        dearer.monthlyRent += 1
        dearer.price += 1
        XCTAssertEqual(CityPlaceList.grouped([office, twin, dearer]).map(\.count), [2, 1])
    }

    private func source(_ path: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features/Build")
        return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    func testClosingACardReturnsToTheListAndTheFilterCanBeCleared() throws {
        let map = try source("CityMapView.swift")
        for part in ["cameFromList = true", "dismissed: { dismissed() }", ".scrollPosition(id: $position", "city-filter-clear", "store.mapShown = !listed"] {
            XCTAssertTrue(map.contains(part), part)
        }
    }

    func testATapOnTheMapNeverJumpsIntoAnApp() throws {
        let map = try source("CityMapView.swift")
        XCTAssertFalse(map.contains("store.openApp(.airStay"))
        XCTAssertTrue(try source("CityPlacePanel.swift").contains("Open in AirStay"))
    }

    func testTheBuyLandHeaderStaysPut() throws {
        let page = try source("BuyLandScreen.swift")
        let scroll = try XCTUnwrap(page.range(of: ".scrollIndicators(.hidden)"))
        XCTAssertTrue(page[scroll.upperBound...].contains(".overlay(alignment: .top) { header("))
    }

    func testTheCityPanelHasOneMainButtonAndNoPopupList() throws {
        let tab = try source("BuildTabView.swift")
        XCTAssertFalse(tab.contains("Rented out by the city"))
        XCTAssertEqual(tab.components(separatedBy: ".buttonStyle(BuildButtonStyle())").count - 1, 1)
        XCTAssertFalse(try source("CityMapView.swift").contains("city-more"))
        XCTAssertFalse(try source("LandmarkPages.swift").contains("Button(\"Landmarks\")"))
    }

    func testTheMainButtonOfAPlaceShowsWithoutDragging() throws {
        let map = try source("CityMapView.swift")
        XCTAssertTrue(map.contains("low ? Self.peek : most"))
        let panel = try source("CityPlacePanel.swift")
        XCTAssertFalse(panel.contains("Rent this place"))
        XCTAssertTrue(panel.contains("See the place"))
    }
}
