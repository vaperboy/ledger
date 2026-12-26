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
        AccountGameCodec.pack(stateJSON: Data(#"{"week":40,"day":2,"country":"NO","player":{"name":"Ada"},"cos":[{"name":"Old Inn","type":"hotel","status":"sold"},{"name":"Fjord Bakery","type":"bakery","status":"open"},{"name":"Ren","type":"cleaning"}],"hist":{"nw":[1,250000]}}"#.utf8),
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
        XCTAssertEqual(offer.savedGame?.shops, [AccountShop(name: "Fjord Bakery", trade: "bakery"), AccountShop(name: "Ren", trade: "cleaning")])
        XCTAssertEqual(offer.savedGame?.shopCount, 2)
        XCTAssertEqual(online.accountChoice?.twoGames(playsHere: true), offer)
        XCTAssertNil(online.accountChoice?.twoGames(playsHere: false))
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

    func testTheChoiceShowsNamesDayAndNetWorthOfBothGames() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let shops: [AccountShop] = ["cafe", "bakery", "cleaning"].map { (t: String) -> AccountShop in AccountShop(name: t, trade: t) }
        let info = AccountGameInfo(updatedAt: now.addingTimeInterval(-3 * 86_400), week: 30, title: nil, day: 3, netWorth: 4_200_000, countryCode: "NO", shops: shops, shopCount: 5)
        let account = KeptGame.account(info, now: now)
        XCTAssertEqual(account.played, "Played 3 days ago")
        XCTAssertEqual(account.day, 214)
        XCTAssertEqual(account.shops, shops)
        XCTAssertEqual(account.more, 2)
        XCTAssertNotNil(account.worth)
        let old = KeptGame.account(AccountGameInfo(updatedAt: now, week: nil, title: "Fjord", company: "Fjord"), now: now)
        XCTAssertEqual(old.shops.map { (s: AccountShop) -> String in s.name }, ["Fjord"])
        XCTAssertNil(old.day)
        XCTAssertNil(old.worth)
        let engine = try GameEngine.newGame(countryCode: "UK", playerName: "Gus", seed: 7, story: .fresh, tradeID: "cafe")
        let phone = KeptGame.playing(engine)
        XCTAssertEqual(phone.day, GameDay.number(week: engine.state.week, day: engine.state.day))
        XCTAssertEqual(phone.shops.first?.trade, "cafe")
        XCTAssertEqual(phone.shops.first?.name, engine.state.liveCompanies.first?.name)
    }

    func testTheFirstTradeButtonReadsAsASentence() {
        XCTAssertEqual(FirstTradeWords.choose("barber", noun: "hair salon"), "Choose the hair salon")
        XCTAssertEqual(FirstTradeWords.choose("event", noun: "event agency"), "Choose the event agency")
        XCTAssertEqual(FirstTradeWords.choose("photo", noun: "photographer"), "Choose the photographer business")
    }

    func testAPlanIsSentAgainForANewAccountButOnceForEach() {
        let first = UUID()
        let second = UUID()
        let bought = PurchaseReceipt(transactionID: "20", originalID: "10", jws: "signed")
        let renewed = PurchaseReceipt(transactionID: "21", originalID: "10", jws: "signed")
        XCTAssertEqual(PurchaseManager.deliveryKey(account: first, receipt: bought), PurchaseManager.deliveryKey(account: first, receipt: bought))
        XCTAssertNotEqual(PurchaseManager.deliveryKey(account: first, receipt: bought), PurchaseManager.deliveryKey(account: second, receipt: bought))
        XCTAssertNotEqual(PurchaseManager.deliveryKey(account: first, receipt: bought), PurchaseManager.deliveryKey(account: first, receipt: renewed))
    }

    func testTheGateLetsAGuestBuyAPlanButNotGold() {
        let gate = AccountGate()
        gate.isGuest = { true }
        XCTAssertFalse(gate.stops(PurchaseItem.plan(.pro).playAction))
        XCTAssertNil(gate.asked)
        XCTAssertTrue(gate.stops(PurchaseItem.goldPack("gold.pouch").playAction))
        XCTAssertEqual(gate.asked, .buyWithMoney)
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
