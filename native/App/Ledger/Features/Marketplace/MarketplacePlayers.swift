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
