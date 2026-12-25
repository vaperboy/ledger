import XCTest
import GameCore
import Businesses
import Countries
import Property
@testable import Simulation

final class CityZoneMoveTests: XCTestCase {
    private func wronglyPlaced() throws -> (engine: GameEngine, ref: AssetRef, place: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        let read = try XCTUnwrap(e.cityMap(cityID: try XCTUnwrap(e.state.company(id)).cityID))
        let wrong = try XCTUnwrap(read.places.first { $0.status == .free && !$0.role.heldByState && $0.refusal(trade: "cafe") != nil })
        e.update { s, _, _ in s.setBuildingDetail(record.ref, BuildingDetail.cityPlace, .string(wrong.id)) }
        return (e, record.ref, wrong.id)
    }

    func testACompanyInAWrongZoneGetsExactlyOneFreeMove() throws {
        var game = try wronglyPlaced()
        let move = try XCTUnwrap(game.engine.cityZoneMove(of: game.ref))
        XCTAssertEqual(move.from, game.place)
        XCTAssertFalse(move.reason.isEmpty)
        let target = try XCTUnwrap(move.suggested)
        let cash = game.engine.state.cash
        XCTAssertFalse(game.engine.moveOutOfWrongZone(game.ref, to: game.place))
        XCTAssertTrue(game.engine.moveOutOfWrongZone(game.ref, to: target))
        XCTAssertEqual(game.engine.state.cityPlaceID(of: game.ref), target)
        XCTAssertEqual(game.engine.state.cash, cash)
        XCTAssertNil(game.engine.cityZoneMove(of: game.ref))
        game.engine.update { s, _, _ in s.setBuildingDetail(game.ref, BuildingDetail.cityPlace, .string(game.place)) }
        XCTAssertNil(game.engine.cityZoneMove(of: game.ref))
        XCTAssertFalse(game.engine.moveOutOfWrongZone(game.ref, to: target))
    }

    func testACompanyThatStandsRightHasNoMove() throws {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let record = try XCTUnwrap(e.state.premisesRecord(ofBusiness: id))
        XCTAssertNil(e.cityZoneMove(of: record.ref))
    }

    func testTheGrowthReadCountsFreePlotsAndStreetsToCome() throws {
        var e = try BuildTestSupport.engine()
        e.settleCity()
        let read = try XCTUnwrap(e.cityMap(cityID: BuildTestSupport.cityID(e)))
        let growth = read.growth
        XCTAssertEqual(growth.zones.count, read.areas.count)
        XCTAssertGreaterThan(growth.streetsToCome, 0)
        XCTAssertFalse(growth.borderReached)
        XCTAssertGreaterThan(growth.percentTaken, 30)
        XCTAssertLessThan(growth.percentTaken, 60)
        XCTAssertTrue(growth.zones.allSatisfy { $0.freePlots > 0 && $0.freeToRent > 0 })
        let json = #"{"country":"NO","next":{"city":"bergen","opensAt":100},"cities":[{"city":"oslo","open":true,"occupancy":86},{"city":"bergen","open":false,"occupancy":null}]}"#
        let country = try JSONDecoder().decode(CityCountryRead.self, from: Data(json.utf8))
        XCTAssertEqual(country.next?.city, "bergen")
        XCTAssertEqual(country.cities.first?.occupancy, 86)
    }
}
