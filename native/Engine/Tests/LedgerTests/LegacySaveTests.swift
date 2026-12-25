import XCTest
import GameCore
import Finance
@testable import Simulation
@testable import Businesses

final class LegacySaveTests: XCTestCase {
    private func oldSave(_ e: GameEngine, edit: (inout [String: JSONValue]) -> Void) throws -> GameState {
        var o = try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(e.state))
        o.removeValue(forKey: "pool")
        edit(&o)
        return try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(o))
    }

    private func editCompany(_ o: inout [String: JSONValue], at k: Int, _ change: (inout [String: JSONValue]) -> Void) {
        var cos = o["cos"]?.array ?? []
        var c = cos[k].object
        change(&c)
        cos[k] = .object(c)
        o["cos"] = .array(cos)
    }

    func testAnOldClubSaveKeepsItsStrengthWagesAndOddsWhenTheSquadGetsNames() throws {
        var e = try SpecialTradesTests.engine("NO")
        var made = 0
        if case .ok(let id) = e.foundClub(countryCode: "NO", allowRetired: true) { made = id }
        let id = made
        XCTAssertGreaterThan(id, 0)
        func oldClub(signings: Double) throws -> GameEngine {
            var copy = e
            copy.update { s, _, _ in
                let i = s.companyIndex(id)!
                var fm = s.companies[i].value(CompanyKey.tradeModel)
                fm["div"] = 1; fm["sq"] = .number(signings); fm["xw"] = 0.02
                s.companies[i].set(CompanyKey.tradeModel, fm)
            }
            let loaded = try oldSave(copy) { _ in }
            copy.update { s, _, _ in s = loaded }
            return copy
        }
        func model(_ g: GameEngine) -> JSONValue { g.state.company(id)!.value(CompanyKey.tradeModel) }
        func strength(_ g: GameEngine) -> Double { FootballModel.strength(g.state, g.state.companyIndex(id)!) }
        func points(_ g: GameEngine) -> Double { g.clubSquad(companyID: id).reduce(0) { $0 + $1.points } }
        func wages(_ g: GameEngine) -> Double { g.clubSquad(companyID: id).reduce(0) { $0 + $1.wage } }
        func bill(_ g: GameEngine) throws -> Double {
            let c = try XCTUnwrap(g.clubSummary(companyID: id))
            return (c.wageShare + 0.02) * c.yearlyRevenue / 52
        }

        var old = try oldClub(signings: 7)
        let plain = try oldClub(signings: 0)
        XCTAssertTrue(model(old)["pl"].isNull)
        XCTAssertEqual(strength(old) - strength(plain), 7, accuracy: 1e-6)
        XCTAssertEqual(points(old) - points(plain), 7, accuracy: 1e-6)
        XCTAssertEqual(wages(old), try bill(old), accuracy: 1)
        let strengthBefore = strength(old), pointsBefore = points(old)
        let odds = try XCTUnwrap(old.clubNextFixture(companyID: id)).winChance
        XCTAssertGreaterThan(odds, try XCTUnwrap(plain.clubNextFixture(companyID: id)).winChance)

        var named = old
        named.update { s, data, _ in
            let i = s.companyIndex(id)!
            var fm = s.companies[i].value(CompanyKey.tradeModel)
            let squad = FootballModel.players(s, s.companies[i], fm, country: data.countries["NO"]!)
            FootballModel.storeSquad(squad, &fm)
            s.companies[i].set(CompanyKey.tradeModel, fm)
        }
        XCTAssertEqual(strength(named), strengthBefore, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(named.clubNextFixture(companyID: id)).winChance, odds, accuracy: 1e-9)

        SpecialTradesTests.play(&old, days: 7)
        XCTAssertFalse(model(old)["pl"].isNull)
        XCTAssertTrue(model(old)["sq"].isNull)
        XCTAssertEqual(points(old), pointsBefore, accuracy: 1e-6)
        XCTAssertEqual(wages(old), try bill(old), accuracy: 1)
    }

    func testASaveWithNotebookDataAndAnOpenWeeklyPlanStillLoadsAndPlays() throws {
        var e = try ScenarioTests.engine("UK")
        let id = ScenarioTests.start(&e, "cafe")
        var plan = 0, note = 0
        e.update { s, _, _ in
            s.rest["desk"] = .object(["n": .number(4), "cur": .object(["day": .number(20_000), "id": .string("cus-gym"), "pick": .number(-1)]),
                                      "pend": .array([.object(["id": .string("cus-gym"), "pick": .number(0), "due": .number(0), "co": .number(Double(id))])]),
                                      "nb": .object(["mon-bank": .object(["pick": .number(0), "res": .string("Done")])]), "rw": .object(["money": .number(2)])])
            s.rest["unlkG"] = .object(["desk": .object(["w": .number(1), "shown": .number(1), "c": .number(Double(id))])])
            s.rest["lvl"] = .object(["xp": .number(0), "seen": .array([.string("level.desk")])])
            note = s.addMessage(from: "Desk", title: "Notebook: Money is complete", body: "b", tone: "good")
            plan = s.addMessage(kind: "ask", from: "Weekly plan", title: "Plan", body: "b", companyID: id, status: "open", options: [.option("Push sales")], action: "wfoc")
        }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        var back = e
        back.update { s, _, _ in s = loaded }
        XCTAssertTrue(back.state.messages.contains { $0.id == note })
        XCTAssertTrue(back.needsYou.contains { $0.id == plan })
        XCTAssertTrue(back.answer(messageID: plan, option: 0))
        for _ in 0..<14 { back.nextDay() }
        XCTAssertFalse(back.state.messages.contains { $0.from == "Desk" && $0.id != note }, "nothing from the removed notebook arrives")
    }

    func testCompanyMoneyInAnOldSaveIsNotPaidIntoYourAccount() throws {
        var e = try ScenarioTests.engine("UK")
        _ = ScenarioTests.start(&e, "cafe")
        let own = e.state.cash
        let loaded = try oldSave(e) { o in editCompany(&o, at: 0) { $0["cash"] = .number(7_000) } }
        XCTAssertEqual(loaded.cash, own, accuracy: 0.01, "a company has no cash of its own: the old figure is dropped, not converted")
        let again = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(loaded))
        XCTAssertEqual(again.cash, loaded.cash, accuracy: 0.01)
    }

    func testAnOldSaveWithItsOwnPoolEntryAndSavingsKeepsOnlyTheSavingsMoney() throws {
        var e = try ScenarioTests.engine("UK")
        _ = ScenarioTests.start(&e, "cafe")
        let own = e.state.cash
        var o = try JSONDecoder().decode([String: JSONValue].self, from: JSONEncoder().encode(e.state))
        o["pool"] = .object(["acc": .array([])])
        o["sav"] = .object(["bal": .number(3_000)])
        editCompany(&o, at: 0) { $0["cash"] = .number(7_000) }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(o))
        XCTAssertEqual(loaded.cash, own + 3_000, accuracy: 0.01, "the savings are paid into the account, the company's cash is not")
        let again = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(loaded))
        XCTAssertEqual(again.cash, loaded.cash, accuracy: 0.01, "nothing is paid in a second time")
    }

    func testAnOldSaveGetsItsMoneyBackFromTheInventedStartups() throws {
        let e = try ScenarioTests.engine("UK")
        let own = e.state.cash
        let loaded = try oldSave(e) { o in
            o["startups"] = .array([
                .object(["id": 1, "name": "Harborly", "st": "live", "pct": 12, "in": 40_000, "val": 500_000]),
                .object(["id": 2, "name": "Lumenio", "st": "failed", "pct": 8, "in": 25_000, "val": 0]),
                .object(["id": 3, "name": "Novaly", "st": "live", "pct": 5, "in": 10_000, "val": 300_000]),
            ])
        }
        XCTAssertEqual(loaded.cash, own + 50_000, accuracy: 0.01, "only the live stakes are paid back, at what was put in")
        XCTAssertNil(loaded.rest["startups"])
        let again = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(loaded))
        XCTAssertEqual(again.cash, loaded.cash, accuracy: 0.01)
    }

    func testAnOldSaveLosesTheRetiredStartupCompaniesAndGetsTheirMoneyBack() throws {
        var e = try ScenarioTests.engine("UK")
        let own = e.state.cash
        e.update { s, _, _ in
            var co = Company(raw: [:])
            co.id = 9001
            co.type = "startup"
            co.name = "Oldco"
            co.status = .open
            co.injectedCapital = 40_000
            s.companies.append(co)
            s.rest["founded"] = .array([.object(["id": 9001])])
        }
        let loaded = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(e.state))
        XCTAssertNil(loaded.company(9001))
        XCTAssertNil(loaded.rest["founded"])
        XCTAssertEqual(loaded.cash, own + 40_000, accuracy: 0.01)
    }

    func testAnOldHoldingCompanyDisappearsAndItsStakesComeBackToYou() throws {
        var e = try ScenarioTests.engine("UK")
        let id = ScenarioTests.start(&e, "cafe")
        let own = e.state.cash
        let quote = e.state.rest["fundPx"]?["idx"] ?? .null
        let unit = quote.isNull ? 100 : quote.double
        let loaded = try oldSave(e) { o in
            var cos = o["cos"]?.array ?? []
            var h = cos[0].object
            h["id"] = 9_001; h["type"] = "hold"; h["name"] = "Old Holding"; h["cash"] = 50_000
            h["fm"] = .object(["idxU": 10, "fx": .object([:]), "rs": .array([])])
            cos.append(.object(h))
            o["cos"] = .array(cos)
            editCompany(&o, at: 0) {
                $0["cash"] = 0
                $0["hold"] = 9_001
                $0["own"] = 70
                $0["holders"] = .array([.object(["name": "Old Holding", "pct": 30, "hid": 9_001])])
            }
            var l: [String: JSONValue] = ["id": 777, "kind": "biz", "name": "Old loan", "bal": 1_000, "co": 9_001]
            l["amt0"] = 1_000
            o["loans"] = .array((o["loans"]?.array ?? []) + [.object(l)])
        }
        XCTAssertNil(loaded.company(9_001), "no holding companies in the game")
        XCTAssertFalse(loaded.companies.contains { $0.type == "hold" })
        let co = try XCTUnwrap(loaded.company(id))
        XCTAssertEqual(co.ownership, 100, accuracy: 0.001, "the stake held by the holding is yours again")
        XCTAssertTrue(co.value("holders").array.isEmpty)
        XCTAssertTrue(co.value("hold").isNull)
        XCTAssertNotNil(loaded.loans.first { $0.id == 777 }, "its loans stay on your one loan book")
        XCTAssertEqual(loaded.cash, own + 10 * unit, accuracy: 0.01, "its fund units are paid into your account, its company cash is not")
    }

    func testAnOldFinanceManagerInTheMainOfficeIsLetGo() throws {
        let e = try ScenarioTests.engine("UK")
        let loaded = try oldSave(e) { o in
            o["office"] = .object(["tier": "home", "since": 0])
            let owner = "p:" + e.state.player.name
            o["hold"] = .array([
                .object(["k": "employmentContract", "id": 5_001, "o": .string(owner), "d": .object(["id": 5_001, "role": "fin", "name": "A", "wage": 100])]),
                .object(["k": "employmentContract", "id": 5_002, "o": .string(owner), "d": .object(["id": 5_002, "role": "strat", "name": "B", "wage": 100])])
            ])
        }
        XCTAssertEqual(loaded.headOfficeStaff().map { $0.role }, ["strat"])
    }
}
