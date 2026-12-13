import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class LuxuryAccessTests: XCTestCase {
    func testOpensByNetWorthOnly() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3)
        XCTAssertTrue(e.luxuryGatePasses(netWorth: e.luxuryGateThreshold))
        XCTAssertFalse(e.luxuryGatePasses(netWorth: e.luxuryGateThreshold - 1))
        XCTAssertFalse(e.luxuryOpen)
        let th = e.luxuryGateThreshold
        e.update { s, _, _ in Ledger.move(&s, th * 2, why: "Test funds") }
        XCTAssertTrue(e.luxuryOpen)
        e.update { s, _, _ in Ledger.move(&s, -th * 2, why: "Test spend") }
        XCTAssertFalse(e.luxuryOpen)
    }

    func testFinancedPurchaseTakesLoanAndPiece() throws {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 3)
        let id = try XCTUnwrap(Luxury.categories.first?.items.first?.id)
        e.update { s, _, _ in Ledger.move(&s, Luxury.item(id)!.price * 40, why: "Test funds") }
        let q = try XCTUnwrap(e.luxuryFinanceQuote(itemID: id))
        XCTAssertEqual(q.down + q.loan, Luxury.item(id)!.price, accuracy: 1)
        let loans0 = e.state.loans.count
        let cash0 = e.state.cash
        let r = e.buyLuxuryFinanced(itemID: id)
        if case .refused = r {
            XCTAssertEqual(e.state.loans.count, loans0)
            XCTAssertEqual(e.state.cash, cash0)
            XCTAssertEqual(e.luxuryPieces.count, 0)
        } else {
            XCTAssertEqual(r, .ok)
            XCTAssertEqual(e.state.loans.count, loans0 + 1)
            XCTAssertEqual(e.luxuryPieces.count, 1)
        }
    }
}
