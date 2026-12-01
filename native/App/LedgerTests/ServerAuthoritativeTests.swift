import XCTest
import GameCore
import Businesses
@testable import Ledger

final class ServerAuthoritativeTests: XCTestCase {
    private func service() -> SupabaseOnlineService {
        let store = MemorySessionStore(AuthFixtures.session(access: "tok"))
        let transport = FakeTransport { _ in throw URLError(.notConnectedToInternet) }
        return SupabaseOnlineService(baseURL: AuthFixtures.base, apiKey: "key", tokens: AuthFixtures.provider(store: store, transport: transport), transport: transport)
    }

    func testStartupMarketShowsNoDeviceStartupsToASignedInPlayerWhoseFirstReadFails() async {
        let market = SupabaseStartupMarketService(online: service())
        await market.refresh(currency: "GBP", today: 0)
        XCTAssertFalse(market.live)
        XCTAssertTrue(market.serverAuthoritative)
        XCTAssertTrue(market.startups().isEmpty)
        XCTAssertTrue(market.myHoldings().isEmpty)
    }

    func testSupplyMarketShowsNoDeviceListingsToASignedInPlayerWhoseFirstReadFails() async {
        let market = SupabaseSupplyMarketService(online: service())
        market.follow(offers: [], currencies: ["GBP"])
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertTrue(market.serverAuthoritative)
        XCTAssertTrue(market.listings(lineID: "ads").isEmpty)
    }
}
