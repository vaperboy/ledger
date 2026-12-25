import SwiftUI
import GameCore
import Countries
import Businesses
import Finance
import Simulation
import OnlineLogic

enum ListingFormat {
    static func lastSeen(_ at: Double?, online: Bool) -> String {
        if online { return "Online now" }
        guard let at else { return "Offline" }
        let mins: Int = max(1, Int((Date().timeIntervalSince1970 - at) / 60))
        if mins < 60 { return "Seen \(mins) min ago" }
        if mins < 60 * 24 { return "Seen \(mins / 60) h ago" }
        return "Seen \(mins / (60 * 24)) d ago"
    }

    static func condition(_ c: Double) -> String {
        switch c {
        case ..<0.35: return "Poor"
        case ..<0.6: return "Worn"
        case ..<0.8: return "Fair"
        case ..<0.93: return "Good"
        default: return "Excellent"
        }
    }

    static func kindFilter(_ title: String) -> String? {
        switch title {
        case "Cars": return "car"
        case "Vans and trucks": return "van"
        case "Planes": return "plane"
        case "Boats": return "boat"
        case "Equipment": return "equipment"
        case "Luxury": return "luxury"
        default: return nil
        }
    }

    static func condition(of l: PlayerListing) -> String {
        condition(l.item["seen"].isNull ? l.item["cond"].double : l.item["seen"].double)
    }

    static func detail(_ l: PlayerListing) -> String {
        var parts: [String] = []
        let age: Int = l.item["age"].int
        if age > 0 { parts.append(age == 1 ? "1 yr old" : "\(age) yrs old") }
        let km: Int = l.item["km"].int
        if km > 0 { parts.append("\(km.whole) km") }
        return parts.isEmpty ? l.kind.capitalized : parts.joined(separator: " \u{00B7} ")
    }

    static func posted(_ at: Double) -> String {
        let mins: Int = max(0, Int((Date().timeIntervalSince1970 - at) / 60))
        if mins < 60 { return "just now" }
        if mins < 60 * 24 { return "\(mins / 60) h ago" }
        return "\(mins / (60 * 24)) d ago"
    }

    static func photoKey(_ family: String, _ seed: String) -> String {
        ArtAsset.cellFallback(family, group: "", seed: seed)
    }

    static func photo(_ family: String) -> String { ArtAsset.equipment(family) }
}

enum MarketWrite: Equatable {
    case done, refused(String), answered
}

@MainActor
final class PlayerMarketModel: ObservableObject {
    static let shared = PlayerMarketModel()

    @Published var listings: [PlayerListing] = []
    @Published var state: MarketState = .empty
    @Published var loaded = false
    @Published var loadFailed = false
    @Published var busy = false
    @Published var sending: Set<String> = []
    @Published var soldAway: Set<String> = []

    static let foregroundSeconds: UInt64 = 120
    static let backgroundSeconds: UInt64 = 600

    private struct Saved: Codable, Sendable {
        var listings: [PlayerListing]
        var state: MarketState
        var savedAt: Double
    }

    private var accountKey: String?
    private var lastRefresh: Date?
    private var backgroundLoop: Task<Void, Never>?
    private var refreshing = false
    private var again = false
    private var watchers = 0

    var openDeals: Int { state.incoming.filter { (d: MarketDeal) -> Bool in d.isOpen }.count + state.outgoing.filter { (d: MarketDeal) -> Bool in d.status == "discussing" }.count }

    private var actions: OnlineActions { OnlineActions.shared }

