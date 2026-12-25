import XCTest
import GameCore
import Countries
import Property
import Simulation
@testable import Ledger

@MainActor
final class CityMapWordsTests: XCTestCase {
    private func places() throws -> (engine: GameEngine, places: [CityPlaceRead]) {
        let engine = try GameEngine.newGame(countryCode: "NO", playerName: "Tester", seed: 4242)
        return (engine, try XCTUnwrap(engine.cityMap()).places.filter { $0.status == .free && $0.offer == nil })
    }

    func testATagSaysBuyOrRent() throws {
        let found = try places()
        let plot = try XCTUnwrap(found.places.first { $0.place.floorM2 == 0 })
        let shop = try XCTUnwrap(found.places.first { $0.place.floorM2 > 0 && $0.place.kind != .house })
        XCTAssertTrue(CityMapText.tag(plot, currency: found.engine.homeCurrency).hasPrefix("Buy "))
        let rent = CityMapText.tag(shop, currency: found.engine.homeCurrency)
        XCTAssertTrue(rent.hasPrefix("Rent ") && rent.hasSuffix(" a month"), rent)
    }

    func testAFreePlaceSaysWhoOwnsItAndHowToGetIt() throws {
        let found = try places().places
        let shop = try XCTUnwrap(found.first { $0.place.floorM2 > 0 && $0.place.kind != .house })
        XCTAssertEqual(CityMapText.state(shop), "Empty. Rent it from the city")
        if let house = found.first(where: { $0.place.kind == .house && $0.place.residents() > 1 }) {
            XCTAssertEqual(CityMapText.state(house), "The city owns it. \(house.place.residents()) people rent here")
        }
    }

    func testTheLineUnderTheCitySaysWhatTheChosenViewShows() {
        var choice = CityMapChoice()
        XCTAssertEqual(CityMapText.line(choice, day: "Wed 4 Feb", vans: 0, traffic: false), "Wed 4 Feb")
        choice.pick(.traffic)
        XCTAssertEqual(CityMapText.line(choice, day: "Wed 4 Feb", vans: 0, traffic: false), "Wed 4 Feb")
        XCTAssertEqual(CityMapText.line(choice, day: "Wed 4 Feb", vans: 0, traffic: true), "Traffic now")
        choice.pick(.customers)
        XCTAssertEqual(CityMapText.line(choice, day: "Wed 4 Feb", vans: 3, traffic: true), "Who walks past, today")
        choice.pickVans()
        XCTAssertEqual(CityMapText.line(choice, day: "", vans: 0, traffic: true), "No vans out now. Vans drive when a supplier delivers to you.")
        XCTAssertEqual(CityMapText.line(choice, day: "", vans: 1, week: 3, traffic: true), "3 deliveries this game week, 1 on the road now")
        XCTAssertEqual(CityMapText.line(choice, day: "", vans: 0, week: 1, traffic: true), "No vans out now. 1 delivery this game week")
    }

    func testEveryColourLayerHasThreeWordsAndASpokenSentence() {
        for layer in CityLayer.allCases where layer != .traffic {
            XCTAssertEqual(CityMapText.key(layer).count, 3)
            XCTAssertNotNil(CityMapText.legend(layer))
        }
    }

    func testBadIsNeverAFirstAidKitAndTrafficIsNotATruck() throws {
        XCTAssertNotEqual(CityLayerRow.icon(.traffic), .truck)
        XCTAssertEqual(CityLayerRow.icon(.customers), .team)
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Ledger/Features")
        for file in ["Build/CityAreaCards.swift", "Build/CityPlacePanel.swift", "Build/FactoryScreen.swift", "Group/GroupBoards.swift", "Group/GroupGoals.swift"] {
            XCTAssertFalse(try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8).contains(".cross"), file)
        }
    }

    func testTrafficSaysWhyItIsEmpty() {
        XCTAssertEqual(RoadText.reason(.signedOut), "Sign in to see traffic.")
        XCTAssertEqual(RoadText.reason(.noAnswer), "Could not load traffic. Try again.")
    }

    func testTheCardOpensHighEnoughForItsMainButton() {
        XCTAssertGreaterThanOrEqual(CityBottomPanel.peek(screen: 844), 320)
        XCTAssertLessThanOrEqual(CityBottomPanel.peek(screen: 667), 300)
    }

    func testAFreePlaceThatFitsACompanyComesBeforeOneThatFitsNone() {
        XCTAssertLessThan(CityMapText.rank(.mine, suits: false), CityMapText.rank(.free, suits: true))
        XCTAssertLessThan(CityMapText.rank(.free, suits: true), CityMapText.rank(.free, suits: false))
        XCTAssertLessThan(CityMapText.rank(.free, suits: false), CityMapText.rank(.taken, suits: false))
    }

    func testTheCardHandleIsLargeEnoughToTap() {
        XCTAssertGreaterThanOrEqual(CityBottomPanel.handle, 44)
    }
}
