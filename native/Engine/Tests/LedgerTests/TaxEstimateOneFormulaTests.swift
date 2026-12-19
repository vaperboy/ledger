import XCTest
import GameCore
import Countries
import Finance
@testable import Simulation

final class TaxEstimateOneFormulaTests: XCTestCase {
    private func wealthyGame() throws -> GameEngine {
        let book = try CountryBook.bundled()
        let code = try XCTUnwrap(book.countries.first { $0.wealthRate > 0 }?.code)
        var e = try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 11)
        e.update { s, _, ctx in
            Ledger.move(&s, ctx.homeCountry(s).wealthThreshold * 3, why: "Test funds")
            s.rest["taxEst"] = nil
        }
        return e
    }

    func testTheEstimateBeforeTheStoredFigureExistsEqualsTheOneAfter() throws {
        var e = try wealthyGame()
        XCTAssertNil(PersonalFinance.storedEstimate(e.state))
        let before = e.yearInProgress.personalTaxEstimate
        let personalLineBefore = e.financeOverview().taxes.first { $0.id == "personal" }?.amount
        e.update { s, data, ctx in TaxSettlement.refresh(&s, data: data, context: ctx) }
        XCTAssertNotNil(PersonalFinance.storedEstimate(e.state))
        XCTAssertGreaterThan(before, 0)
        XCTAssertEqual(e.yearInProgress.personalTaxEstimate, before, accuracy: 0.01)
        XCTAssertEqual(e.financeOverview().taxes.first { $0.id == "personal" }?.amount ?? 0, personalLineBefore ?? 0, accuracy: 0.01)
        XCTAssertEqual(e.taxEstimate().total, before, accuracy: 0.01)
    }
}
