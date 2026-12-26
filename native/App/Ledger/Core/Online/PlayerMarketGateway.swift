import Foundation
import Businesses
import GameCore
import OnlineLogic
import PlayerMarket
import Simulation

@MainActor
final class GoodsPriceFeed: ObservableObject {
    static let shared = GoodsPriceFeed()

    @Published fileprivate(set) var unread = false
    fileprivate var reportedWeek: Int?
}

@MainActor
final class PlayerMarketGateway {
    static let shared = PlayerMarketGateway()

    private weak var session: OnlineSession?
    private var refreshing = false
    private var sendingExport = false
    private var creatingListing = false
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

    func syncWallet(store: GameStore) async {
        guard let session, let engine = store.engine else { return }
        await session.syncValue(from: engine)
    }

    func refresh(store: GameStore) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        await syncPrices(store: store)
        guard isOnline, let service = ServerWorldStore.shared.service else { return }
        await GoodsDealsStore.shared.sync(store: store, service: service)
        await RoadStore.shared.sync(store: store)
        guard let rows = try? await service.playerMarketBrowse(country: nil, kind: "goods") else { return }
        let now: Date = clock()
        let listings: [ServerGoodsListing] = rows.compactMap { (r: ServerListingWire) -> ServerGoodsListing? in r.goodsListing(now: now) }
        store.act { (e: inout GameEngine) in e.mirrorServerGoods(listings) }
        await refreshBusinesses(store: store)
        await syncListedGoods(store: store, service: service)
    }

    private func syncListedGoods(store: GameStore, service: PlayerMarketService) async {
        guard !creatingListing else { return }
        let known: Set<String> = store.engine?.serverListedGoodsIDs ?? []
        guard let mine = try? await service.playerMarketMine(), !creatingListing else { return }
        let live: [ServerOwnGoods] = mine.listings.compactMap { (r: ServerMineWire.Row) -> ServerOwnGoods? in r.ownGoods }
        store.act { (e: inout GameEngine) in e.keepListedGoods(known: known, live: live) }
    }

    func takeBackListedGoods(store: GameStore, serverID: String) async -> Bool {
        guard isOnline else { return false }
        let spec = WriteSpec(op: "player_market_withdraw", args: ["listing": .string(serverID)], label: "Change listing", scope: "pm.change." + serverID, overlay: nil, expect: nil)
        guard case .done = await actions.perform(spec) else {
            await refresh(store: store)
            return false
        }
        store.act { (e: inout GameEngine) in e.releaseServerListedGoods(serverID: serverID) }
        await refresh(store: store)
        return true
    }

    func syncPrices(store: GameStore) async {
        guard let service = ServerWorldStore.shared.service else { return }
        let feed = GoodsPriceFeed.shared
        guard isOnline, let countries = store.engine?.goodsMarketCountries else {
            feed.unread = true
            await syncPublicPrices(store: store, service: service)
            return
        }
        let economy: WorldEconomyBoard? = try? await service.worldEconomy()
        store.act { (e: inout GameEngine) in e.useSharedEconomy(economy) }
        await readDealSupport(store: store, service: service, country: countries.first)
        await sendWeek(store: store, service: service)
        await syncExports(store: store, service: service)
        var boards: [GoodsMarketBoard] = []
        for country in countries {
            guard let board = try? await service.goodsMarket(country: country) else {
                feed.unread = true
                return
            }
            boards.append(board)
        }
        apply(boards, store: store)
        feed.unread = false
        await readItemPrices(store: store, service: service)
    }

    private func readDealSupport(store: GameStore, service: SupabaseOnlineService, country: String?) async {
        guard let country else { return }
        do {
            _ = try await service.publicGoodsPrices(country: country)
            store.act { (e: inout GameEngine) in e.setPlayerDealsOpen(true) }
        } catch OnlineError.notAvailable {
            store.act { (e: inout GameEngine) in e.setPlayerDealsOpen(false) }
        } catch {
            return
        }
    }

    private func syncPublicPrices(store: GameStore, service: SupabaseOnlineService) async {
        guard let countries = store.engine?.goodsMarketCountries else { return }
        var boards: [GoodsMarketBoard] = []
        for country in countries {
            guard let board = try? await service.publicGoodsPrices(country: country) else { return }
            boards.append(board)
        }
        apply(boards, store: store)
        GoodsPriceFeed.shared.unread = false
    }

    private func apply(_ boards: [GoodsMarketBoard], store: GameStore) {
        let quotes: [GoodsMarketQuote] = boards.flatMap(\.quotes)
        let quotedAt: Double = boards.compactMap(\.updatedAt).min() ?? clock().timeIntervalSince1970
        store.act { (e: inout GameEngine) in e.applySharedGoodsPrices(quotes, quotedAt: quotedAt) }
    }

    private func syncExports(store: GameStore, service: PlayerMarketService) async {
        _ = await sendExport(store: store, service: service)
        store.act { (e: inout GameEngine) in e.requestLeftoverExports(id: UUID().uuidString) }
        _ = await sendExport(store: store, service: service)
        guard let home = store.engine?.state.homeCountryCode else { return }
        guard let quotes = try? await service.exportQuotes(from: home) else {
            store.act { (e: inout GameEngine) in e.clearExportQuotes() }
            return
        }
        store.act { (e: inout GameEngine) in e.useExportQuotes(quotes) }
        if let imports = try? await service.importQuotes(to: home) {
            store.act { (e: inout GameEngine) in e.useImportQuotes(imports) }
        }
    }

    func sellAbroad(_ good: GoodID, quantity: Double, building: AssetRef, store: GameStore) async -> Double {
        guard isOnline, let service = ServerWorldStore.shared.service else {
            store.act { (e: inout GameEngine) in e.clearExportQuotes() }
            return 0
        }
        _ = await sendExport(store: store, service: service)
        store.act { (e: inout GameEngine) in e.requestExport(id: UUID().uuidString, good: good, quantity: quantity, building: building, aboveHomePrice: true) }
        return await sendExport(store: store, service: service)
    }

    private func sendExport(store: GameStore, service: PlayerMarketService) async -> Double {
        guard !sendingExport, let pending = store.engine?.pendingExport else { return 0 }
        sendingExport = true
        defer { sendingExport = false }
        await session?.shareProgress(from: store.engine, trigger: .weekPlayed)
        let lines: [[String: Any]] = pending.lines.map { (line: ExportLine) -> [String: Any] in
            ["good": line.good.rawValue, "from": line.from, "to": line.to, "units": line.units]
        }
        do {
            let answer = try await service.sellExports(request: pending.id, lines: lines)
            return store.act { (e: inout GameEngine) in e.bookExports(answer).units } ?? 0
        } catch OnlineError.rejected(_) {
            store.act { (e: inout GameEngine) in e.dropExportRequest() }
        } catch {
            store.act { (e: inout GameEngine) in e.clearExportQuotes() }
        }
        return 0
    }

    private func readItemPrices(store: GameStore, service: PlayerMarketService) async {
        guard let engine = store.engine else { return }
        let home: String = engine.state.homeCountryCode
        let keys: [String] = engine.itemPriceKeys
        for start in stride(from: 0, to: keys.count, by: 200) {
            let part: [String] = Array(keys[start ..< min(start + 200, keys.count)])
            guard let board = try? await service.marketPrices(country: home, keys: part) else { return }
            store.act { (e: inout GameEngine) in e.applyItemPrices(board) }
        }
    }

    private func sendWeek(store: GameStore, service: PlayerMarketService) async {
        let feed = GoodsPriceFeed.shared
        guard let report = store.engine?.goodsWeekReport else { return }
        guard report.week != feed.reportedWeek else {
            store.act { (e: inout GameEngine) in e.markGoodsReported(week: report.week) }
            return
        }
        do {
            try await service.reportGoodsWeek(report)
        } catch OnlineError.rejected(let why) where why == "already_reported" {
        } catch {
            return
        }
        feed.reportedWeek = report.week
        store.act { (e: inout GameEngine) in e.markGoodsReported(week: report.week) }
    }

    private var businessService: PlayerBusinessMarketService? {
        if let made = businesses { return made }
        guard let server = ServerWorldStore.shared.service else { return nil }
        let made = PlayerBusinessMarketService(online: server)
        businesses = made
        return made
    }

    func refreshBusinesses(store: GameStore) async {
        guard isOnline, let service = businessService, let read = await service.read() else { return }
        await session?.bookSettlements(store: store)
        store.act { (e: inout GameEngine) in
            e.mirrorServerBusinesses(read.listings)
            e.mirrorMyBusinesses(read.mine)
            e.reconcileHeld(with: read.mine.map { (row: ServerMyListing) -> (key: String, status: String) in (row.key, row.status) })
            e.dropSoldCompanies(read.mine)
        }
        let offers: [BusinessListingOffer] = store.engine?.businessListingsToPublish() ?? []
        if !offers.isEmpty { await session?.syncValue(from: store.engine) }
        for offer in offers {
            guard await service.publish(offer) == nil else { continue }
            let held: Bool = store.act { (e: inout GameEngine) -> Bool in e.holdListingForServer(localListingID: offer.localListingID) } ?? false
            if !held { _ = await service.withdraw(key: offer.companyKey) }
        }
    }

    func listBusiness(store: GameStore, companyID: Int, percent: Int, price: Double) async -> MarketActionResult {
        guard isOnline else { return .refused("No connection. Connect and try again.") }
        guard var trial = store.engine else { return .refused("The game is not loaded.") }
        let trialResult: MarketActionResult = percent < 100 ? trial.listBusinessShare(companyID: companyID, percent: percent, price: price) : trial.listBusinessForSale(companyID: companyID, price: price)
        guard !trialResult.isRefused, let trialListing = trialResult.listingID, let offer = trial.businessListingsToPublish().first(where: { $0.localListingID == trialListing }) else { return trialResult }
        guard let service = businessService else { return .refused("No connection. Connect and try again.") }
        await session?.syncValue(from: store.engine)
        if let why = await service.publish(offer) { return .refused(why) }
        let local: MarketActionResult = store.act { (e: inout GameEngine) -> MarketActionResult in
            let made: MarketActionResult = percent < 100 ? e.listBusinessShare(companyID: companyID, percent: percent, price: price) : e.listBusinessForSale(companyID: companyID, price: price)
            if let id = made.listingID, !e.holdListingForServer(localListingID: id) { return .refused("That business cannot be listed now.") }
            return made
        } ?? .refused("The game is not loaded.")
        if local.isRefused { _ = await service.withdraw(key: offer.companyKey) }
        await refreshBusinesses(store: store)
        return local
    }

    func bidOnBusiness(store: GameStore, listingID: String, price: Double, keepsTeam: Bool) async -> String? {
        guard let engine = store.engine, let item = engine.serverListing(listingID) else { return "That company is no longer for sale." }
        if let refusal = engine.businessBidProblem(item, price: price) { return refusal }
        return await companyDeal(store: store, op: "place_company_bid", args: ["listing": .string(listingID), "price": .number(price), "keep": .bool(keepsTeam)], label: "Bid for a company",
                                 scope: "pm.bid." + listingID)
    }

    func withdrawBid(store: GameStore, offerID: String) async -> String? {
        await companyDeal(store: store, op: "withdraw_company_bid", args: ["offer": .string(offerID)], label: "Withdraw bid", scope: "pm.bidOff." + offerID)
    }

    func agencyBids(companyID: Int, companyName: String, brief: Agencies.Brief) async -> [Agencies.Bid] {
        guard isOnline, let service = ServerWorldStore.shared.service else { return [] }
        return (try? await service.postAgencyBrief(companyID: companyID, companyName: companyName, brief: brief)) ?? []
    }

    func acceptAgencyBid(store: GameStore, orderID: String) async -> String? {
        await companyDeal(store: store, op: "agency_accept", args: ["order": .string(orderID)], label: "Book a campaign", scope: "agency." + orderID)
    }

    func counterBid(store: GameStore, offerID: String, price: Double, keepsTeam: Bool) async -> String? {
        await companyDeal(store: store, op: "counter_company_bid", args: ["offer": .string(offerID), "price": .number(price), "keep": .bool(keepsTeam)], label: "Send price",
                          scope: "pm.counter." + offerID)
    }

    func answerBid(store: GameStore, offerID: String, accept: Bool) async -> String? {
        await companyDeal(store: store, op: "answer_company_bid", args: ["offer": .string(offerID), "accept": .bool(accept)], label: accept ? "Sell company" : "Refuse bid",
                          scope: "pm.answer." + offerID)
    }

    private func companyDeal(store: GameStore, op: String, args: [String: JSONScalar], label: String, scope: String) async -> String? {
        guard isOnline else { return "No connection. Connect and try again." }
        let spec = WriteSpec(op: op, args: args, label: label, scope: scope, overlay: nil, expect: nil)
        switch await actions.perform(spec) {
        case .done:
            await refreshBusinesses(store: store)
            return nil
        case .rolledBack(let voice):
            await refreshBusinesses(store: store)
            return voice.text
        case .pending:
            return "The server has not answered yet. Check again in a minute."
        }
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
        creatingListing = true
        defer { creatingListing = false }
        let result: WriteResult = await actions.perform(createSpec(parts: parts, scope: "pm.create.new", key: nil))
        switch result {
        case .done(let done):
            let serverID: String = done.raw["id"].string
            let local: MarketActionResult = store.act { (e: inout GameEngine) -> MarketActionResult in e.listGoodsForSale(good: good, quantity: quantity, unitPrice: unitPrice, countryCode: countryCode) } ?? .refused("The game is not loaded.")
            if let localID = local.listingID, !serverID.isEmpty { store.act { (e: inout GameEngine) in e.attachServerListing(localID: localID, serverID: serverID) } }
            creatingListing = false
            await refresh(store: store)
            return local
        case .rolledBack(let voice):
            return .refused(voice.text)
        case .pending:
            return .refused("The server has not answered yet. Check My listings in a minute.")
        }
    }

    func listPlace(store: GameStore, ref: AssetRef, price: Double) async -> MarketActionResult {
        guard var trial = store.engine else { return .refused("The game is not loaded.") }
        let trialResult: MarketActionResult = ref.kind == .plot ? trial.listPlotForSale(plot: ref, price: price) : trial.listBuildingForSale(building: ref, price: price)
        if trialResult.isRefused { return trialResult }
        let list = { (e: inout GameEngine) -> MarketActionResult in ref.kind == .plot ? e.listPlotForSale(plot: ref, price: price) : e.listBuildingForSale(building: ref, price: price) }
        guard isOnline, let session, let engine = store.engine, var package = engine.placePackage(ref)?.object else { return store.act(list) ?? .refused("The game is not loaded.") }
        let country: String = engine.placeCountryCode(ref)
        package["title"] = .string((ref.kind == .plot ? "Plot in " : "Building in ") + engine.placeCountryName(ref))
        await session.syncValue(from: engine)
        let serverID: String
        do {
            serverID = try await session.service.listPlace(requestID: UUID().uuidString, kind: ref.kind.rawValue, itemID: ref.id, country: country, price: price, package: .object(package))
        } catch {
            return .refused((error as? OnlineError)?.errorDescription ?? "The server has not answered yet. Check My listings in a minute.")
        }
        let local: MarketActionResult = store.act(list) ?? .refused("The game is not loaded.")
        if let localID = local.listingID { store.act { (e: inout GameEngine) in e.attachServerPlace(localID: localID, serverID: serverID) } }
        return local
    }

    func buy(store: GameStore, listingID: Int, quantity: Int?) async -> MarketActionResult {
        guard let engine = store.engine else { return .refused("The game is not loaded.") }
        let serverID: String
        switch engine.marketBuyRoute(listingID: listingID) {
        case .local:
            return store.act { (e: inout GameEngine) -> MarketActionResult in e.buyFromMarket(listingID: listingID, quantity: quantity) } ?? .refused("The game is not loaded.")
        case .gone:
            return .refused("That offer is no longer on the market.")
        case .serverBusiness:
            return .refused("Companies are sold to the best bid. Open the listing and bid.")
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

    func renew(store: GameStore, listingID: Int) async -> MarketActionResult {
        if let key = store.engine?.heldListingKey(forLocal: listingID) { return await renewBusiness(store: store, listingID: listingID, key: key) }
        return await change(store: store, listingID: listingID, op: "player_market_renew") { (e: inout GameEngine) -> MarketActionResult in e.renewMarketListing(listingID) }
    }

    func withdraw(store: GameStore, listingID: Int) async -> MarketActionResult {
        if let key = store.engine?.heldListingKey(forLocal: listingID) { return await withdrawBusiness(store: store, listingID: listingID, key: key) }
        return await change(store: store, listingID: listingID, op: "player_market_withdraw") { (e: inout GameEngine) -> MarketActionResult in e.withdrawMarketListing(listingID) }
    }

    private func renewBusiness(store: GameStore, listingID: Int, key: String) async -> MarketActionResult {
        guard isOnline, let service = businessService else { return .refused("No connection. Connect and try again.") }
        guard let days = store.engine?.renewDays(forLocal: listingID) else { return .refused("That listing is no longer on the market.") }
        switch await service.renew(key: key, days: days) {
        case "open":
            return store.act { (e: inout GameEngine) -> MarketActionResult in e.renewMarketListing(listingID) } ?? .refused("The game is not loaded.")
        case "sold":
            return .refused("It has just been sold. The money arrives with your next sync.")
        case nil:
            return .refused("The server has not answered yet. Try again in a minute.")
        default:
            await refresh(store: store)
            return .refused("That listing is no longer on the market.")
        }
    }

    private func withdrawBusiness(store: GameStore, listingID: Int, key: String) async -> MarketActionResult {
        guard isOnline, let service = businessService else { return .refused("No connection. Connect and try again.") }
        switch await service.withdraw(key: key) {
        case "withdrawn", "none":
            store.act { (e: inout GameEngine) in e.releaseHeldListing(localListingID: listingID) }
            await refresh(store: store)
            return .done(listingID: listingID)
        case "sold":
            return .refused("It has just been sold. The money arrives with your next sync.")
        default:
            return .refused("The server has not answered yet. Try again in a minute.")
        }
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