    private func cacheURL(_ account: String) -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("marketplace-" + account + ".json")
    }

    private func restore(_ account: String) {
        accountKey = account
        guard listings.isEmpty, let url = cacheURL(account) else { return }
        Task { [weak self] in
            let saved: Saved? = await Task.detached(priority: .userInitiated) {
                (try? Data(contentsOf: url)).flatMap { (data: Data) -> Saved? in try? JSONDecoder().decode(Saved.self, from: data) }
            }.value
            guard let self, let saved, self.accountKey == account, self.listings.isEmpty, !self.loaded else { return }
            self.listings = saved.listings
            self.state = saved.state
            self.loaded = true
        }
    }

    private func persist() {
        guard let account = accountKey, let url = cacheURL(account) else { return }
        let saved = Saved(listings: listings, state: state, savedAt: Date().timeIntervalSince1970)
        Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(saved) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    func warm(_ online: OnlineSession) {
        guard online.isSignedIn, let account = online.accountID else { return }
        if accountKey != account { restore(account) }
        if backgroundLoop == nil {
            backgroundLoop = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: Self.backgroundSeconds * 1_000_000_000)
                    guard let self, !Task.isCancelled else { return }
                    if self.watchers == 0 { await self.refresh(online) }
                }
            }
        }
        if isStale(Double(Self.foregroundSeconds)) { Task { await refresh(online) } }
    }

    func watch(_ online: OnlineSession) async {
        warm(online)
        watchers += 1
        defer { watchers -= 1 }
        if isStale(Double(Self.foregroundSeconds)) { await refresh(online) }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: Self.foregroundSeconds * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await refresh(online)
        }
    }

    private func isStale(_ seconds: Double) -> Bool {
        guard let last = lastRefresh else { return true }
        return Date().timeIntervalSince(last) >= seconds
    }

    func clear() {
        listings = []
        state = .empty
        loaded = false
        accountKey = nil
        lastRefresh = nil
        backgroundLoop?.cancel()
        backgroundLoop = nil
    }

    func refresh(_ online: OnlineSession) async {
        guard online.isSignedIn else { listings = []; state = .empty; loaded = true; return }
        guard !refreshing else { again = true; return }
        refreshing = true
        let service = online.service
        async let browsed: [PlayerListing]? = try? await service.marketBrowse(kind: nil)
        async let mined: MarketState? = try? await service.marketMine()
        let (fresh, mine) = await (browsed, mined)
        if let fresh {
            let before: Set<String> = Set(listings.filter { (l: PlayerListing) -> Bool in l.status == "active" && !l.mine }.map(\.id))
            soldAway.formUnion(fresh.filter { (l: PlayerListing) -> Bool in l.status == "sold" && before.contains(l.id) }.map(\.id))
            if fresh != listings { listings = fresh }
        }
        if let mine {
            let waitingListings: [PlayerListing] = state.listings.filter { (l: PlayerListing) -> Bool in sending.contains(l.id) }
            let waitingDeals: [MarketDeal] = state.outgoing.filter { (d: MarketDeal) -> Bool in sending.contains(d.id) }
            let next = MarketState(listings: waitingListings + mine.listings, incoming: mine.incoming, outgoing: waitingDeals + mine.outgoing)
            if next != state { state = next }
        }
        loadFailed = (fresh == nil || mine == nil) && listings.isEmpty
        if fresh != nil || mine != nil { lastRefresh = Date() }
        loaded = true
        persist()
        refreshing = false
        if again {
            again = false
            await refresh(online)
        }
    }

    private func finish(_ store: GameStore, _ online: OnlineSession, settles: Bool) async {
        if settles { await online.syncMarketMoney(store: store) }
        await refresh(online)
    }

    func buy(_ l: PlayerListing, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await request(l, op: "market_buy", price: l.price, args: ["listing": .string(l.id)], store: store, online: online)
    }

    func offer(_ l: PlayerListing, price: Double, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await request(l, op: "market_offer", price: price, args: ["listing": .string(l.id), "price": .number(price)], store: store, online: online)
    }

    private func request(_ l: PlayerListing, op: String, price: Double, args: [String: JSONScalar], store: GameStore, online: OnlineSession) async -> MarketWrite {
        guard let e = store.engine else { return .refused("Not ready.") }
        let cost: Double = e.internalAmount(price, currency: l.currency)
        if e.state.cash < cost { return .refused("You do not have the cash for this.") }
        let key: String = actions.makeKey()
        let hold: String = "req-" + key
        let label: String = "Marketplace: " + l.title
        let held: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.holdForDeal(dealID: hold, amount: cost, label: label) }
        if let why = held?.reason { return .refused(why) }
        let row = MarketDeal(id: hold, listingID: l.id, role: "buyer", kind: op == "market_buy" ? "buy" : "offer", price: price, specialPrice: nil, finalPrice: nil,
                             status: "pending", title: l.title, itemKind: l.kind, family: l.family, currency: l.currency, listingPrice: l.price, listingStatus: l.status,
                             otherID: l.sellerID, otherName: l.sellerName, otherCode: l.sellerCode, otherOnline: l.sellerOnline, createdAt: Date().timeIntervalSince1970, answeredAt: nil)
        var undone = false
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: op, args: args, label: label, scope: "deal:new:" + l.id, overlay: .insert, expect: l.rev.map { (r: Int) -> (table: String, id: String, rev: Int) in (table: "market_listings", id: l.id, rev: r) }, key: key)
        let result: WriteResult = await actions.perform(spec, apply: { [weak self] in
            MBHaptics.play(.pressMain)
            self?.sending.insert(hold)
            self?.state.outgoing.insert(row, at: 0)
        }, undo: { [weak self] in
            undone = true
            store.act { (g: inout GameEngine) in g.releaseDealHold(dealID: hold) }
            self?.drop(hold)
        })
        switch result {
        case .done(let answer):
            let dealID: String = Self.dealID(answer.raw)
            if !dealID.isEmpty { store.act { (g: inout GameEngine) in g.renameDealHold(from: hold, to: dealID) } }
            sending.remove(hold)
            state.outgoing.removeAll { (d: MarketDeal) -> Bool in d.id == hold }
            await finish(store, online, settles: false)
            return .done
        case .rolledBack(let voice):
            if undone { await refresh(online); return .answered }
            store.act { (g: inout GameEngine) in g.releaseDealHold(dealID: hold) }
            drop(hold)
            return .refused(voice.text)
        case .pending:
            return .answered
        }
    }

    private func drop(_ id: String) {
        sending.remove(id)
        state.outgoing.removeAll { (d: MarketDeal) -> Bool in d.id == id }
        state.listings.removeAll { (l: PlayerListing) -> Bool in l.id == id }
    }

    private static func dealID(_ raw: JSONValue) -> String {
        [raw["id"].string, raw["deal_id"].string, raw["dealID"].string].first { (s: String) -> Bool in !s.isEmpty } ?? ""
    }

    private func dealWrite(_ d: MarketDeal, op: String, args: [String: JSONScalar], label: String, store: GameStore, online: OnlineSession) async -> MarketWrite {
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: op, args: args, label: label, scope: "deal:" + d.id, overlay: nil, expect: d.rev.map { (r: Int) -> (table: String, id: String, rev: Int) in (table: "market_offers", id: d.id, rev: r) })
        var undone = false
        let result: WriteResult = await actions.perform(spec, apply: { MBHaptics.play(.pressMain) }, undo: { undone = true })
        switch result {
        case .done:
            await finish(store, online, settles: true)
            return .done
        case .rolledBack(let voice):
            await refresh(online)
            return undone ? .answered : .refused(voice.text)
        case .pending:
            return .answered
        }
    }

    func withdraw(_ d: MarketDeal, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await dealWrite(d, op: "market_withdraw", args: ["deal": .string(d.id)], label: "Withdraw request", store: store, online: online)
    }

    func answer(_ d: MarketDeal, accept: Bool, store: GameStore, online: OnlineSession) async -> MarketWrite {
        if accept, let e = store.engine {
            let need: Double = e.internalAmount(d.specialPrice ?? d.price, currency: d.currency) - e.inventoryHeld(dealID: d.id)
            if need > 0, e.state.cash < need { return .refused("You do not have the cash for this.") }
        }
        return await dealWrite(d, op: "market_answer", args: ["deal": .string(d.id), "accept": .bool(accept)], label: "Answer " + d.otherName, store: store, online: online)
    }

    func respond(_ d: MarketDeal, reply: MarketReply, price: Double?, store: GameStore, online: OnlineSession) async -> MarketWrite {
        var args: [String: JSONScalar] = ["deal": .string(d.id), "action": .string(reply.rawValue)]
        if let price { args["price"] = .number(price) }
        return await dealWrite(d, op: "market_respond", args: args, label: "Answer " + d.otherName, store: store, online: online)
    }

    func list(itemID: String, price: Double, store: GameStore, online: OnlineSession) async -> MarketWrite {
        guard let e = store.engine else { return .refused("Not ready.") }
        if let why = e.inventoryListingProblem(itemID: itemID) { return .refused(why) }
        guard let payload = e.inventoryListingPayload(itemID: itemID) else { return .refused("That item is gone.") }
        let key: String = actions.makeKey()
        let hold: String = "req-" + key
        let title: String = e.inventoryItems.first { (i: InventoryItem) -> Bool in i.id == itemID }?.title ?? payload["title"].string
        let row = PlayerListing(id: hold, sellerID: "me", sellerName: "You", sellerCode: nil, avatarColour: nil, avatarIcon: nil, sellerCountry: nil, sellerLevel: nil,
                                sellerOnline: true, sellerLastSeen: nil, kind: payload["kind"].string, title: title, item: payload, price: price, currency: e.homeCurrencyCode,
                                status: "active", postedAt: Date().timeIntervalSince1970, mine: true, offerUsed: false, myDeal: nil)
        var undone = false
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: "market_list", args: ["item": JSONScalar(payload), "price": .number(price), "currency": .string(e.homeCurrencyCode)],
                             label: "List " + title, scope: "listing:new:" + itemID, overlay: .insert, expect: nil, key: key)
        let result: WriteResult = await actions.perform(spec, apply: { [weak self] in
            MBHaptics.play(.pressMain)
            store.act { (g: inout GameEngine) in g.lockInventory(itemID: itemID, listingID: hold) }
            self?.sending.insert(hold)
            self?.state.listings.insert(row, at: 0)
        }, undo: { [weak self] in
            undone = true
            store.act { (g: inout GameEngine) in g.unlockInventory(itemID: itemID) }
            self?.drop(hold)
        })
        switch result {
        case .done(let answer):
            let listingID: String = answer.raw["id"].string
            if !listingID.isEmpty {
                store.act { (g: inout GameEngine) in
                    g.unlockInventory(itemID: itemID)
                    g.lockInventory(itemID: itemID, listingID: listingID)
                }
            }
            drop(hold)
            await refresh(online)
            return .done
        case .rolledBack(let voice):
            if undone { return .answered }
            store.act { (g: inout GameEngine) in g.unlockInventory(itemID: itemID) }
            drop(hold)
            return .refused(voice.text)
        case .pending:
            return .answered
        }
    }

    func cancel(_ l: PlayerListing, store: GameStore, online: OnlineSession) async -> MarketWrite {
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: "market_cancel", args: ["listing": .string(l.id)], label: "Take down " + l.title, scope: "listing:" + l.id,
                             overlay: .remove, expect: nil)
        var undone = false
        let result: WriteResult = await actions.perform(spec, apply: { [weak self] in
            MBHaptics.play(.pressMain)
            store.act { (g: inout GameEngine) in g.unlockInventory(itemID: l.itemID) }
            self?.state.listings.removeAll { (x: PlayerListing) -> Bool in x.id == l.id }
        }, undo: { [weak self] in
            undone = true
            store.act { (g: inout GameEngine) in g.lockInventory(itemID: l.itemID, listingID: l.id) }
            if let me = self { Task { await me.refresh(online) } }
        })
        switch result {
        case .done:
            await refresh(online)
            return .done
        case .rolledBack(let voice):
            return undone ? .answered : .refused(voice.text)
        case .pending:
            return .done
        }
    }
}

