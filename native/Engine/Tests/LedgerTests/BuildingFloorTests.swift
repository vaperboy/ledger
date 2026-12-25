import XCTest
import GameCore
import Businesses
import Property
@testable import Simulation

final class BuildingFloorTests: XCTestCase {
    func testRulesMatchTheServer() {
        XCTAssertEqual(FloorRules.share(floorM2: 401, floors: 2, level: 0), 201)
        XCTAssertEqual(FloorRules.share(floorM2: 401, floors: 2, level: 1), 200)
        XCTAssertEqual(FloorRules.fairRent(baseRent: 10_000, m2: 200, totalM2: 400, level: 0, floors: 2), 6000)
        XCTAssertEqual(FloorRules.fairRent(baseRent: 10_000, m2: 200, totalM2: 400, level: 1, floors: 2), 4500)
        XCTAssertEqual(FloorRules.rentRange(fair: 1000), 500...1500)
        XCTAssertEqual(FloorRules.rebuildCost(basePrice: 1_000_000, floors: 2, to: 6), 50_000 + 1_500_000 * 106 / 100)
        XCTAssertEqual(FloorRules.rebuildCost(basePrice: 1_000_000, floors: 3, to: 3), 0)
        XCTAssertEqual(FloorRules.occupancyTarget(rent: 900, fair: 1000), 0.95)
        XCTAssertEqual(FloorRules.occupancyTarget(rent: 1500, fair: 1000), 0, accuracy: 0.001)
        XCTAssertEqual(FloorUse.standard(level: 0, floors: 4), .shop)
        XCTAssertEqual(FloorUse.standard(level: 1, floors: 4), .office)
        XCTAssertEqual(FloorUse.standard(level: 3, floors: 4), .flat)
    }

    private func owned() throws -> (engine: GameEngine, company: Int, place: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        e.settleCity()
        let company = try XCTUnwrap(e.state.company(id))
        let read = try XCTUnwrap(e.cityMap(cityID: company.cityID))
        let shop = try XCTUnwrap(read.places.filter { CityPlaceNeed(trade: "cafe", cityID: read.cityID, countryCode: read.countryCode).keeps($0) }.min { $0.price < $1.price })
        e.update { s, _, _ in s.cash = 2_000_000_000 }
        let result = e.takeCityPlace(placeID: shop.id, companyID: id, cityID: company.cityID, countryCode: company.countryCode, amount: shop.price, buy: true, keepOtherPlaces: true)
        _ = try XCTUnwrap(result.ref, "\(result)")
        return (e, id, shop.id)
    }

    func testFloorsAreLetOneByOneAndPayTheOwner() throws {
        var game = try owned()
        let read = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        XCTAssertFalse(read.units.isEmpty)
        let top = try XCTUnwrap(read.units.last)
        XCTAssertThrowsError(try game.engine.letFloorToTown(placeID: game.place, level: top.level, rent: Double(top.fairRent * 3)).get())
        try game.engine.letFloorToTown(placeID: game.place, level: top.level, rent: Double(top.fairRent)).get()
        game.engine.update { s, d, _ in
            for _ in 0..<6 { BuildingFloorWeek.weekly(&s, data: d) }
            let cash = s.cash
            BuildingFloorWeek.monthly(&s)
            XCTAssertEqual(s.cash - cash, Double(top.fairRent) * 0.95, accuracy: 2)
        }
        XCTAssertTrue(game.engine.state.floorsHeld(try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).ref))
        try game.engine.clearFloor(placeID: game.place, level: top.level).get()
        XCTAssertNil(game.engine.buildingFloors(placeID: game.place)?.units.last?.holder)
    }

    func testTownTenantsGetEightWeeksBeforeRebuilding() throws {
        var game = try owned()
        let read = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        let top = try XCTUnwrap(read.units.last)
        guard let option = read.rebuild.first else { return }
        try game.engine.letFloorToTown(placeID: game.place, level: top.level, rent: Double(top.fairRent)).get()
        let cash = game.engine.state.cash
        XCTAssertEqual(try game.engine.rebuildBigger(placeID: game.place, floors: option.floors).get(), .noticed(tenants: 1, weeks: 8))
        XCTAssertEqual(game.engine.state.cash, cash)
        game.engine.update { s, d, _ in
            s.week += FloorRules.noticeWeeks
            BuildingFloorWeek.weekly(&s, data: d)
        }
        XCTAssertNil(game.engine.buildingFloors(placeID: game.place)?.units.last?.holder)
    }

    func testDividingChargesOnceAndHalvesTheFloor() throws {
        var game = try owned()
        let before = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        let cash = game.engine.state.cash
        try game.engine.divideFloor(placeID: game.place, level: 0, divided: true).get()
        try game.engine.divideFloor(placeID: game.place, level: 0, divided: true).get()
        XCTAssertEqual(game.engine.state.cash, cash - Double(before.divideFee), accuracy: 1)
        let after = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        XCTAssertEqual(after.units.filter { $0.level == 0 }.count, 2)
        XCTAssertEqual(after.units[0].squareMetres, before.units[0].squareMetres / 2)
        XCTAssertGreaterThan(after.units[0].fairRent * 2, before.units[0].fairRent)
    }

    func testRebuildingTakesWeeksAndAddsFloorsUpToTheLimit() throws {
        var game = try owned()
        let read = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        XCTAssertThrowsError(try game.engine.rebuildBigger(placeID: game.place, floors: 99).get())
        guard let option = read.rebuild.first else { return }
        let cash = game.engine.state.cash
        XCTAssertEqual(try game.engine.rebuildBigger(placeID: game.place, floors: option.floors).get(), .started(weeks: 20 + 5 * option.floors))
        XCTAssertEqual(game.engine.state.cash, cash - Double(option.cost), accuracy: 1)
        XCTAssertThrowsError(try game.engine.rebuildBigger(placeID: game.place, floors: option.floors).get())
        game.engine.update { s, d, _ in
            s.week += FloorRules.buildWeeks(floors: option.floors)
            BuildingFloorWeek.weekly(&s, data: d)
        }
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, option.floors)
    }

    private func started() throws -> (engine: GameEngine, place: String, floors: Int, weeks: Int) {
        var game = try owned()
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.rebuild.first)
        XCTAssertEqual(try game.engine.rebuildBigger(placeID: game.place, floors: option.floors).get(), .started(weeks: option.weeks))
        return (game.engine, game.place, option.floors, option.weeks)
    }

    func testAnOfflineRebuildFinishesInItsReadyWeekThroughTheDayLoop() throws {
        var game = try started()
        let ready = game.engine.state.week + game.weeks
        var days = 0
        while game.engine.buildingFloors(placeID: game.place)?.floors != game.floors, days < (game.weeks + 2) * 7 {
            game.engine.update { s, _, _ in s.cash = 2_000_000_000 }
            _ = game.engine.nextDay()
            days += 1
        }
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, game.floors)
        XCTAssertEqual(game.engine.state.week, ready)
    }

    func testAnOnlineRebuildFinishesWhenTheServerSettlementArrives() throws {
        var game = try started()
        game.engine.bookOnlineSettlements([OnlineSettlement(id: "rebuilt-1", amount: 0, currency: "NOK", kind: "city_rebuilt", label: "Ready",
                                                            meta: .object(["place": .string(game.place), "floors": .number(Double(game.floors))]))])
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, game.floors)
    }
}
