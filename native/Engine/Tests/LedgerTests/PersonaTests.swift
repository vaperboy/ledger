import XCTest
import GameCore
import Countries
import Finance
@testable import Businesses
@testable import Simulation

final class PersonaTests: XCTestCase {
    private func game(_ trade: String, seed: Int = 7) throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds"); s.rest["ldr"] = nil }
        guard case .success(let id) = e.startCompany(tradeID: trade, cityID: e.state.player.cityID) else { throw SetupFailure("no company") }
        _ = e.quickSetup(companyID: id)
        _ = e.openCompany(companyID: id)
        return (e, id)
    }

    func testTheRepairGarageIsPlainAndHasNoPerson() throws {
        let (e, id) = try game("usedcar")
        let co = try XCTUnwrap(e.state.company(id))
        let garage = UsedCarDealer.repairOffer(e.state, company: co, need: 1_000, data: e.data)
        XCTAssertEqual(garage.supplierName, "An independent garage")
    }
}