extension GameStore {
    func marketShort(_ v: Double, code: String) -> String {
        guard let e = engine, let cur = MBReceiptMoney.currency(code, self) else { return "" }
        return cur.compact(e.internalAmount(v, currency: code))
    }

    func marketDate() -> String {
        engine.map { (e: GameEngine) -> String in BrandMoney.dateText(week: e.state.week, day: 0) } ?? ""
    }
}

extension View {
    func marketBlocked(_ reason: String?, store: GameStore) -> some View {
        self
            .disabled(reason != nil)
            .overlay {
                if let reason {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            MBSound.play(.refuse)
                            store.show(reason, tone: "warn")
                        }
                }
            }
    }
}

struct MarketPriceField: View {
    var symbol: String
    @Binding var value: Double
    @State private var text = ""

    var body: some View {
        MBField(text: $text, prefix: symbol, isAmount: true)
            .onChange(of: text) { _, new in
                let cleaned: String = new.replacingOccurrences(of: ",", with: ".").filter { (c: Character) -> Bool in c.isNumber || c == "." }
                value = Double(cleaned) ?? 0
            }
            .onAppear { if value > 0, text.isEmpty { text = String(Int(saturating: value.rounded())) } }
    }
}

struct MarketSellerPick: Identifiable, Hashable {
    var id: String
    var name: String
}

