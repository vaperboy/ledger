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

    private func signedOutService() -> SupabaseOnlineService {
        let transport = FakeTransport { _ in throw URLError(.notConnectedToInternet) }
        return SupabaseOnlineService(baseURL: AuthFixtures.base, apiKey: "key", tokens: AuthFixtures.provider(store: MemorySessionStore(), transport: transport), transport: transport)
    }

    func testSupplyMarketSignedOutShowsNothingAndRefusesOffers() async {
        let market = SupabaseSupplyMarketService(online: signedOutService())
        market.follow(offers: [], currencies: ["GBP"])
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        XCTAssertFalse(market.serverAuthoritative)
        XCTAssertTrue(market.listings(lineID: "ads").isEmpty)
        XCTAssertEqual(market.ownerID, "")
        do {
            _ = try await market.sendOffer(SupplyOfferDraft(buyerCompanyID: 1, lineID: "ads", listingID: "device-1", need: 5, units: 5, generosity: .normal), today: 0)
            XCTFail("an offer was kept on the device")
        } catch {
            XCTAssertEqual(error as? OnlineError, .notSignedIn)
        }
    }

    func testSupplyMarketEndsDeviceOnlyContractsOnRestore() {
        let market = SupabaseSupplyMarketService(online: signedOutService())
        let device = SupplyContract(id: "c1", buyerCompanyID: 1, lineID: "ads", listingID: "device-1", supplierOwnerID: "someone", supplierName: "Old Supplier", unitsPerWeek: 5, startDay: 0)
        let server = SupplyContract(id: "c2", buyerCompanyID: 1, lineID: "print", listingID: UUID().uuidString, supplierOwnerID: "other", supplierName: "Real Supplier", unitsPerWeek: 5, startDay: 0)
        market.restore(contracts: [device, server])
        XCTAssertNil(market.contract(buyerCompanyID: 1, lineID: "ads"))
        XCTAssertEqual(market.contract(buyerCompanyID: 1, lineID: "print")?.id, "c2")
        let ended: [String] = market.advance(today: 0).compactMap { (e: SupplyMarketEvent) -> String? in
            if case .supplierEnded(let f) = e { return f.contract.id }
            return nil
        }
        XCTAssertEqual(ended, ["c1"])
    }
}
