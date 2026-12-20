import Foundation
import GameCore
import OnlineLogic
import PlayerMarket
import Simulation

@MainActor
final class PlayerMarketGateway {
    static let shared = PlayerMarketGateway()

    private weak var session: OnlineSession?
    private var refreshing = false
    private var businesses: PlayerBusinessMarketService?
    private let actions: OnlineActions
    private let clock: @MainActor () -> Date

    init(actions: OnlineActions = .shared, clock: @escaping @MainActor () -> Date = { Date() }) {
        self.actions = actions
        self.clock = clock
    }

    func attach(_ online: OnlineSession) { session = online }

    var isOnline: Bool {
        guard let session, ServerWorldStore.shared.service != nil else { return false }
        return ServerWorldStore.shared.isLive(session) && OnlineLink.shared.canWrite
    }

    func refresh(store: GameStore) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        guard isOnline, let service = ServerWorldStore.shared.service else { return }
        guard let rows = try? await service.playerMarketBrowse(country: nil, kind: "goods") else { return }
        let now: Date = clock()
        let listings: [ServerGoodsListing] = rows.compactMap { (r: ServerListingWire) -> ServerGoodsListing? in r.goodsListing(now: now) }
        store.act { (e: inout GameEngine) in e.mirrorServerGoods(listings) }
        await refreshBusinesses(store: store)
    }

    private var businessService: PlayerBusinessMarketService? {
        if let made = businesses { return made }
        guard let server = ServerWorldStore.shared.service else { return nil }
        let made = PlayerBusinessMarketService(online: server, clock: clock)
        businesses = made
        return made
    }

    private func refreshBusinesses(store: GameStore) async {
        guard let service = businessService, let read = await service.read() else { return }
        store.act { (e: inout GameEngine) in e.mirrorServerBusinesses(read.listings) }
        let offers: [BusinessListingOffer] = store.engine?.businessListingsToPublish() ?? []
        await service.publish(offers, mine: read.mine)
    }

    func publishBusinesses(store: GameStore) async {
        guard isOnline else { return }
        await refreshBusinesses(store: store)
    }

    private func createSpec(parts: (good: String, countryCode: String, quantity: Int, unitPrice: Double), scope: String, key: String?) -> WriteSpec {
        WriteSpec(op: "player_market_create",
                  args: ["kind": .string("goods"), "country": .string(parts.countryCode), "good": .string(parts.good), "quantity": .number(Double(parts.quantity)),
                         "price": .number(parts.unitPrice)],
                  label: "List goods", scope: scope, overlay: nil, expect: nil, key: key)
    }

    func listGoods(store: GameStore, good: GoodID, quantity: Int, unitPrice: Double, countryCode: String) async -> MarketActionResult {
        guard var trial = store.engine else { return .refused("The game is not loaded.") }
        let trialResult: MarketActionResult = trial.listGoodsForSale(good: good, quantity: quantity, unitPrice: unitPrice, countryCode: countryCode)
        if trialResult.isRefused { return trialResult }
        guard isOnline else { return .refused("No connection. Connect and try again.") }
        let parts = (good: good.rawValue, countryCode: countryCode, quantity: quantity, unitPrice: unitPrice)
        let result: WriteResult = await actions.perform(createSpec(parts: parts, scope: "pm.create.new", key: nil))
        switch result {
        case .done(let done):
            let serverID: String = done.raw["id"].string
            let local: MarketActionResult = store.act { (e: inout GameEngine) -> MarketActionResult in e.listGoodsForSale(good: good, quantity: quantity, unitPrice: unitPrice, countryCode: countryCode) } ?? .refused("The game is not loaded.")
            if let localID = local.listingID, !serverID.isEmpty { store.act { (e: inout GameEngine) in e.attachServerListing(localID: localID, serverID: serverID) } }
            await refresh(store: store)
            return local
        case .rolledBack(let voice):
            return .refused(voice.text)
        case .pending:
            return .refused("The server has not answered yet. Check My listings in a minute.")
        }
    }

    func buy(store: GameStore, listingID: Int, quantity: Int?) async -> MarketActionResult {
        guard let engine = store.engine else { return .refused("The game is not loaded.") }
        let serverID: String
        switch engine.marketBuyRoute(listingID: listingID) {
        case .local:
            return store.act { (e: inout GameEngine) -> MarketActionResult in e.buyFromMarket(listingID: listingID, quantity: quantity) } ?? .refused("The game is not loaded.")
        case .gone:
            return .refused("That offer is no longer on the market.")
        case .serverBusiness(let id):
            return await buyBusiness(store: store, engine: engine, listingID: listingID, serverID: id)
        case .server(let id):
            serverID = id
        }
        guard let parts = engine.goodsListingParts(listingID) else { return .refused("That offer is no longer on the market.") }
        let units: Int = min(max(1, quantity ?? parts.quantity), parts.quantity)
        if let refusal = engine.marketBuyQuote(listingID: listingID, quantity: units)?.refusal { return .refused(refusal) }
        guard isOnline else { return .refused("No connection. Connect and try again.") }
        let home: String = engine.state.homeCountryCode
        let spec = WriteSpec(op: "player_market_buy", args: ["listing": .string(serverID), "quantity": .number(Double(units)), "logistics": .bool(false)],
                             label: "Buy goods", scope: "pm.buy." + serverID, overlay: nil, expect: nil)
        switch await actions.perform(spec) {
        case .done(let done):
            let tradeID: String = done.raw["tradeID"].string
            let purchase = ServerGoodsPurchase(tradeID: tradeID, good: parts.good, quantity: done.raw["quantity"].int, unitPrice: done.raw["unitPrice"].double,
                                               total: done.raw["total"].double, fromCountryCode: parts.countryCode, toCountryCode: home, transitDays: done.raw["transitDays"].int)
            if !tradeID.isEmpty { store.act { (e: inout GameEngine) in e.bookServerPurchase(purchase) } }
            await refresh(store: store)
            return .done(listingID: listingID)
        case .rolledBack(let voice):
            return .refused(voice.text)
        case .pending:
            return .refused("The server has not confirmed the purchase yet. If it went through, the goods arrive with your next sync.")
        }
    }

    private func buyBusiness(store: GameStore, engine: GameEngine, listingID: Int, serverID: String) async -> MarketActionResult {
        if let refusal = engine.marketBuyQuote(listingID: listingID)?.refusal { return .refused(refusal) }
        guard isOnline else { return .refused("No connection. Connect and try again.") }
        let spec = WriteSpec(op: "buy_company_listing", args: ["listing": .string(serverID)], label: "Buy business", scope: "pm.buyBusiness." + serverID, overlay: nil, expect: nil)
        switch await actions.perform(spec) {
        case .done:
            await refresh(store: store)
            return .done(listingID: listingID)
        case .rolledBack(let voice):
            await refresh(store: store)
            return .refused(voice.text)
        case .pending:
            return .refused("The server has not confirmed the purchase yet. If it went through, the business arrives when the seller hands it over.")
        }
    }

    func renew(store: GameStore, listingID: Int) async -> MarketActionResult {
        await change(store: store, listingID: listingID, op: "player_market_renew") { (e: inout GameEngine) -> MarketActionResult in e.renewMarketListing(listingID) }
    }

    func withdraw(store: GameStore, listingID: Int) async -> MarketActionResult {
        await change(store: store, listingID: listingID, op: "player_market_withdraw") { (e: inout GameEngine) -> MarketActionResult in e.withdrawMarketListing(listingID) }
    }

    private func change(store: GameStore, listingID: Int, op: String, local: (inout GameEngine) -> MarketActionResult) async -> MarketActionResult {
        guard let serverID = store.engine?.serverListingID(forLocal: listingID) else { return .refused("That listing is no longer on the market.") }
        guard isOnline else { return .refused("No connection. Connect and try again.") }
        let spec = WriteSpec(op: op, args: ["listing": .string(serverID)], label: "Change listing", scope: "pm.change." + serverID, overlay: nil, expect: nil)
        switch await actions.perform(spec) {
        case .done:
            store.act { (e: inout GameEngine) in e.approveServerAction(listingID: listingID) }
            let result: MarketActionResult = store.act(local) ?? .refused("The game is not loaded.")
            await refresh(store: store)
            return result
        case .rolledBack(let voice):
            return .refused(voice.text)
        case .pending:
            return .refused("The server has not answered yet. Try again in a minute.")
        }
    }
}