struct MarketBusyLabel: View {
    var title: String
    var busy: Bool

    var body: some View {
        if busy { MBLoadingDots(color: MB.ink) } else { Text(title) }
    }
}

struct MarketAcceptBar: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var deal: MarketDeal
    var identifier: String

    var body: some View {
        if let e = store.engine {
            let special: Double = deal.specialPrice ?? deal.price
            let total: Double = e.internalAmount(special, currency: deal.currency)
            BrandPayBar(total: total, currencyCode: deal.currency, caption: deal.otherName + " made you a price", holdTitle: "Buy",
                        blockedReason: nil,
                        identifier: identifier, doneTitle: "Paying", pay: { await accept(deal, total) })
        }
    }

    @MainActor private func accept(_ d: MarketDeal, _ total: Double) async -> BrandPayResult {
        switch await model.answer(d, accept: true, store: store, online: online) {
        case .refused(let why): return .refused(why)
        case .answered: return .refused("")
        case .done: break
        }
        return .paid(MBReceiptSummary(id: "mk." + d.id, app: .marketplace, brand: "Marketplace",
                                      lines: [MBReceiptLine(id: d.id, name: d.title, amount: total)], total: total,
                                      totalCaption: "Paid to " + d.otherName, currencyCode: d.currency, dateText: store.marketDate(),
                                      reference: "MK-" + d.id, targetID: "mk-tab-sell"))
    }
}

struct PlayerDealSummary: Equatable {
    var listingID: String
    var title: String
    var seller: String
    var price: Double
    var symbol: String
    var offerUsed: Bool
    var moneyText: String
}

extension MBTalkRouter {
    static func playerDeal(_ d: PlayerDealSummary, thread: [MBChatMessage]) -> MBTalk {
        let party = MBTalkParty(name: d.seller, role: "Player seller",
                                player: MBTalkPlayer(colour: AvatarCatalog.colour(for: d.seller), seed: d.seller))
        var messages: [MBChatMessage] = thread
        if messages.isEmpty {
            messages.append(MBChatMessage(id: "mk-player-ask", kind: .offer, sender: party,
                                          offer: MBChatOffer(kindLine: "Asking price", amount: d.price, symbol: d.symbol)))
            if d.offerUsed {
                messages.append(MBChatMessage(id: "mk-player-used", kind: .system, text: "You have already made your one offer."))
            }
        }
        var options: [MBChatOption] = [
            MBChatOption(id: "mk-player-buy", title: "Buy now", consequence: d.moneyText + " is held until " + d.seller + " answers", role: .positive,
                         holds: true, identifier: "mk-player-buy"),
        ]
        if !d.offerUsed {
            options.append(MBChatOption(id: "mk-player-offer", title: "Make an offer", role: .neutral, identifier: "mk-player-offer"))
        }
        return MBTalk(id: "mk-player." + d.listingID, kind: .haggle, party: party, title: d.title, status: .needsAnswer, messages: messages,
                      options: options, allowsFreeText: false)
    }
}

