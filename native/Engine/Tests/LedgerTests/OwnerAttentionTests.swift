import XCTest
import GameCore
import Finance
@testable import Businesses
@testable import Simulation

final class OwnerAttentionTests: XCTestCase {
    private func start(_ country: String, seed: Int) throws -> GameEngine {
        try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed, story: .fresh, tradeID: "cafe", companyName: "Test Cafe", tutorial: true)
    }

    private func appointManager(_ e: inout GameEngine, skill: Double) {
        e.update { s, d, _ in
            let id = s.companies[0].id
            guard let bd = d.catalog[s.companies[0].type] else { return }
            var c = ManagerModel.generateCandidate(company: s.company(id), type: bd.managerType, state: &s, data: d)
            c.set("stats", .object(["ops": .number(skill), "people": .number(skill), "sales": .number(skill), "fin": .number(skill), "risk": .number(skill)]))
            s.people[c.id] = c
            _ = ManagerModel.hire(&s, personID: c.id, companyID: id, monthlyWage: c.askingMonthlyWage * 1.5, data: d)
            OwnerAttention.stamp(&s, companyID: id)
            Ledger.move(&s, c.askingMonthlyWage * 60, why: "Test cash for the manager wage")
        }
    }

    private func customers(_ e: GameEngine) -> Double {
        guard let co = e.state.companies.first, let bd = e.data.catalog[co.type] else { return 0 }
        let demand = DemandModel.compute(co, bd, World(state: e.state, data: e.data))
        return demand.customers - demand.realUnits
    }

    private func run(_ e: inout GameEngine, weeks: Int, tend: Bool) -> (red: Int?, over: Int?) {
        var red: Int?, over: Int?
        for day in 0..<(weeks * 7) {
            if tend, day % 7 == 0, let co = e.state.companies.first { _ = e.setAllPrices(companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: e.effectivePriceLevel(co))) }
            e.nextDay()
            if red == nil, e.state.cash < 0 { red = e.state.week }
            if e.state.isGameOver || e.state.companies.allSatisfy({ !$0.status.isLive }) { over = e.state.week; break }
        }
        return (red, over)
    }

    func testAShopNobodyTouchesRunsOutOfMoneyAndGoesUnder() throws {
        for country in ["NO", "LT"] {
            var reds: [Double] = [], overs: [Double] = []
            for seed in 1...8 {
                var e = try start(country, seed: seed)
                let r = run(&e, weeks: 40, tend: false)
                XCTAssertNotNil(r.red, "\(country) seed \(seed): an untouched new shop goes into the red")
                XCTAssertNotNil(r.over, "\(country) seed \(seed): an untouched new shop ends in bankruptcy")
                reds.append(Double(r.red ?? 99)); overs.append(Double(r.over ?? 99))
            }
            func median(_ v: [Double]) -> Double { let s = v.sorted(); return (s[s.count / 2 - 1] + s[s.count / 2]) / 2 }
            XCTAssertLessThanOrEqual(median(reds), 10, "\(country): median red week \(median(reds))")
            XCTAssertLessThanOrEqual(median(overs), 24, "\(country): median over week \(median(overs))")
        }
    }

    func testAnOwnerWhoActsEveryWeekKeepsTheCustomers() throws {
        var e = try start("NO", seed: 1)
        _ = run(&e, weeks: 12, tend: true)
        let co = try XCTUnwrap(e.state.companies.first)
        let bd = try XCTUnwrap(e.data.catalog[co.type])
        XCTAssertEqual(OwnerAttention.factor(co, bd, World(state: e.state, data: e.data)), 1, accuracy: 0.0001)
    }

    func testCustomersComeBackWhenTheOwnerActsAgain() throws {
        var e = try start("NO", seed: 1)
        _ = run(&e, weeks: 6, tend: false)
        let away = customers(e)
        let co = try XCTUnwrap(e.state.companies.first)
        _ = e.setAllPrices(companyID: co.id, multiplier: e.data.balance.priceMultiplier(level: e.effectivePriceLevel(co)))
        XCTAssertGreaterThan(customers(e), away * 2)
    }

    func testAGoodManagerTeamKeepsTheCustomersWithoutTheOwner() throws {
        var e = try start("NO", seed: 1)
        appointManager(&e, skill: 90)
        XCTAssertNotNil(e.state.companies.first?.managerID)
        _ = run(&e, weeks: 4, tend: false)
        let early = customers(e)
        _ = run(&e, weeks: 20, tend: false)
        XCTAssertGreaterThanOrEqual(customers(e), early * 0.9)
    }

    func testAWeakManagerTeamLosesCustomersAndCanSinkTheShop() throws {
        var e = try start("NO", seed: 1)
        appointManager(&e, skill: 15)
        XCTAssertNotNil(e.state.companies.first?.managerID)
        _ = run(&e, weeks: 4, tend: false)
        let early = customers(e)
        _ = run(&e, weeks: 20, tend: false)
        XCTAssertLessThan(customers(e), early * 0.5)
    }
}
