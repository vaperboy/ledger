import XCTest
import GameCore
import Businesses
import Countries
import Property
@testable import Simulation

final class CityFootfallTests: XCTestCase {
    private func cafe(settled: Bool = true) throws -> (engine: GameEngine, company: Int, city: String) {
        var e = try BuildTestSupport.engine()
        let id = ScenarioTests.start(&e, "cafe")
        if settled { e.settleCity() }
        return (e, id, try XCTUnwrap(e.state.company(id)).cityID)
    }

    private func refreshed(_ engine: GameEngine) -> GameEngine {
        var out = engine
        out.update { s, d, _ in s.refreshCityFootfall(companies: Array(s.companies.indices), data: d, engine: engine) }
        return out
    }

    private func demand(_ e: GameEngine, _ id: Int) throws -> DemandResult {
        let company = try XCTUnwrap(e.state.company(id))
        let trade = try XCTUnwrap(e.data.catalog[company.type])
        return DemandModel.compute(company, trade, World(state: e.state, data: e.data))
    }

    private func inputs(residents: Int, workers: Int, neighbours: [String]) -> CityCustomerInputs {
        CityCustomerInputs(placeID: "here", residents: residents, workers: workers,
                           neighbours: neighbours.enumerated().map { CityNeighbour(placeID: "n\($0.offset)", trade: $0.element, mine: false, priceLevel: nil) },
                           transportStops: [], hourlyPassing: [10, 20, 30])
    }

    private func factor(_ inputs: CityCustomerInputs) -> Double {
        CityFootfall.factor(inputs, trade: "cafe", price: 1, people: 100, passing: 60)
    }

    func testHomesAndOfficesNearbyRaiseCustomersAndTheSameTradeSplitsThem() {
        let quiet = factor(inputs(residents: 20, workers: 20, neighbours: []))
        let busyHomes = factor(inputs(residents: 200, workers: 20, neighbours: []))
        let busyOffices = factor(inputs(residents: 20, workers: 200, neighbours: []))
        XCTAssertGreaterThan(busyHomes, quiet)
        XCTAssertGreaterThan(busyOffices, quiet)
        let alone = factor(inputs(residents: 100, workers: 0, neighbours: []))
        let one = factor(inputs(residents: 100, workers: 0, neighbours: ["cafe"]))
        let three = factor(inputs(residents: 100, workers: 0, neighbours: ["cafe", "cafe", "cafe"]))
        let others = factor(inputs(residents: 100, workers: 0, neighbours: ["salon"]))
        XCTAssertLessThan(one, alone)
        XCTAssertLessThan(three, one)
        XCTAssertGreaterThan(others, alone)
    }

    func testTheSameTradeInTwoPlacesGetsDifferentCustomers() throws {
        let game = try cafe()
        let read = try XCTUnwrap(game.engine.cityMap(cityID: game.city))
        let town = CityFootfall.town(read)
        let map = read.neighbourhood()
        let found = read.places.filter { $0.place.role == .ready }.prefix(60).compactMap { read.customerInputs(for: $0.id, in: map) }
            .map { CityFootfall.factor($0, trade: "cafe", price: 1, people: town.people, passing: town.passing) }
        XCTAssertGreaterThan(Set(found.map { Int($0 * 100) }).count, 3)
    }

    func testAPlaceOnTheMapReplacesTheOldLocationFactor() throws {
        let game = try cafe()
        let after = refreshed(game.engine)
        let company = try XCTUnwrap(after.state.company(game.company))
        let foot = company.value(CompanyKey.cityFootfall)
        XCTAssertFalse(foot.isNull)
        XCTAssertEqual(after.state.cityNeighbours("NO.\(game.city)"), [:])
        let old = try demand(game.engine, game.company), new = try demand(after, game.company)
        let location = game.engine.state.premises(of: company).location ?? 1
        XCTAssertEqual(new.potential / old.potential, foot.double / (location == 0 ? 1 : location), accuracy: 0.001)
        XCTAssertNotNil(new.part("place on the map"))
    }

