import XCTest
import Simulation
@testable import Ledger

final class MarketplaceNewestTests: XCTestCase {
    func testNewestListingsMatchAWalkThroughEveryCompany() throws {
        let e = try GameEngine.showcase(wealthy: true)
        let live = e.state.companies.filter { $0.status.isLive }.map(\.id)
        XCTAssertGreaterThan(live.count, 1)
        let rows = live.flatMap { MarketplaceBridge.listings(e, companyID: $0) }.filter { !$0.isMine }
        XCTAssertFalse(rows.isEmpty)
        let newest = rows.map(\.rowID).max() ?? 0
        XCTAssertEqual(MarketplaceBridge.newestID(e), newest)
        XCTAssertEqual(MarketplaceBridge.newest(e, after: newest - 50), Set(rows.filter { $0.rowID > newest - 50 }.map(\.id)))
        XCTAssertEqual(MarketplaceBridge.newest(e, after: 0), Set(rows.map(\.id)))
    }
}
