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
        XCTAssertTrue(rent.hasPrefix("Rent ") && !rent.hasSuffix(" a month"), rent)
    }

    func testAFreePlaceSaysWhoOwnsItAndHowToGetIt() throws {
        let found = try places().places
        let shop = try XCTUnwrap(found.first { $0.place.floorM2 > 0 && $0.place.kind != .house })
        XCTAssertEqual(CityMapText.state(shop), "Empty. The city rents it out.")
        if let house = found.first(where: { $0.place.kind == .house && $0.place.residents() > 1 }) {
            XCTAssertEqual(CityMapText.state(house), CityPlaceWords.freeState(.house, floorM2: house.place.floorM2, residents: house.place.residents()))
        }
    }

    func testTheLineUnderTheCitySaysWhatTheChosenViewShows() {
        var choice = CityMapChoice()
        XCTAssertEqual(CityMapText.line(choice, mine: 3, seen: nil, best: nil), "Three places are yours.")
        XCTAssertEqual(CityMapText.line(choice, mine: 1, seen: CityMapSeen(close: false, shown: 40), best: nil), "One place is yours.")
        XCTAssertEqual(CityMapText.line(choice, mine: 3, seen: CityMapSeen(close: true, shown: 6), best: nil), "6 free places here.")
        choice.pick(.rent)
        XCTAssertEqual(CityMapText.line(choice, mine: 3, seen: CityMapSeen(close: false, shown: 25), best: nil), "25 to rent here.")
        choice.pick(.customers)
        XCTAssertEqual(CityMapText.line(choice, mine: 3, seen: nil, best: "Centre"), "Busiest in Centre.")
        XCTAssertEqual(CityMapText.dayLine("Sun 25 Oct", "Three places are yours."), "Sun 25 Oct. Three places are yours.")
        XCTAssertEqual(CityMapText.vans(0, week: 0), "No vans out now. Vans drive when a supplier delivers to you.")
        XCTAssertEqual(CityMapText.vans(1, week: 3), "3 deliveries this game week, 1 on the road now")
        XCTAssertEqual(CityMapText.vans(0, week: 1), "No vans out now. 1 delivery this game week")
    }

    func testEveryColourLayerHasThreeWordsAndASpokenSentence() {
        for layer in CityLayer.allCases {
            XCTAssertEqual(CityMapText.key(layer).map(\.look), [.bad, .middle, .good])
            XCTAssertFalse(CityMapText.legend(layer).isEmpty)
        }
    }

    func testBadIsNeverAFirstAidKitAndTrafficIsNotATruck() throws {
        XCTAssertNotEqual(CityMapText.icon(.traffic), .truck)
        XCTAssertEqual(CityMapText.icon(.customers), .team)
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
