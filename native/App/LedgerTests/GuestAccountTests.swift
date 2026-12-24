import XCTest
import OnlineLogic
import Simulation
@testable import Ledger

@MainActor
final class GuestAccountTests: XCTestCase {
    private static func body(_ request: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
    }

    private static func savedGame() -> String {
        AccountGameCodec.pack(stateJSON: Data(#"{"week":40,"day":2,"country":"NO","player":{"name":"Ada"},"cos":[{"name":"Fjord Bakery"}],"hist":{"nw":[1,250000]}}"#.utf8),
                              info: AccountGameInfo(updatedAt: Date(timeIntervalSince1970: 1_800_000_000), week: 40, title: "Fjord Bakery"))!
    }

    private func transport(save: @escaping @Sendable () throws -> (Data, Int)) -> FakeTransport {
        FakeTransport { request in
            switch request.url?.path {
            case "/auth/v1/token":
                return (AuthFixtures.token(access: "a1", refresh: "r1", user: "u9", provider: "apple", identities: ["apple"]), 200)
            case "/rest/v1/save_blobs": return try save()
            case "/rest/v1/rpc/view_profile", "/rest/v1/rpc/ensure_profile": return (AuthFixtures.json(AuthFixtures.profileJSON), 200)
            case "/rest/v1/rpc/account_status":
                return (AuthFixtures.json(#"{"hasProfile":true,"adultConfirmed":true,"isAdmin":false,"linkRewardGold":100,"linkRewardClaimed":true}"#), 200)
            case "/auth/v1/logout": return (Data(), 204)
            default: return (Data(), 404)
            }
        }
    }

    private func guest(_ transport: FakeTransport, _ store: MemorySessionStore) async -> OnlineSession {
        let before = Terms.accepted
        UserDefaults.standard.set(true, forKey: Terms.key)
        addTeardownBlock { UserDefaults.standard.set(before, forKey: Terms.key) }
        let tokens = AuthFixtures.provider(store: store, transport: transport)
        let online = OnlineSession(service: SupabaseOnlineService(baseURL: AuthFixtures.base, apiKey: "key", tokens: tokens, transport: transport))
        await online.start()
        return online
    }

    func testANewAppleIDBecomesAnAccountWithoutAPhoneOnlyAccountFirst() async {
        let wire = transport { (AuthFixtures.json("[]"), 200) }
        let store = MemorySessionStore()
        let online = await guest(wire, store)
        XCTAssertTrue(online.isGuest)
        let ok = await online.connect(.apple(idToken: "jwt", nonce: "raw"))
        XCTAssertTrue(ok)
        XCTAssertTrue(online.isLinked)
        XCTAssertFalse(online.isGuest)
        XCTAssertNil(online.accountChoice)
        XCTAssertEqual(store.load()?.userID, "u9")
        XCTAssertFalse(wire.paths.contains("/auth/v1/signup"))
        let sign = wire.requests.first { $0.url?.path == "/auth/v1/token" }
        XCTAssertNil(sign.flatMap { Self.body($0)["link_identity"] })
    }

    func testAnAccountWithASavedGameAsksWhichGameToKeepAndReplacesNothing() async throws {
        let game = Self.savedGame()
        let rows = try JSONSerialization.data(withJSONObject: [["payload": game]])
        let wire = transport { (rows, 200) }
        let store = MemorySessionStore()
        let online = await guest(wire, store)
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Gus", seed: 7, story: .fresh, tradeID: "cafe")
        let ok = await online.connect(.apple(idToken: "jwt", nonce: "raw"), engine: engine)
        XCTAssertFalse(ok)
        guard case .chooseGame(let offer)? = online.accountChoice else { return XCTFail("no choice was offered") }
        XCTAssertEqual(offer.savedGame?.week, 40)
        XCTAssertEqual(offer.savedGame?.day, 2)
        XCTAssertEqual(offer.savedGame?.netWorth, 250_000)
        XCTAssertEqual(offer.savedGame?.company, "Fjord Bakery")
        XCTAssertEqual(offer.savedGame?.player, "Ada")
        XCTAssertNil(store.load())
        XCTAssertFalse(online.isSignedIn)
        XCTAssertFalse(wire.paths.contains("/rest/v1/rpc/save_game"))
        XCTAssertFalse(wire.paths.contains("/rest/v1/rpc/reset_save_slot"))
    }

    func testAnUnreadableAnswerAboutTheAccountsGameStopsTheSignIn() async {
        let wire = transport { (AuthFixtures.json("{}"), 500) }
        let store = MemorySessionStore()
        let online = await guest(wire, store)
        let ok = await online.connect(.apple(idToken: "jwt", nonce: "raw"))
        XCTAssertFalse(ok)
        XCTAssertNotNil(online.problem)
        XCTAssertTrue(online.isGuest)
        XCTAssertNil(store.load())
        XCTAssertFalse(wire.paths.contains("/rest/v1/rpc/save_game"))
    }

    func testAnUnreadableSavedGameStillCountsAsAGame() {
        XCTAssertNotNil(AccountGameCodec.described("not a save"))
        XCTAssertNil(AccountGameCodec.described("not a save").week)
    }

    func testTheGateStopsAGuestOnlyAtSharedThings() async {
        let gate = AccountGate()
        XCTAssertFalse(gate.stops(.cityPlace))
        gate.isGuest = { true }
        XCTAssertFalse(gate.stops(.foundCompany))
        XCTAssertFalse(gate.stops(.firstPremises))
        XCTAssertNil(gate.asked)
        XCTAssertTrue(gate.stops(.cityPlace))
        XCTAssertEqual(gate.asked, .cityPlace)
        gate.close()
        gate.refused(call: "track_events", op: nil)
        XCTAssertNil(gate.asked)
        gate.refused(call: "run_once", op: "place_bid")
        XCTAssertEqual(gate.asked, .auction)
    }
}
