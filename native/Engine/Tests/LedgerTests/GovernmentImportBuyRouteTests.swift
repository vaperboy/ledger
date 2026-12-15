import XCTest
import GameCore
import PlayerMarket
@testable import Simulation

final class GovernmentImportBuyRouteTests: XCTestCase {
    private func offer(_ e: inout GameEngine) throws -> MarketListingRow {
        try XCTUnwrap(e.machineOffers(tradeID: "insbroker", equipmentID: "crm", countryCode: "NO").first)
    }

    func testGovernmentImportRoutesToLocalPurchase() throws {
        var e = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
        let row = try offer(&e)
        XCTAssertEqual(e.marketBuyRoute(listingID: row.id), .local)
    }

    func testGovernmentImportBuysFinancesAndLeases() throws {
        for payment in [MachinePayment.cash, .finance, .lease] {
            var e = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
            let row = try offer(&e)
            XCTAssertEqual(e.marketBuyRoute(listingID: row.id), .local)
            let result = payment == .cash ? e.buyFromMarket(listingID: row.id) : e.buyMachineFromMarket(listingID: row.id, payment: payment)
            XCTAssertFalse(result.isRefused, "\(payment)")
        }
    }

    func testMissingListingIsGone() throws {
        let e = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
        XCTAssertEqual(e.marketBuyRoute(listingID: 424242), .gone)
    }
}
