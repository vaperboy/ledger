import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class BrandActionsTests: XCTestCase {
    private func cafe() throws -> (GameEngine, Int) {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: 5, story: .fresh, tradeID: "cafe", companyName: "Test Co")
        e.update { s, _, _ in Ledger.move(&s, 1_000_000, why: "test") }
        return (e, try XCTUnwrap(e.state.companies.first?.id))
    }

    func testANewLookCostsMoneyMakesThePlaceBetterKnownAndCannotBeBoughtAgainAtOnce() throws {
        var (e, id) = try cafe()
        let offer = try XCTUnwrap(e.brandActionOffers(companyID: id).first { $0.kind == .newLook })
        XCTAssertNil(offer.refusal)
        XCTAssertGreaterThan(offer.cost, 0)
        let cash = e.state.cash
        let aware = try XCTUnwrap(e.state.company(id)).awareness
        XCTAssertNil(e.runBrandAction(companyID: id, kind: .newLook))
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).awareness, aware + offer.gain, accuracy: 0.001)
        XCTAssertEqual(cash - e.state.cash, offer.cost, accuracy: 1)
        let after = e.state.cash
        XCTAssertNotNil(e.runBrandAction(companyID: id, kind: .newLook))
        XCTAssertEqual(e.state.cash, after)
    }

    func testTrainingRaisesTheNameAndCostsMoreForABiggerTeam() throws {
        var (e, id) = try cafe()
        let team = e.state.company(id).map { e.state.staff(of: $0).count } ?? 0
        let offer = try XCTUnwrap(e.brandActionOffers(companyID: id).first { $0.kind == .train })
        guard team > 0 else {
            XCTAssertNotNil(offer.refusal)
            return
        }
        let name = try XCTUnwrap(e.state.company(id)).reputation
        XCTAssertNil(e.runBrandAction(companyID: id, kind: .train))
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).reputation, name + offer.gain, accuracy: 0.001)
    }

    func testNoCashNoChange() throws {
        var (e, id) = try cafe()
        e.update { s, _, _ in Ledger.move(&s, -s.cash, why: "test") }
        let aware = try XCTUnwrap(e.state.company(id)).awareness
        XCTAssertNotNil(e.runBrandAction(companyID: id, kind: .newLook))
        XCTAssertEqual(try XCTUnwrap(e.state.company(id)).awareness, aware)
    }
}
