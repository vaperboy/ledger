import XCTest
@testable import Events
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class VenturesTests: XCTestCase {
    func engine() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "Tester", seed: 91)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, 80_000_000, why: "Test funds")
            if case .success(let i) = CompanySetup.create(&s, tradeID: "cafe", cityID: s.player.cityID, data: data, context: ctx) { id = i }
            let est = CompanySetup.estimate(tradeID: "cafe", cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.6)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data, faithfulHiring: false)
        }
        for _ in 0..<(8 * 7) { e.nextDay() }
        return (e, id)
    }

    func testFundingPrivateEquityAndShares() throws {
        var (e, id) = try engine()
        let offers = e.privateEquityOffers()
        XCTAssertEqual(offers.count, 4)
        XCTAssertEqual(e.commitToFund(offerID: offers[2].id, amount: offers[2].minimum), .ok)
        _ = e.startSale(companyID: id, percent: 10, method: .offers)
        e.setDividendPolicy(companyID: id, policy: "low")
        for _ in 0..<(60 * 7) { e.nextDay() }
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty, "\(Ledger.gaps(e.state))")
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
        XCTAssertNil(e.state.rest["deals_su"], "founders no longer bring pitches")
    }
}
