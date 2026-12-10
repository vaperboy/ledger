import XCTest
import GameCore
import Countries
import Finance
import Businesses
@testable import Events
@testable import Simulation

final class PremisesEndTests: XCTestCase {
    private func game(seed: Int = 7) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, 900_000_000, why: "Test funds") }
        return e
    }

    private func cafe(_ e: inout GameEngine, buy: Bool) throws -> Int {
        guard case .success(let out) = e.startCompanyChoosingPremises(tradeID: "cafe", cityID: e.state.player.cityID, size: 1, name: nil, pick: .init(listingIndex: 2, buy: buy)) else { throw SetupFailure("not started") }
        return out.companyID
    }

    func testClosingABusinessLeavesItsOwnedBuildingIdleWithThePlayerAndInNetWorth() throws {
        var e = try game()
        let id = try cafe(&e, buy: true)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let value = e.state.premises(ofBusiness: id).value
        XCTAssertGreaterThan(value, 0)
        XCTAssertTrue(e.windUpCompany(companyID: id))
        let record = try XCTUnwrap(e.state.holdings.record(building))
        XCTAssertEqual(record.owner, e.state.playerOwner)
        XCTAssertNil(record.usedBy)
        XCTAssertGreaterThanOrEqual(Valuation.netWorth(e.state, trades: e.data.catalog).companies, value * 0.99)
        XCTAssertTrue(Ledger.gaps(e.state).isEmpty)
    }

    func testClosingABusinessEndsItsLeaseAndReturnsTheBuildingToTheLandlord() throws {
        var e = try game()
        let id = try cafe(&e, buy: false)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let landlord = try XCTUnwrap(e.state.holdings.record(building)).owner
        XCTAssertTrue(e.windUpCompany(companyID: id))
        XCTAssertNil(e.state.lease(on: building))
        let record = try XCTUnwrap(e.state.holdings.record(building))
        XCTAssertEqual(record.owner, landlord)
        XCTAssertNil(record.usedBy)
    }

    func testSellingAWholeBusinessSellsItsOwnedBuildingWithIt() throws {
        var e = try game()
        let id = try cafe(&e, buy: true)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        e.update { s, data, ctx in
            XCTAssertNotNil(CompanySale.complete(&s, companyIndex: s.companyIndex(id)!, buyer: "Buyer", price: 5_000_000, data: data, context: ctx))
        }
        XCTAssertNil(e.state.holdings.record(building))
        XCTAssertTrue(e.state.loans.allSatisfy { $0.security != building })
    }

    func testAForcedSaleSellsAnOwnedBuildingOfAClosedBusinessForSeventyFivePercent() throws {
        var e = try game()
        let id = try cafe(&e, buy: true)
        let building = try XCTUnwrap(e.state.premises(ofBusiness: id).building)
        let value = e.state.premises(ofBusiness: id).value
        e.update { s, _, _ in
            s.loans.removeAll()
            s.companies[s.companyIndex(id)!].status = .closed
            s.companies[s.companyIndex(id)!].inventory = 0
            for r in s.holdings.used(by: id) where r.ref.kind != .building { _ = try? s.holdings.remove(r.ref) }
            s.clearEquipmentLines(of: id)
            Ledger.set(&s, to: -1_000)
        }
        var raised = 0.0
        e.update { s, _, _ in raised = ForcedSale.run(&s).raised }
        XCTAssertEqual(raised, value * 0.75, accuracy: 1)
        XCTAssertNil(e.state.holdings.record(building))
    }
}