    func testTheSameTradeNextDoorTakesCustomers() throws {
        let game = try cafe()
        let alone = refreshed(game.engine)
        let company = try XCTUnwrap(alone.state.company(game.company))
        let record = try XCTUnwrap(alone.state.premisesRecord(ofBusiness: game.company))
        let place = try XCTUnwrap(alone.state.cityPlaceID(of: record.ref))
        let read = try XCTUnwrap(alone.cityMap(cityID: game.city))
        let map = read.neighbourhood()
        let near = read.places.filter { map.walkable(place, $0.id) && $0.status != .mine }.prefix(3)
        XCTAssertFalse(near.isEmpty)
        var crowded = alone
        let key = "\(company.countryCode).\(company.cityID)"
        crowded.rememberCityNeighbours(key, holders: near.map { CityHolder(placeID: $0.id, name: "Other", mine: false, tenure: .lease, trade: "cafe") })
        let after = try XCTUnwrap(refreshed(crowded).state.company(game.company))
        XCTAssertLessThan(after.value(CompanyKey.cityFootfall).double, company.value(CompanyKey.cityFootfall).double)
    }

    func testAnOldSaveWithoutPlacesGivesTheSameNumbers() throws {
        let game = try cafe(settled: false)
        let after = refreshed(game.engine)
        XCTAssertEqual(after.state, game.engine.state)
        XCTAssertNil(try demand(after, game.company).part("place on the map"))
        XCTAssertEqual(try demand(after, game.company), try demand(game.engine, game.company))
    }


    private func stored(_ e: GameEngine, _ id: Int) throws -> Double {
        try XCTUnwrap(e.state.company(id)).value(CompanyKey.cityFootfall).double
    }

    private func nearby(_ e: GameEngine, _ id: Int, trade: String) throws -> [CityHolder] {
        let here = try XCTUnwrap(e.companySite(id)?.placeID)
        let circle = try XCTUnwrap(e.walkingCircle(placeID: here, trade: "cafe"))
        return circle.placeIDs.prefix(6).map { CityHolder(placeID: $0, name: "Other", mine: false, tenure: .lease, trade: trade) }
    }

    func testAnotherPlayersCafeNextDoorLowersCustomersAndAFittingNeighbourRaisesThem() throws {
        let game = try cafe()
        let alone = refreshed(game.engine)
        let key = try XCTUnwrap(alone.state.company(game.company)).countryCode + "." + game.city
        var crowded = alone
        crowded.rememberCityNeighbours(key, holders: try nearby(alone, game.company, trade: "cafe"))
        XCTAssertLessThan(try stored(crowded, game.company), try stored(alone, game.company))
        var fitting = alone
        fitting.rememberCityNeighbours(key, holders: try nearby(alone, game.company, trade: "bakery"))
        XCTAssertGreaterThan(try stored(fitting, game.company), try stored(alone, game.company))
    }

    func testAPlaceInABlockOpenedAfterTheTownWasReadStillGetsItsFootfall() throws {
        let game = try cafe()
        var e = refreshed(game.engine)
        let company = try XCTUnwrap(e.state.company(game.company))
        let profile = try XCTUnwrap(e.cityProfile(cityID: game.city, countryCode: company.countryCode))
        let first = CityLayout.initialBlocks(profile, .centre) + 3
        let far = try XCTUnwrap(CityLayout.places(profile, .centre, blocks: first..<(first + 1)).first { $0.role == .firm || $0.role == .ready })
        let ref = try XCTUnwrap(e.state.premisesRecord(ofBusiness: game.company)?.ref)
        e.update { s, _, _ in
            s.setBuildingDetail(ref, BuildingDetail.centre, .string(far.id))
            if let i = s.companyIndex(game.company) { s.companies[i].set(CompanyKey.cityFootfall, JSONValue.null) }
        }
        XCTAssertGreaterThan(try stored(refreshed(e), game.company), 0)
    }
}

final class CityTownWarmTests: XCTestCase {
    func testWarmingATownLeavesTheGameAsItWas() throws {
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Warm", seed: 11)
        let before = engine.state
        engine.warmCityTown(countryCode: engine.state.homeCountryCode, cityID: engine.state.player.cityID)
        XCTAssertEqual(engine.state, before)
    }
}
