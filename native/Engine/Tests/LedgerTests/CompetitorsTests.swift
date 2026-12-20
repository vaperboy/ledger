import XCTest
import GameCore
import Countries
import Finance
import ComputerPlayers
@testable import Businesses
@testable import Events
@testable import Simulation

final class CompetitorsTests: XCTestCase {
    private func engine(crowd: Int = 5, pi: Double = 1, strength: Double = 0.5) throws -> (GameEngine, Int, String) {
        var e = try ScenarioTests.engine("UK", seed: 777)
        let id = ScenarioTests.start(&e, "cafe")
        var key = ""
        e.update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].status = .open
            s.companies[i].openedWeek = s.week - 50
            key = Competitors.key(s.companies[i])
            s.rest[StateKey.cityMarkets] = .object([key: .object(["n": .number(Double(crowd)), "pi": .number(pi), "str": .number(strength), "aggr": 0.5, "uw": 0, "calls": 0, "ev": 0])])
        }
        return (e, id, key)
    }

    private func market(_ e: GameEngine, _ key: String) -> JSONValue { e.state.rest[StateKey.cityMarkets]?[key] ?? .null }

    private func materialise(_ e: inout GameEngine, _ id: Int, _ key: String) {
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.ensure(&s, &m, key: key, company: s.companies[i], trade: bd, data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
    }

    func testNamedCompetitorsPricesMoveTheCityShareAndTheDemandOfAnOverpricedShop() throws {
        var (e, id, key) = try engine(crowd: 5, pi: 1, strength: 0.5)
        materialise(&e, id, key)
        func factor(priceLevel: Double, competitors pf: Double) throws -> (Double, Double) {
            var s = e.state
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            m[Competitors.membersKey] = .array(m[Competitors.membersKey].array.map { var x = $0; x["pf"] = .number(pf); return x })
            s.rest[StateKey.cityMarkets]?[key] = m
            let i = try XCTUnwrap(s.companyIndex(id))
            s.companies[i].priceLevel = priceLevel
            let w = World(state: s, data: e.data)
            let co = s.companies[i]
            let bd = try XCTUnwrap(e.data.catalog[co.type])
            return (CityShare.factor(co, w), DemandModel.compute(co, bd, w).part("city share") ?? 1)
        }
        let fair = try factor(priceLevel: 0, competitors: 1)
        let overpriced = try factor(priceLevel: 3, competitors: 1)
        let cheapRivals = try factor(priceLevel: 0, competitors: 0.85)
        XCTAssertLessThan(overpriced.0, fair.0)
        XCTAssertLessThan(cheapRivals.0, fair.0)
        XCTAssertGreaterThanOrEqual(overpriced.0, 1 - e.data.balance.cityMarket.shareCap)
        XCTAssertEqual(overpriced.1, overpriced.0, accuracy: 1e-12)
    }

    func testAnOldCrowdBecomesNamedComputerPlayersWithTheSamePressure() throws {
        var (e, id, key) = try engine(crowd: 5, pi: 1.02, strength: 0.55)
        materialise(&e, id, key)
        let co = try XCTUnwrap(e.state.company(id))
        let members = Competitors.members(e.state, for: co)
        XCTAssertEqual(members.count, 5)
        XCTAssertTrue(members.allSatisfy { $0.isComputer && $0.playerID.hasPrefix("cp-UK-") })
        XCTAssertTrue(members.allSatisfy { !$0.companyName.isEmpty && !$0.ownerName.isEmpty })
        XCTAssertEqual(Set(members.map(\.companyName)).count, 5, "every competitor has its own company name")
        XCTAssertEqual(market(e, key)["n"].double, 5)
        XCTAssertEqual(market(e, key)["pi"].double, 1.02, accuracy: 0.03)
        XCTAssertEqual(market(e, key)["str"].double, 0.55, accuracy: 0.12)
    }

    func testABigCityKeepsItsCrowdSizeWhileTheNamedPlayersAreTheComputerPlayers() throws {
        var (e, id, key) = try engine(crowd: 76)
        materialise(&e, id, key)
        let co = try XCTUnwrap(e.state.company(id))
        XCTAssertEqual(Competitors.members(e.state, for: co).count, ComputerPlayerSeeder.competitorsPerCountry)
        XCTAssertEqual(market(e, key)["n"].double, 76, "the size of the crowd, and so the share maths, is unchanged")
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.leave(&s, &m, company: s.companies[i], data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        XCTAssertEqual(market(e, key)["n"].double, 75)
    }

    func testCompetitorsComeFromTheComputerPlayerPoolAndNeverTheMarketplaceOnlyList() throws {
        let pool = ComputerPlayerSeeder.competitorProfiles(countryCode: "UK", seed: 777)
        XCTAssertEqual(pool.count, ComputerPlayerSeeder.competitorsPerCountry)
        let marketplace = Set(ComputerPlayerSeeder.profiles(countryCodes: ["UK"], seed: 777).map(\.id))
        XCTAssertTrue(marketplace.isSubset(of: Set(pool.map(\.id))), "the marketplace players are also competitors")
        XCTAssertEqual(Set(pool.map(\.id)).count, pool.count)
    }

    func testTheCompetitorRowsShowComputerPlayersLikePlayers() throws {
        var (e, id, key) = try engine(crowd: 4)
        materialise(&e, id, key)
        let rows = e.competitorRows(try XCTUnwrap(e.state.company(id)))
        XCTAssertEqual(rows.count, 4)
        for row in rows {
            XCTAssertTrue(row.isComputer)
            XCTAssertFalse(row.companyName.isEmpty)
            XCTAssertFalse(row.ownerName.isEmpty)
            XCTAssertTrue(row.playerID.hasPrefix("cp-"))
        }
        let people = Set(rows.map(\.ownerName))
        let members = Competitors.members(e.state, key: key)
        XCTAssertEqual(people, Set(members.map(\.ownerName)))
    }

    func testAComputerPlayerPriceCutIsNamedLowersTheMarketAndIsLogged() throws {
        var (e, id, key) = try engine(crowd: 5, pi: 1.05)
        materialise(&e, id, key)
        let before = market(e, key)["pi"].double
        let names = Set(Competitors.members(e.state, key: key).map(\.companyName))
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.cut(&s, &m, key: key, to: 0.9, company: s.companies[i], companies: [i], data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        XCTAssertLessThan(market(e, key)["pi"].double, before)
        let lines = e.state.reportLines.map { $0.title }.filter { $0.contains(" cut prices in ") }
        let title = try XCTUnwrap(lines.first)
        XCTAssertTrue(names.contains { title.hasPrefix($0) }, "the message names the competitor that cut: \(title)")
        XCTAssertTrue(MarketEvents.events(e.state, limit: 20).contains { event in event.kind == .priceResponse && names.contains { event.title.hasPrefix($0) } })
    }

    func testANewStoreAndAClosureNameTheComputerPlayersInvolved() throws {
        var (e, id, key) = try engine(crowd: 4)
        materialise(&e, id, key)
        let before = Set(Competitors.members(e.state, key: key).map(\.companyName))
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.enter(&s, &m, key: key, company: s.companies[i], companies: [i], trade: bd, data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        let after = Competitors.members(e.state, key: key)
        XCTAssertEqual(after.count, 5)
        XCTAssertEqual(market(e, key)["n"].double, 5)
        let entrant = try XCTUnwrap(after.first { !before.contains($0.companyName) })
        XCTAssertTrue(MarketEvents.events(e.state, limit: 20).contains { $0.kind == .competitorLaunch && $0.title == "\(entrant.companyName) opens a new store" })
        let weakest = try XCTUnwrap(after.min { $0.fortune < $1.fortune })
        e.update { s, d, _ in
            guard let i = s.companyIndex(id) else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.leave(&s, &m, company: s.companies[i], data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        let left = Competitors.members(e.state, key: key)
        XCTAssertEqual(left.count, 4)
        XCTAssertFalse(left.contains { $0.companyName == weakest.companyName }, "the competitor with the least money closes")
        XCTAssertTrue(e.state.reportLines.contains { $0.title.hasPrefix("\(weakest.companyName) closes down") })
    }

    func testARealPlayerTakesTheSeatOfTheWeakestComputerPlayer() throws {
        var (e, id, key) = try engine(crowd: 4)
        materialise(&e, id, key)
        let before = Competitors.members(e.state, key: key)
        let weakest = try XCTUnwrap(before.min { $0.fortune < $1.fortune })
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            let city = d.countries.city(s.companies[i].cityID, preferring: s.companies[i].countryCode)?.city.name ?? ""
            RealPlayers.set(&s, [RealCompany(name: "Real Brew Co", owner: "Rae Player", trade: bd.name, city: city, countryCode: s.companies[i].countryCode, size: 1)])
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            Competitors.syncReal(&s, &m, key: key, company: s.companies[i], trade: bd, data: d)
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        let after = Competitors.members(e.state, key: key)
        XCTAssertEqual(after.count, before.count, "the number of competitors does not change")
        let real = try XCTUnwrap(after.first { !$0.isComputer })
        XCTAssertEqual(real.companyName, "Real Brew Co")
        XCTAssertFalse(after.contains { $0.companyName == weakest.companyName })
    }

    func testTheCheapDisruptorIsANamedComputerPlayer() throws {
        var (e, id, key) = try engine(crowd: 4)
        materialise(&e, id, key)
        let inMarket = Set(Competitors.members(e.state, key: key).map(\.playerID))
        e.update { s, d, _ in
            guard let i = s.companyIndex(id), let bd = d.catalog[s.companies[i].type] else { return }
            var m = s.rest[StateKey.cityMarkets]?[key] ?? .null
            let entrant = Competitors.cheapEntrant(&s, m, key: key, company: s.companies[i], trade: bd, data: d)
            m["dis"] = .object(["w0": .number(Double(s.week)), "depth": 0.2, "dur": 60, "name": entrant?["nm"] ?? .null, "ow": entrant?["ow"] ?? .null, "pid": entrant?["pid"] ?? .null])
            s.rest[StateKey.cityMarkets]?[key] = m
        }
        let dis = market(e, key)["dis"]
        XCTAssertTrue(dis["pid"].string.hasPrefix("cp-UK-"))
        XCTAssertFalse(inMarket.contains(dis["pid"].string), "the disruptor is a player that is not already a competitor here")
        XCTAssertFalse(dis["name"].string.isEmpty)
        XCTAssertFalse(dis["ow"].string.isEmpty)
    }

    func testTheMarketRankAndTheMarketMapSeeTheComputerPlayers() throws {
        var (e, id, key) = try engine(crowd: 5)
        materialise(&e, id, key)
        let co = try XCTUnwrap(e.state.company(id))
        let rank = try XCTUnwrap(Threat.marketRank(e.state, co, data: e.data))
        XCTAssertEqual(rank.of, 6)
        XCTAssertGreaterThanOrEqual(rank.rank, 1)
        XCTAssertLessThanOrEqual(rank.rank, 6)
    }

    func testAnOldSaveWithoutMembersPlaysTheSameCrowdPressureAsBefore() throws {
        var (a, id, key) = try engine(crowd: 6, pi: 1.0, strength: 0.5)
        let b = a
        materialise(&a, id, key)
        let coA = try XCTUnwrap(a.state.company(id)), coB = try XCTUnwrap(b.state.company(id))
        let wa = World(state: a.state, data: a.data), wb = World(state: b.state, data: b.data)
        XCTAssertEqual(Competition.rivalFactor(coA, wa), Competition.rivalFactor(coB, wb), accuracy: 0.02, "making the competitors named does not change the pressure on the player")
    }
}
