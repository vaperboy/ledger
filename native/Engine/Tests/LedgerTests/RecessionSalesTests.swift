import XCTest
import GameCore
import Finance
@testable import Businesses
import Simulation

final class RecessionSalesTests: XCTestCase {
    static let deep = 0.875
    static let settleWeeks = 16

    struct Sales {
        var trade: String
        var calm: Double
        var recession: Double
        var units: Double
        var capacity: Double
        var demand: Double
        var change: Double { calm > 0 ? recession / calm - 1 : 0 }
    }

    static func board(demand: Double) -> WorldEconomyBoard {
        WorldEconomyBoard(json: .object(["countries": .array([.object(["country": "UK", "demand": .number(demand), "policyRate": 0.0425, "inflation": 0.025])])]))
    }

    static func running(_ trade: String, seed: Int) throws -> (GameEngine, Int)? {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 20_000_000_000, why: "Test funds")
            guard case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { return }
            id = i
            let estimate = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: i, amount: (estimate?.total ?? 1_000_000) * 2)
            _ = CompanySetup.quickSetup(&s, companyID: i, data: data)
            if let index = s.companyIndex(i) { s.companies[index].set("chose", 1) }
            if let co = s.company(i), let bd = data.catalog[co.type], !bd.hasTrait("noStaff"), co.managerID == nil {
                for _ in 0..<6 {
                    let c = ManagerModel.generateCandidate(company: s.company(i), type: bd.managerType, state: &s, data: data)
                    if ManagerModel.hire(&s, personID: c.id, companyID: i, monthlyWage: c.askingMonthlyWage * 1.2, data: data) == .ok { break }
                }
            }
        }
        guard id != 0 else { return nil }
        e.useSharedEconomy(board(demand: 1))
        for _ in 0..<(settleWeeks * 7) {
            e.markOwnerAction(id)
            e.nextDay()
            e.payTaxBillIfAffordable()
        }
        return (e, id)
    }

    static func week(_ start: GameEngine, company id: Int, demand: Double) -> (revenue: Double, units: Double) {
        var e = start
        e.useSharedEconomy(board(demand: demand))
        for _ in 0..<14 {
            e.markOwnerAction(id)
            e.nextDay()
        }
        let co = e.state.company(id)
        return (co?.lastWeekRevenue ?? 0, co?.lastWeekUnits ?? 0)
    }

    static func sales(_ trade: String, seed: Int) throws -> Sales? {
        guard let (e, id) = try running(trade, seed: seed), let co = e.state.company(id), let bd = e.data.catalog[co.type] else { return nil }
        let world = World(state: e.state, data: e.data)
        let calm = week(e, company: id, demand: 1)
        let hard = week(e, company: id, demand: deep)
        return Sales(trade: trade, calm: calm.revenue, recession: hard.revenue, units: calm.units,
                     capacity: CapacityModel.compute(co, bd, world).capacity, demand: DemandModel.compute(co, bd, world).customers)
    }

    func testPrintOneWeekSalesInARecessionForEveryTrade() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_BALANCE"] != nil else { return }
        let data = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 1).data
        let only = ProcessInfo.processInfo.environment["LEDGER_TRADES"]?.split(separator: ",").map(String.init)
        for trade in only ?? data.catalog.trades.keys.sorted() {
            guard let row = try Self.sales(trade, seed: 11) else {
                print("SALES \(trade) not created")
                continue
            }
            print(String(format: "SALES %@ %@ calm %.0f recession %.0f change %+.1f%% units %.1f cap %.1f demand %.1f", trade,
                         data.catalog[trade]?.family ?? "", row.calm, row.recession, row.change * 100, row.units, row.capacity, row.demand))
        }
    }
}
