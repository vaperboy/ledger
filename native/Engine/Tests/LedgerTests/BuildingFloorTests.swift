import XCTest
import Finance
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

    func testEmptyFloorsCostUpkeepOnceAFloorIsLet() throws {
        var game = try owned()
        let read = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        let top = try XCTUnwrap(read.units.last)
        game.engine.update { s, d, _ in XCTAssertEqual(BuildingFloorWeek.upkeep(s, placeID: game.place, data: d), 0) }
        try game.engine.letFloorToTown(placeID: game.place, level: top.level, rent: Double(top.fairRent)).get()
        let after = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place))
        let empty = after.units.filter { $0.holder == nil }
        XCTAssertEqual(empty.map(\.upkeep), empty.map { $0.fairRent * 8 / 100 })
        game.engine.update { s, d, _ in XCTAssertEqual(BuildingFloorWeek.upkeep(s, placeID: game.place, data: d), empty.reduce(0) { $0 + $1.upkeep }) }
    }

    func testAShopIsClosedThreeWeeksWhileItIsDivided() throws {
        var game = try owned()
        let top = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.units.first)
        try game.engine.divideFloor(placeID: game.place, level: 0, divided: true).get()
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.closedWeeks, 3)
        XCTAssertThrowsError(try game.engine.letFloorToTown(placeID: game.place, level: 0, rent: Double(top.fairRent / 2)).get())
        game.engine.update { s, d, _ in
            s.week += 3
            BuildingFloorWeek.weekly(&s, data: d)
        }
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.closedWeeks, 0)
    }

    func testAMoveTakesAWeekBeforeRentStarts() throws {
        var game = try owned()
        let top = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.units.last)
        try game.engine.moveCompanyToFloor(placeID: game.place, level: top.level, companyID: game.company).get()
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.units.last?.movingWeeks, 1)
        let company = game.company
        game.engine.update { s, _, _ in
            let rent = { (state: GameState) -> Double in state.company(company)?.activity.week["rent"] ?? 0 }
            let before = rent(s)
            BuildingFloorWeek.monthly(&s)
            XCTAssertEqual(rent(s), before)
            s.week += 1
            BuildingFloorWeek.monthly(&s)
            XCTAssertGreaterThan(rent(s), before)
        }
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

    func testASharedRebuildIsBuiltOnlyWhenTheGameReachesTheReadyWeek() throws {
        var game = try owned()
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.rebuild.first)
        let ready = game.engine.state.week + option.weeks
        let cash = game.engine.state.cash
        XCTAssertFalse(game.engine.followSharedRebuild(placeID: game.place, floors: option.floors, readyWeek: ready, cost: option.cost))
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.works?.readyWeek, ready)
        XCTAssertEqual(game.engine.state.cash, cash, accuracy: 0.01)
        XCTAssertFalse(game.engine.followSharedRebuild(placeID: game.place, floors: option.floors, readyWeek: ready, cost: option.cost))
        game.engine.update { s, d, _ in
            s.week = ready
            BuildingFloorWeek.weekly(&s, data: d)
        }
        XCTAssertTrue(game.engine.followSharedRebuild(placeID: game.place, floors: option.floors, readyWeek: ready, cost: option.cost))
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, option.floors)
    }

    func testASharedRebuildWhoseWeeksHavePassedIsBuiltAtOnce() throws {
        var game = try owned()
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.rebuild.first)
        XCTAssertTrue(game.engine.followSharedRebuild(placeID: game.place, floors: option.floors, readyWeek: game.engine.state.week, cost: option.cost))
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, option.floors)
        XCTAssertNil(game.engine.buildingFloors(placeID: game.place)?.works)
    }

    func testAnOldRebuiltMessageLeavesNewerWorksAlone() throws {
        var game = try owned()
        let floors = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).floors
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.rebuild.first)
        _ = try game.engine.rebuildBigger(placeID: game.place, floors: option.floors, charged: false).get()
        let note = OnlineSettlement(id: "rb-old", amount: 0, currency: "NOK", kind: "city_rebuilt", label: "Rebuilding finished",
                                    meta: .object(["place": .string(game.place), "floors": .number(Double(floors))]))
        _ = game.engine.bookOnlineSettlements([note])
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.works?.floors, option.floors)
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, floors)
    }

    func testARebuildIsRefusedBeforeTheCityIsAsked() throws {
        var game = try owned()
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.rebuild.first)
        XCTAssertNil(game.engine.rebuildRefusal(placeID: game.place, floors: option.floors))
        XCTAssertEqual(game.engine.rebuildRefusal(placeID: game.place, floors: 99), .tooTall)
        _ = try game.engine.rebuildBigger(placeID: game.place, floors: option.floors, charged: false).get()
        XCTAssertEqual(game.engine.rebuildRefusal(placeID: game.place, floors: option.floors), .worksUnderWay)
    }

    private func gap(_ e: GameEngine) -> Double { Ledger.gaps(e.state).first?.difference ?? 0 }

    private func neighbours() throws -> (engine: GameEngine, place: String, other: String) {
        var e = try BuildTestSupport.engine()
        let city = BuildTestSupport.cityID(e)
        let map = try XCTUnwrap(e.cityMap(cityID: city))
        let free = map.free().filter { $0.place.kind == .shopBuilding && $0.place.floorM2 > 0 }
        let pairs = free.flatMap { a in free.filter { b in a.place.area == b.place.area && a.place.block == b.place.block && b.place.lot == a.place.lot + 1 }.map { (a, $0) } }
        let pair = try XCTUnwrap(pairs.first)
        for place in [pair.0, pair.1] {
            _ = try XCTUnwrap(e.adoptCityDeed(CityDeed(placeID: place.id, countryCode: map.countryCode, cityID: city, tenure: .own, price: place.price)))
        }
        return (e, pair.0.id, pair.1.id)
    }

    func testJoiningTwoPlacesChargesTheFeeOnceAndSeparatingGivesBothBack() throws {
        var game = try neighbours()
        let start = gap(game.engine)
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.neighbours.first { $0.placeID == game.other })
        let alone = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).floorM2
        XCTAssertGreaterThan(option.fee, 1)
        game.engine.update { s, _, _ in Ledger.move(&s, Double(option.fee - 1) - s.cash, why: "Test cash") }
        XCTAssertThrowsError(try game.engine.joinPlaces(placeID: game.place, with: game.other).get()) { XCTAssertEqual($0 as? FloorRefusal, .notEnoughCash) }
        game.engine.update { s, _, _ in Ledger.move(&s, 1, why: "Test cash") }
        try game.engine.joinPlaces(placeID: game.place, with: game.other).get()
        XCTAssertEqual(game.engine.state.cash, 0, accuracy: 0.01)
        XCTAssertThrowsError(try game.engine.joinPlaces(placeID: game.place, with: game.other).get())
        XCTAssertEqual(game.engine.state.cash, 0, accuracy: 0.01)
        XCTAssertGreaterThan(try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).floorM2, alone)
        try game.engine.separatePlaces(placeID: game.place).get()
        XCTAssertNil(game.engine.buildingFloors(placeID: game.place)?.joined)
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floorM2, alone)
        XCTAssertNotNil(game.engine.buildingFloors(placeID: game.other))
        XCTAssertEqual(gap(game.engine), start, accuracy: 1)
    }

    func testTheJoinOfferShowsTheStreetSizeAndRentThatJoiningGives() throws {
        var game = try neighbours()
        let option = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.neighbours.first { $0.placeID == game.other })
        try game.engine.joinPlaces(placeID: game.place, with: game.other).get()
        let street = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).units.filter { $0.level == 0 }
        XCTAssertEqual(street.count, option.streetShops)
        XCTAssertEqual(street.reduce(0) { $0 + $1.squareMetres }, option.streetM2)
        XCTAssertEqual(street.reduce(0) { $0 + $1.fairRent }, option.streetRent)
    }

    func testALetShopCanBeDividedOnlyAfterTheTownTenantHasHadNotice() throws {
        var game = try owned()
        let shop = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.units.first { $0.level == 0 })
        try game.engine.letFloorToTown(placeID: game.place, level: 0, rent: Double(shop.fairRent)).get()
        try game.engine.giveFloorNotice(placeID: game.place, level: 0).get()
        XCTAssertThrowsError(try game.engine.divideFloor(placeID: game.place, level: 0, divided: true, charged: false).get()) { XCTAssertEqual($0 as? FloorRefusal, .floorTaken) }
        game.engine.update { s, d, _ in
            s.week += FloorRules.noticeWeeks
            BuildingFloorWeek.weekly(&s, data: d)
        }
        XCTAssertNil(game.engine.buildingFloors(placeID: game.place)?.units.first { $0.level == 0 }?.holder)
        try game.engine.divideFloor(placeID: game.place, level: 0, divided: true, charged: false).get()
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.units.filter { $0.level == 0 }.count, 2)
    }

    func testWhoHoldsAFloorFollowsThePlayerTenantNoticeAndCompanyMoves() throws {
        var game = try owned()
        let top = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)?.units.last)
        let unit = { (e: GameEngine) in e.buildingFloors(placeID: game.place)?.units.last }
        XCTAssertThrowsError(try game.engine.giveFloorNotice(placeID: game.place, level: top.level).get())
        try game.engine.setFloorTenant(placeID: game.place, level: top.level, playerRent: 500).get()
        XCTAssertEqual(unit(game.engine)?.holder, .player(rent: 500))
        XCTAssertEqual(unit(game.engine)?.monthlyIncome, 500)
        XCTAssertThrowsError(try game.engine.clearFloor(placeID: game.place, level: top.level).get())
        XCTAssertThrowsError(try game.engine.moveCompanyToFloor(placeID: game.place, level: top.level, companyID: game.company).get()) { XCTAssertEqual($0 as? FloorRefusal, .floorTaken) }
        try game.engine.setFloorTenant(placeID: game.place, level: top.level, playerRent: nil).get()
        XCTAssertNil(unit(game.engine)?.holder)
        try game.engine.letFloorToTown(placeID: game.place, level: top.level, rent: Double(top.fairRent)).get()
        try game.engine.giveFloorNotice(placeID: game.place, level: top.level).get()
        XCTAssertEqual(unit(game.engine)?.noticeWeeks, FloorRules.noticeWeeks)
        try game.engine.clearFloor(placeID: game.place, level: top.level).get()
        let cash = game.engine.state.cash
        XCTAssertThrowsError(try game.engine.moveCompanyToFloor(placeID: game.place, level: top.level, companyID: 999_999).get())
        try game.engine.moveCompanyToFloor(placeID: game.place, level: top.level, companyID: game.company).get()
        let rent = Double(Int(unit(game.engine)?.fairRent ?? 0) * FloorRules.companyPercent / 100)
        XCTAssertEqual(unit(game.engine)?.holder, .company(id: game.company, rent: rent))
        XCTAssertEqual(game.engine.state.cash, cash, accuracy: 0.01)
    }

    func testAServerRebuildAddsTheFloorsAndTakesTheMoneyOnce() throws {
        var game = try owned()
        let floors = try XCTUnwrap(game.engine.buildingFloors(placeID: game.place)).floors + 1
        let cash = game.engine.state.cash
        let start = gap(game.engine)
        let note = OnlineSettlement(id: "rb1", amount: -1000, currency: "NOK", kind: "city_rebuilt", label: "Rebuilding finished",
                                    meta: .object(["place": .string(game.place), "floors": .number(Double(floors))]))
        _ = game.engine.bookOnlineSettlements([note])
        _ = game.engine.bookOnlineSettlements([note])
        XCTAssertEqual(game.engine.buildingFloors(placeID: game.place)?.floors, floors)
        XCTAssertEqual(game.engine.state.cash, cash - 1000, accuracy: 0.01)
        XCTAssertEqual(gap(game.engine), start, accuracy: 1)
    }
}
