import XCTest
import GameCore
import Countries
import ComputerPlayers
@testable import Businesses
@testable import Simulation

final class RivalFeedTests: XCTestCase {
    private func engine(seed: Int = 11) throws -> (GameEngine, Int, String) {
        var e = try ScenarioTests.engine("UK", seed: seed)
        let id = ScenarioTests.start(&e, "cafe")
        var key = ""
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].openedWeek = s.week - 50
            key = Competitors.key(s.companies[i])
        }
        week(&e)
        return (e, id, key)
    }

    private func week(_ e: inout GameEngine) { e.update { s, d, _ in WorldWeek.competitors(&s, data: d) } }

    private func rival(_ e: GameEngine, _ id: Int, _ name: String, price: Int, rank: Int = 1, city: String? = nil, place: String = "") throws -> RealCompany {
        let co = try XCTUnwrap(e.state.company(id))
        let here = try XCTUnwrap(e.data.countries.city(co.cityID, preferring: co.countryCode)?.city.name)
        let trade = try XCTUnwrap(e.data.catalog[co.type]?.name)
        return RealCompany(name: name, owner: name + " owner", trade: trade, city: city ?? here, countryCode: co.countryCode, size: 1, id: name,
                           priceLevel: price, rank: rank, placeID: place)
    }

    private func pull(_ e: GameEngine, _ id: Int) throws -> Double {
        let co = try XCTUnwrap(e.state.company(id))
        let w = World(state: e.state, data: e.data)
        return Competition.rivalFactor(co, w) * CityShare.factor(co, w)
    }

    func testACheaperRivalNearbyTakesCustomers() throws {
        var (normal, id, key) = try engine()
        var cheap = normal
        normal.setSharedRivals([try rival(normal, id, "Bell Corner", price: 0)])
        cheap.setSharedRivals([try rival(cheap, id, "Bell Corner", price: -1)])
        XCTAssertEqual(Competitors.members(cheap.state, key: key).map(\.priceFactor), [1 - Competitors.priceLevelStep])
        XCTAssertLessThan(try pull(cheap, id), try pull(normal, id))
        week(&normal)
        week(&cheap)
        XCTAssertLessThan(try pull(cheap, id), try pull(normal, id))
    }

    func testARivalInAnotherCityDoesNotCount() throws {
        var (none, id, key) = try engine()
        var away = none
        none.setSharedRivals([])
        away.setSharedRivals([try rival(away, id, "Far Cafe", price: -1, city: "Somewhere Else")])
        XCTAssertTrue(Competitors.members(away.state, key: key).isEmpty)
        XCTAssertEqual(try pull(away, id), try pull(none, id), accuracy: 1e-9)
    }

    func testTheServerOrderPutsItsFirstRivalsFirst() throws {
        var (e, id, key) = try engine()
        e.setSharedRivals([try rival(e, id, "A Townsfolk", price: 0, rank: 2), try rival(e, id, "Z Friend", price: 1, rank: 1, place: "UK.london.1.0.0.0")])
        let members = Competitors.members(e.state, key: key)
        XCTAssertEqual(members.map(\.companyName), ["Z Friend", "A Townsfolk"])
        XCTAssertEqual(members.map(\.placeID), ["UK.london.1.0.0.0", ""])
    }

    func testTheDayReportNamesTheSameRivalsAsTheRivalPage() throws {
        var (e, id, _) = try engine()
        e.setSharedRivals([try rival(e, id, "Bell Corner", price: -1, place: "UK.london.1.0.0.0"), try rival(e, id, "Reid Rooms", price: 0, rank: 2)])
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(e.dayRivals().map(\.name), e.competitorRows(co).map(\.companyName))
        XCTAssertEqual(e.dayRivals().map(\.placeID), ["UK.london.1.0.0.0", ""])
        XCTAssertEqual(e.dayRivals().map(\.priceLevel), [-1, 0])
    }

    func testOfflinePlayKeepsItsOwnRivals() throws {
        var (e, id, key) = try engine()
        let own = Competitors.members(e.state, key: key)
        XCTAssertFalse(own.isEmpty)
        XCTAssertTrue(own.allSatisfy(\.isComputer))
        e.update { s, d, _ in Competitors.readSharedMarkets(&s, data: d) }
        XCTAssertEqual(Competitors.members(e.state, key: key), own)
        XCTAssertFalse(e.readsSharedRivals)
        XCTAssertEqual(e.dayRivals().map(\.name), e.competitorRows(try XCTUnwrap(e.state.company(id))).map(\.companyName))
    }

    func testASaveFromBeforePriceLevelsStillReads() throws {
        var (e, id, key) = try engine()
        let old = try rival(e, id, "Old Friend", price: 0)
        e.update { s, _, _ in
            s.rest["sharedRivals"] = .bool(true)
            s.rest["real"] = .array([.object(["name": .string(old.name), "owner": .string(old.owner), "trade": .string(old.trade), "city": .string(old.city),
                                              "cc": .string(old.countryCode), "size": 1, "id": "o"])])
        }
        week(&e)
        let members = Competitors.members(e.state, key: key)
        XCTAssertEqual(members.map(\.companyName), ["Old Friend"])
        XCTAssertEqual(members.map(\.priceFactor), [1])
        XCTAssertEqual(members.map(\.placeID), [""])
    }
}