struct PlayerDealChat: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var listing: PlayerListing
    var onClose: () -> Void

    @State private var offerValue: Double = 0
    @State private var lines = 0

    private var summary: PlayerDealSummary {
        PlayerDealSummary(listingID: listing.id, title: listing.title, seller: listing.sellerName, price: listing.price,
                          symbol: MBReceiptMoney.currency(listing.currency, store)?.country.currencySymbol ?? "", offerUsed: listing.offerUsed,
                          moneyText: store.marketShort(listing.price, code: listing.currency))
    }

    var body: some View {
        TalkScreen(talk: MBTalkRouter.playerDeal(summary, thread: []), sendTitle: "Send offer",
                   branch: TalkBranch(answer: { (o: MBChatOption) -> MBTalkStep? in answer(o) },
                                      select: { (_: TalkModel, term: String, choice: String) -> MBTalkStep? in choose(choice) },
                                      send: { (_: TalkModel) -> MBTalkStep? in sendOffer() },
                                      walkAway: { onClose() }, onBack: { onClose() }))
    }

    private func nextID(_ stem: String) -> String {
        lines += 1
        return "mk-player-\(stem)-\(lines)"
    }

    private static let shares: [Double] = [0.5, 0.6, 0.7, 0.8, 0.9]

    private func offerTerm() -> TalkTerm {
        let chosen: Double = Self.shares.first(where: { (f: Double) -> Bool in abs((listing.price * f).rounded() - offerValue) < 0.5 }) ?? 0.9
        return TalkTerm(id: "offer", label: "Your offer", choices: Self.shares.map { (f: Double) -> TalkChoice in
            TalkChoice(id: "share.\(Int(f * 100))", label: Figures.percent(f, decimals: 0), value: store.marketShort((listing.price * f).rounded(), code: listing.currency))
        }, selectedID: "share.\(Int(chosen * 100))")
    }

    private func choose(_ choice: String) -> MBTalkStep? {
        guard let percent = Int(choice.dropFirst(6)) else { return nil }
        offerValue = (listing.price * Double(percent) / 100).rounded()
        return MBTalkStep(messages: [], options: [], status: .needsAnswer, terms: [offerTerm()], sendTitle: "Send offer")
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        switch o.id {
        case "mk-player-buy":
            let l: PlayerListing = listing
            let text: String = "Request sent. \(store.marketShort(l.price, code: l.currency)) is held until \(l.sellerName) answers."
            return send(text) { await model.buy(l, store: store, online: online) }
        case "mk-player-offer":
            offerValue = (listing.price * 0.9).rounded()
            return MBTalkStep(messages: [
                MBChatMessage(id: nextID("note"), kind: .system, text: "You can make one offer. If \(listing.sellerName) does not answer, you cannot send another."),
            ], options: [], status: .needsAnswer, terms: [offerTerm()], sendTitle: "Send offer")
        default:
            return nil
        }
    }

    private func sendOffer() -> MBTalkStep? {
        let l: PlayerListing = listing
        let price: Double = offerValue.rounded()
        guard price > 0, price < l.price else {
            return MBTalkStep(messages: [MBChatMessage(id: nextID("sys"), kind: .system, text: "Offer less than the asking price.")],
                              options: [], status: .needsAnswer, terms: [offerTerm()], sendTitle: "Send offer")
        }
        let text: String = "Offer sent. \(store.marketShort(price, code: l.currency)) is held until \(l.sellerName) answers."
        return send(text) { await model.offer(l, price: price, store: store, online: online) }
    }

    private func send(_ success: String, _ work: @escaping () async -> MarketWrite) -> MBTalkStep {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show(success, tone: "good")
            case .answered:
                break
            }
        }
        onClose()
        return MBTalkStep(messages: [MBChatMessage(id: nextID("sys"), kind: .system, text: "Sending your request")], options: [], status: .waiting)
    }
}

