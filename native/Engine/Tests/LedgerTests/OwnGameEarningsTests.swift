import XCTest
import GameCore
import Finance
import Businesses
@testable import Simulation

final class OwnGameEarningsTests: XCTestCase {
    private func shop() throws -> (engine: GameEngine, id: Int) {
        var e = try ScenarioTests.engine("NO", seed: 31)
        _ = ScenarioTests.start(&e, "cafe", name: "Board Cafe")
        let id = try XCTUnwrap(e.state.companies.first?.id)
        return (e, id)
    }

    func testMoneyFromOtherPlayersIsNotWhatYourCompaniesEarned() throws {
        var (e, id) = try shop()
        e.update { s, _, _ in Payments.companyReceives(&s, companyID: id, amount: 5_000, category: "rev", label: "Sales") }
        let own = e.state.ownGameCompanyEarnings
        e.update { s, d, _ in
            let item = OnlineSettlement(id: "from-player", amount: 90_000, currency: "NOK", kind: "supply_payment", label: "A player paid you", companyKey: "own.\(id)")
            OnlineSettlements.book(&s, [item], data: d, handler: { st, _, amount in
                Payments.companyReceives(&st, companyID: id, amount: amount, category: "rev", label: "Sales")
                return true
            })
        }
        XCTAssertEqual(e.state.ownGameCompanyEarnings, own, accuracy: 0.001)
    }

    func testWhatTheCompanyEarnsItselfCounts() throws {
        var (e, id) = try shop()
        let before = e.state.ownGameCompanyEarnings
        e.update { s, _, _ in Payments.companyReceives(&s, companyID: id, amount: 5_000, category: "rev", label: "Sales") }
        XCTAssertEqual(e.state.ownGameCompanyEarnings, before + 5_000, accuracy: 0.001)
        XCTAssertEqual(e.leaderboardSubmission(playerID: "me").companyEarned ?? 0, e.state.ownGameCompanyEarnings, accuracy: 0.001)
    }
}
