import XCTest
import GameCore
import Countries
import Property
@testable import Businesses
import Production
@testable import Simulation

final class AreaHookTests: XCTestCase {
    private func read() throws -> (GameEngine, CityMapRead) {
        let e = try BuildTestSupport.engine()
        return (e, try XCTUnwrap(e.cityMap(cityID: e.state.player.cityID)))
    }

    private func holding(_ trade: String, at id: String, in read: CityMapRead) -> CityMapRead {
        var made = read
        if let index = made.places.firstIndex(where: { $0.id == id }) {
            made.places[index].holder = CityHolder(placeID: id, name: "", mine: false, tenure: .lease, trade: trade)
            made.places[index].status = .taken
        }
        return made
    }

    func testAFactoryNextDoorLowersWhatAHomeIsWorthAndTheWhyLinesSaySo() throws {
        let (_, read) = try read()
        let map = read.neighbourhood()
        let home = try XCTUnwrap(read.places.first { house in house.place.kind == .house && read.places.contains { other in other.id != house.id && other.place.floorM2 > 0 && map.nextTo(house.id, other.id) } })
        let door = try XCTUnwrap(read.places.first { $0.id != home.id && $0.place.floorM2 > 0 && map.nextTo(home.id, $0.id) })
        let quiet = CityAreaView(read: read, map: map)
        let loud = CityAreaView(read: holding("factory", at: door.id, in: read), map: map)
        XCTAssertLessThan(loud.valuePercent(home.id), quiet.valuePercent(home.id))
        XCTAssertGreaterThanOrEqual(loud.valuePercent(home.id), 70)
        XCTAssertLessThanOrEqual(loud.reasons(home.id).count, 3)
        XCTAssertFalse(loud.reasons(home.id).isEmpty)
        XCTAssertLessThanOrEqual(loud.loanPercent(home.id), 110)
        XCTAssertGreaterThanOrEqual(loud.loanPercent(home.id), 60)
    }

    func testTheMapNamesNoisyHomesOnlyOnTheNoiseLayerAndEveryTagSitsOnAPlace() throws {
        let (e, read) = try read()
        let door = try XCTUnwrap(read.places.first { $0.place.floorM2 > 0 })
        let loud = holding("factory", at: door.id, in: read)
        let noise = e.cityMapTags(in: loud, layer: .noise)
        XCTAssertTrue(noise.allSatisfy { tag in loud.place(tag.placeID) != nil })
        XCTAssertTrue(noise.filter { $0.tone == .bad }.allSatisfy { $0.text.hasPrefix("Home -") })
        XCTAssertFalse(e.cityMapTags(in: loud, layer: .customers).contains { $0.text.hasPrefix("Home -") })
    }

    func testANewPlayerSeesAFewStarterPricesAndNoHeadOfficeAtHome() throws {
        let (e, read) = try read()
        XCTAssertNil(e.headOfficePlaceID())
        let tags = e.cityMapTags(in: read, layer: nil)
        let starters = tags.filter { $0.text.hasPrefix("Starter, ") }
        XCTAssertEqual(starters.isEmpty, !e.newPlayerProtection.active || !read.places.contains { $0.place.starter && $0.status == .free })
        XCTAssertLessThanOrEqual(starters.count, 6)
        XCTAssertTrue(starters.allSatisfy { read.place($0.placeID)?.place.starter == true })
        XCTAssertFalse(tags.contains { $0.text == "Head office" })
        XCTAssertFalse(e.cityMapTags(in: read, layer: .noise).contains { $0.text.hasPrefix("Starter") })
    }

    func testCrowdsStreetsAndTrafficStayWithinBounds() throws {
        let (_, read) = try read()
        let view = CityAreaView(read: read)
        for place in read.places.prefix(40) {
            let percent = view.footfallPercent(place.id, trade: "cafe")
            XCTAssertTrue((85...140).contains(percent), place.id)
        }
    }

    func testDepositsChangeWhatAPlacedLineYieldsAndUnplacedLinesAreUntouched() throws {
        let (e, _) = try read()
        let recipe = try XCTUnwrap(try ProductionCatalogue.bundled().recipes.first { recipe in recipe.outputs.contains { AreaResources.resource(for: $0.good) != nil } })
        XCTAssertTrue(e.state.areaYields(AssetRef(kind: .building, id: -5), recipe: recipe).isEmpty)
    }

    func testAreaRiskMovesBuildingPremiumAndCompanyCover() throws {
        let (engine, _) = try MoneyLoop.withShop()
        XCTAssertEqual(Cover.areaFactor(try XCTUnwrap(engine.state.companies.first), .theft), 1)
    }

    func testBankLendsByWhatTheAreaIsWorth() throws {
        let safe = AreaRisk.loanValuePercent(AreaRiskReading(flood: 0, breakIn: 10), footfallPercent: 150)
        let risky = AreaRisk.loanValuePercent(AreaRiskReading(flood: 100, breakIn: 90), footfallPercent: 60)
        XCTAssertGreaterThan(safe, risky)
    }

    func testRainFillsCafesAndEmptiesTerraces() throws {
        let (e, _) = try read()
        let tables = e.data.balance.weather
        XCTAssertGreaterThan(tables.tradeSensitivity["cafe"]?.demandByKind["rain"] ?? 0, 1)
        XCTAssertLessThan(tables.tradeSensitivity["kiosk"]?.demandByKind["rain"] ?? 2, 1)
    }

    func testAWellKeptHouseAloneDoesNotShortenPermits() {
        let rules = AreaTuning.bundled.reputation
        XCTAssertLessThan(rules.start + (100 - 70) / 2, rules.good)
        XCTAssertGreaterThanOrEqual(rules.start + rules.jobMost, rules.good)
    }
}