struct MarketDealsView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var open: (MarketDeal, Bool) -> Void
    @Environment(\.mbMotion) private var motion

    var body: some View {
        MBScroll {
            if model.state.incoming.isEmpty && model.state.outgoing.isEmpty {
                MBEmptyState.nothingYet(title: "Requests you send and receive show up here.", action: nil)
            }
            LazyVStack(alignment: .leading, spacing: MB.Space.gutter) {
                if !model.state.incoming.isEmpty {
                    MarketSectionTitle(title: "Wants to buy from you")
                    ForEach(model.state.incoming) { (d: MarketDeal) in dealCard(d) }
                        .animation(MBMotion.enter, value: model.state.incoming.map(\.id))
                }
                if !model.state.outgoing.isEmpty {
                    MarketSectionTitle(title: "Your requests")
                    ForEach(model.state.outgoing) { (d: MarketDeal) in dealCard(d) }
                        .animation(MBMotion.enter, value: model.state.outgoing.map(\.id))
                }
            }
        }
        .refreshable { await model.refresh(online) }
        .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
        .onChange(of: model.state.incoming.map(\.id)) { (old: [String], new: [String]) in
            guard !old.isEmpty || model.loaded, !Set(new).subtracting(old).isEmpty else { return }
            MBHaptics.play(.tick)
            MBSound.play(.toast)
        }
        .accessibilityIdentifier("mk-deals")
    }

    private func run(_ success: String, tone: String = "n", _ work: @escaping () async -> MarketWrite) {
        Task { @MainActor in
            switch await work() {
            case .refused(let why):
                MBHaptics.play(.refuse)
                store.show(why, tone: "bad")
            case .done:
                store.show(success, tone: tone)
            case .answered:
                break
            }
        }
    }

    private func pill(_ d: MarketDeal) -> (text: String, state: MBStatusPill.State) {
        switch d.status {
        case "accepted": return (text: "Accepted", state: .ok)
        case "declined", "withdrawn": return (text: "Declined", state: .closed)
        case "discussing": return d.isBuyer ? (text: "Price offered", state: .tight) : (text: "Waiting for them", state: .live)
        default: return d.isBuyer ? (text: "Waiting for the seller", state: .live) : (text: "Price offered", state: .tight)
        }
    }

    private func dealCard(_ d: MarketDeal) -> some View {
        let shown: Double = d.finalPrice ?? d.specialPrice ?? d.price
        let amount: Double = store.engine.map { (e: GameEngine) -> Double in e.internalAmount(shown, currency: d.currency) } ?? shown
        let currency: Currency? = MBReceiptMoney.currency(d.currency, store)
        let status = pill(d)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            PlayerRow(identity: PlayerIdentity(id: d.otherName, name: d.otherName, isYou: false,
                                               face: .seeded(colour: AvatarCatalog.colour(for: d.otherName), seed: ArtLibrary.initials(d.otherName), look: nil))) {
                if d.otherOnline { MBStatusPill(text: "Online", state: .live) } else { MBStatusPill(text: "Offline", state: .closed) }
            }
            HStack(spacing: MB.Space.m) {
                MarketThumb(source: MarketPictures.deal(d, listings: model.listings), icon: .cart)
                Text(d.title).mbText(.name).lineLimit(2)
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if let currency { MBMoney(amount: amount, currency: currency, role: .cardFigure, kind: .cost) }
                Text("Asking " + store.marketShort(d.listingPrice, code: d.currency)).mbText(.caption)
                Spacer(minLength: 0)
                MBStatusPill(text: status.text, state: status.state)
            }
            actions(d)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .contentShape(Rectangle())
        .onTapGesture { open(d, false) }
        .accessibilityAction(named: "Open deal") { open(d, false) }
        .mbPending(model.sending.contains(d.id))
        .mbLivePulse(!d.isBuyer && d.status == "pending")
        .transition(motion.reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityIdentifier(d.isBuyer ? "mk-outgoing-\(d.id)" : "mk-incoming-\(d.id)")
    }

    @ViewBuilder private func actions(_ d: MarketDeal) -> some View {
        if !d.isBuyer && d.status == "pending" {
            Button("Accept") { open(d, true) }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .disabled(model.busy)
            HStack(spacing: MB.Space.s) {
                Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .frame(maxWidth: .infinity)
                    .disabled(model.busy)
                Button("Discuss") { open(d, false) }
                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                .frame(maxWidth: .infinity)
                .disabled(model.busy)
            }
        } else if d.isBuyer && d.status == "discussing" {
            MarketAcceptBar(model: model, deal: d, identifier: "mk-deal-accept-\(d.id)")
            Button { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } } label: {
                MarketBusyLabel(title: "No thanks", busy: model.busy)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(model.busy)
        } else if d.isBuyer && d.isOpen {
            Button { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } } label: {
                MarketBusyLabel(title: "Withdraw", busy: model.busy)
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .small))
            .disabled(model.busy)
        }
    }
}

