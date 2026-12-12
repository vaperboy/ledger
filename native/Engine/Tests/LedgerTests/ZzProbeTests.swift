import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation
final class ZzProbeTests: XCTestCase {
    func testProbe() throws {
        for (seed, trade) in [(11, "cafe"), (12, "barber"), (13, "bakery")] {
            var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed, computerPlayers: .full)
            var id = 0
            e.update { s, data, ctx in
                Ledger.move(&s, 500_000_000, why: "Test funds")
                if case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) { id = i }
                Payments.injectCash(&s, companyID: id, amount: 300_000)
                _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
                if let i = s.companyIndex(id) { s.companies[i].status = .open }
            }
            let co = e.state.company(id)!
            let bd = e.data.catalog[trade]!
            let w = World(state: e.state, data: e.data)
            print("P", trade, "avail", GoodsFlow.availability(e.state, co, bd, w), "inv", co.inventory, "gv", GoodsFlow.weeklyValue(co), "plan", GoodsFlow.plan(co) != nil)
        }
    }
}
