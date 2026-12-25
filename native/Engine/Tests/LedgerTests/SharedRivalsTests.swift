import XCTest
import GameCore
import Countries
import ComputerPlayers
@testable import Businesses
@testable import Simulation

final class SharedRivalsTests: XCTestCase {
    private func engine(seed: Int) throws -> (GameEngine, Int, String) {
        var e = try ScenarioTests.engine("UK", seed: seed)
        let id = ScenarioTests.start(&e, "cafe")
        var key = ""
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].openedWeek = s.week - 50
            key = Competitors.key(s.companies[i])
        }
        return (e, id, key)
    }

    private func town(_ e: GameEngine, _ id: Int) throws -> [RealCompany] {
        let co = try XCTUnwrap(e.state.companies.first { $0.id == id })
        let city = try XCTUnwrap(e.data.countries.city(co.cityID, preferring: co.countryCode)?.city.name)
        let trade = try XCTUnwrap(e.data.catalog[co.type]?.name)
        return [RealCompany(name: "Bell Corner", owner: "Grace_Bell", trade: trade, city: city, countryCode: co.countryCode, size: 1.1, id: "b"),
                RealCompany(name: "Reid Rooms", owner: "oreid", trade: trade, city: city, countryCode: co.countryCode, size: 0.9, id: "a")]
    }

    private func run(_ e: inout GameEngine, weeks: Int) {
        for _ in 0..<weeks { e.update { s, d, _ in WorldWeek.competitors(&s, data: d) } }
    }

    private func rivals(_ e: GameEngine, _ key: String) -> [String] {
        Competitors.members(e.state, key: key).map { "\($0.playerID)|\($0.companyName)|\($0.ownerName)|\($0.size)|\($0.priceFactor)|\($0.strength)" }
    }

    func testTwoPlayersOfOneCityReadTheSameRivals() throws {
        var (a, aID, key) = try engine(seed: 11)
        var (b, bID, _) = try engine(seed: 9_999)
        a.setSharedRivals(try town(a, aID))
        b.setSharedRivals(try town(b, bID).reversed())
        run(&a, weeks: 30)
        run(&b, weeks: 30)
        XCTAssertEqual(rivals(a, key), rivals(b, key))
        XCTAssertEqual(Competitors.members(a.state, key: key).map { $0.companyName }, ["Reid Rooms", "Bell Corner"])
        XCTAssertEqual(a.state.rest[StateKey.cityMarkets]?[key]["pi"].double, 1)
    }

    func testTheSameSaveRunsOnlineAndOffline() throws {
        var (online, id, key) = try engine(seed: 42)
        var offline = online
        online.setSharedRivals(try town(online, id))
        run(&online, weeks: 12)
        run(&offline, weeks: 12)
        XCTAssertFalse(Competitors.members(offline.state, key: key).isEmpty)
        XCTAssertTrue(Competitors.members(offline.state, key: key).allSatisfy { $0.isComputer })
        XCTAssertEqual(Competitors.members(online.state, key: key).count, 2)
        online.setPlayerCompanies([])
        run(&online, weeks: 4)
        XCTAssertFalse(Competitors.members(online.state, key: key).isEmpty)
        XCTAssertTrue(Competitors.members(online.state, key: key).allSatisfy { $0.isComputer })
    }
}