struct MarketSellView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var onSell: (TradeSheet) -> Void
    var onOpenItem: (String) -> Void

    @State private var pending: PendingAction? = nil

    var body: some View {
        if let e = store.engine {
            let summary = store.summary("trade.sell") { TradeSellSummary.make($0) }
            let items: [InventoryItem] = e.inventoryItems
            let pieces: [Luxury.Piece] = Luxury.pieces(e.state).filter { (p: Luxury.Piece) -> Bool in p.companyID == 0 && e.luxurySaleProblem(pieceID: p.id) == nil }
            let nothing: Bool = MachineLeases.leased(e.state).isEmpty && (summary?.machines.isEmpty ?? true) && (summary?.properties.isEmpty ?? true) && (summary?.businesses.isEmpty ?? true) && items.isEmpty && pieces.isEmpty
            MBScroll {
                MarketHeadline(label: "You can sell", figure: sellWords(sellCount(summary, items, pieces)))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("mk-sell")
                if nothing {
                    MBEmptyState(drawing: .emptyMarketplace, title: "Nothing to sell yet. Buy something here, or move a vehicle or machine in from a company.", action: nil)
                        .frame(maxWidth: .infinity, minHeight: 320)
                        .accessibilityIdentifier("empty-marketplace")
                }
                TradeMachinesSection(sell: { (ref: AssetRef) in onSell(.sell(.machine(ref))) })
                TradeLeasedMachinesSection()
                LookSellSection()
                TradeSellPicker(includeMachines: false, choose: { (t: TradeSellTarget) in onSell(.sell(t)) })
                if !items.isEmpty || !pieces.isEmpty { ownedPanel(e, items, pieces) }
            }
            .refreshable { await model.refresh(online) }
            .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
            .mbConfirm($pending)
        }
    }

    private func sellWords(_ n: Int) -> String {
        n == 0 ? "Nothing yet" : (n == 1 ? "1 thing" : "\(n) things")
    }

    private func sellCount(_ s: TradeSellSummary?, _ items: [InventoryItem], _ pieces: [Luxury.Piece]) -> Int {
        (s?.machines.count ?? 0) + (s?.properties.count ?? 0) + (s?.businesses.count ?? 0) + items.count + pieces.count
    }

    private func ownedPanel(_ e: GameEngine, _ items: [InventoryItem], _ pieces: [Luxury.Piece]) -> some View {
        MBCardSection("Items you own") {
            MBRowStack {
                ForEach(items) { (i: InventoryItem) in inventoryRow(e, i) }
                ForEach(pieces) { (p: Luxury.Piece) in vaultRow(e, p) }
            }
        }
    }

    private func inventoryRow(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let photo: ArtSource? = MarketPhoto.player(kind: i.kind, family: i.family, ref: i.ref, seed: i.id, title: i.title)
        return Button {
            MBHaptics.play(.tick)
            onOpenItem(i.id)
        } label: {
            MBRow(title: i.title, subtitle: statusText(i), chevron: true, leading: {
                ArtImage(source: photo, size: CGSize(width: 56, height: 44), shape: .rounded(0.22)) {
                    MBIconView(.cart, size: 18, color: MB.inkFaint)
                }
            }, trailing: {
                MBMoney(amount: i.value, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
            })
            .leadingPicture()
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("mk-inv-\(i.id)")
    }

    private func vaultRow(_ e: GameEngine, _ p: Luxury.Piece) -> some View {
        Button {
            MBHaptics.play(.tick)
            askMove(p)
        } label: {
            MBRow(title: p.item.name, subtitle: "In your vault", chevron: true, leading: {
                ArtImage(source: ArtLibrary.luxurySource(itemID: p.item.id), size: CGSize(width: 44, height: 44), shape: .rounded(10)) {
                    MBIconView(.diamond, size: 18, color: MB.inkFaint)
                }
            }, trailing: {
                MBMoney(amount: p.value, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
            })
            .leadingPicture(width: 44)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("mk-vault-\(p.id)")
    }

    private func statusText(_ i: InventoryItem) -> String {
        if i.isListed { return "For sale" }
        if i.inRepair { return "In repair" }
        return ListingFormat.condition(i.cond)
    }

    private func askMove(_ p: Luxury.Piece) {
        pending = PendingAction(title: "Move \(p.item.name) to your inventory?", message: "It leaves your vault so you can list it.", button: "Move it") {
            let before: Set<String> = Set((store.engine?.inventoryItems ?? []).map { (i: InventoryItem) -> String in i.id })
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.moveLuxuryToInventory(pieceID: p.id) }
            if let why = r?.reason { store.show(why, tone: "bad"); return }
            if let made = store.engine?.inventoryItems.first(where: { (i: InventoryItem) -> Bool in !before.contains(i.id) }) { onOpenItem(made.id) }
        }
    }
}

struct InventoryItemPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @Environment(\.mbPalette) private var palette
    @ObservedObject var model: PlayerMarketModel
    var itemID: String

    @State private var listing = false
    @State private var pending: PendingAction? = nil

    var body: some View {
        if let e = store.engine, let i = e.inventoryItem(itemID) {
            MBScroll {
                MarketHero(source: MarketPhoto.player(kind: i.kind, family: i.family, ref: i.ref, seed: i.id, title: i.title), fallbackIcon: .cart)
                    .overlay(alignment: .bottomTrailing) {
                        if i.inRepair { MBStatusPill(text: "At the garage", state: .tight, overPicture: true).padding(MB.Space.m) }
                    }
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    Text(i.title).marketSerif(28).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    MBMoney(amount: i.value, currency: e.homeCurrency, role: .heroFigure, kind: .amount, countsUp: true)
                    VStack(spacing: MB.Space.xs) {
                        ForEach(Array(facts(e, i).enumerated()), id: \.offset) { (_: Int, f: (label: String, value: String)) in
                            MBRow(title: f.label) { Text(f.value).mbText(.rowFigure) }
                        }
                    }
                    .mbCard()
                    repairSection(e, i)
                    stockSection(e, i)
                }
            }
            .accessibilityIdentifier("mk-inventory-item")
            .mbConfirm($pending)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions(e, i) }
            .navigationDestination(isPresented: $listing) {
                InventoryListPage(model: model, itemID: itemID, onSend: { listing = false }, onListed: { dismiss() })
                    .environment(store)
                    .environment(online)
                    .mbPhoneStyle(PhoneApp.marketplace.look)
            }
        } else {
            MBEmptyState.nothingFound(title: "That item is gone.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func facts(_ e: GameEngine, _ i: InventoryItem) -> [(label: String, value: String)] {
        var f: [(label: String, value: String)] = [(label: "Condition", value: ListingFormat.condition(i.cond)), (label: "Paid", value: store.compact(i.paid))]
        if i.age > 0 { f.append((label: "Age", value: "\(Figures.counted(i.age, "year", "years"))")) }
        if i.km > 0 { f.append((label: "Distance", value: "\(i.km.whole) km")) }
        return f
    }

    @ViewBuilder private func repairSection(_ e: GameEngine, _ i: InventoryItem) -> some View {
        if !i.inRepair && i.isFree && !i.luxury {
            let offers: [InventoryRepairOffer] = e.inventoryRepairOffers(itemID: i.id)
            if !offers.isEmpty {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Repair").mbText(.name)
                    Text("Raises its condition and what it is worth.").mbText(.caption)
                    VStack(spacing: MB.Space.xs) {
                        ForEach(offers) { (o: InventoryRepairOffer) in
                            Button { askRepair(i, o) } label: {
                                MBRow(title: o.shopName, subtitle: "\(o.weeks.weeksText) \u{00B7} worth \(store.compact(o.valueGain)) more") {
                                    MBMoney(amount: o.price, currency: e.homeCurrency, role: .rowFigure, kind: .cost)
                                }
                            }
                            .buttonStyle(MBPressStyle())
                        }
                    }
                    .mbCard()
                }
            }
        }
    }

    private func askRepair(_ i: InventoryItem, _ o: InventoryRepairOffer) {
        pending = PendingAction(title: "Repair", message: "\(o.shopName) repairs it in \(Figures.counted(o.weeks, "week", "weeks")) for \(store.compact(o.price)). It should be worth about \(store.compact(o.valueGain)) more.",
                                button: "Repair", amount: o.price) {
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.startInventoryRepair(itemID: i.id, shopID: o.shopID) }
            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("Off to \(o.shopName) for \(Figures.counted(o.weeks, "week", "weeks")).", tone: "good") }
        }
    }

    @ViewBuilder private func stockSection(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let dealers: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive && c.type == UsedCarDealer.tradeID && e.inventoryStockProblem(itemID: i.id, companyID: c.id) == nil }
        if i.isFree && i.canMoveToCompany && !dealers.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Sell through your dealership").mbText(.name)
                Text("The dealership buys it at what you paid and sells it to customers.").mbText(.caption)
                ForEach(dealers) { (c: Company) in
                    Button(c.name) {
                        pending = PendingAction(title: "Stock \(i.title) at \(c.name)?", message: "The dealership buys it at what you paid and sells it to customers.", button: "Stock it") {
                            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.stockInventoryItem(itemID: i.id, companyID: c.id) }
                            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is on the lot at \(c.name).", tone: "good"); dismiss() }
                        }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                }
            }
        }
    }

    @ViewBuilder private func actions(_ e: GameEngine, _ i: InventoryItem) -> some View {
        VStack(spacing: MB.Space.s) {
            if i.isFree {
                Button("List for sale") {
                    MBHaptics.play(.tick)
                    listing = true
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-list-item")
                if i.luxury && e.inventoryCanKeepLuxury(itemID: i.id) {
                    Button("Keep it") {
                        pending = PendingAction(title: "Keep \(i.title)?", message: "It goes back into your vault.", button: "Keep it") {
                            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.keepInventoryLuxury(itemID: i.id) }
                            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is back in your vault.", tone: "good"); dismiss() }
                        }
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                }
            } else if i.isListed {
                Text("It is for sale. Take it down from the Sell tab to change it.").mbText(.caption)
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(palette.ground)
    }
}

struct InventoryListPage: View {
    @ObservedObject var model: PlayerMarketModel
    var itemID: String
    var onSend: () -> Void
    var onListed: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var price: Double = 0

    var body: some View {
        MBTaskPage(title: "List for sale", subtitle: "Marketplace") {
            if let e = store.engine, let i = e.inventoryItem(itemID) { form(e, i) }
        }
        .onAppear {
            guard price == 0, let e = store.engine else { return }
            price = e.serverAmount(e.inventorySuggestedPrice(itemID: itemID), currency: e.homeCurrencyCode).rounded()
        }
    }

    private func form(_ e: GameEngine, _ i: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Buyers see the item and how it looks. You can take the listing down any time.").mbText(.body).fixedSize(horizontal: false, vertical: true)
            AveragePriceLine(read: e.averagePrice(luxury: i.ref), money: { (v: Double) -> String in e.homeCurrency.compact(v) })
            MarketPriceField(symbol: e.homeCurrency.country.currencySymbol, value: $price)
            Button("List it") {
                onSend()
                let p: Double = price
                Task { @MainActor in
                    switch await model.list(itemID: i.id, price: p, store: store, online: online) {
                    case .refused(let why):
                        MBHaptics.play(.refuse)
                        store.show(why, tone: "bad")
                    case .done:
                        store.show("\(i.title) is for sale.", tone: "good")
                        onListed()
                    case .answered:
                        break
                    }
                }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .marketBlocked(price <= 0 ? "Enter a price above zero." : nil, store: store)
        }
        .padding(MB.Space.page)
    }
}
