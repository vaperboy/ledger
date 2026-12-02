import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation
import OnlineLogic

enum ListingFormat {
    static func money(_ v: Double, _ code: String) -> String {
        let n: String = v.formatted(.number.grouping(.automatic).precision(.fractionLength(0)))
        return n + " " + code
    }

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
        if km > 0 { parts.append("\(km.formatted()) km") }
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
    @Published var listings: [PlayerListing] = []
    @Published var state: MarketState = .empty
    @Published var loaded = false
    @Published var loadFailed = false
    @Published var busy = false
    @Published var sending: Set<String> = []
    @Published var soldAway: Set<String> = []

    var openDeals: Int { state.incoming.filter { (d: MarketDeal) -> Bool in d.isOpen }.count + state.outgoing.filter { (d: MarketDeal) -> Bool in d.status == "discussing" }.count }

    private var actions: OnlineActions { OnlineActions.shared }

    func refresh(_ online: OnlineSession) async {
        guard online.isSignedIn else { listings = []; state = .empty; loaded = true; return }
        var failed = false
        let before: Set<String> = Set(listings.filter { (l: PlayerListing) -> Bool in l.status == "active" && !l.mine }.map(\.id))
        do {
            let fresh: [PlayerListing] = try await online.service.marketBrowse(kind: nil)
            soldAway.formUnion(fresh.filter { (l: PlayerListing) -> Bool in l.status == "sold" && before.contains(l.id) }.map(\.id))
            listings = fresh
        } catch { failed = true }
        do {
            let mine: MarketState = try await online.service.marketMine()
            let waitingListings: [PlayerListing] = state.listings.filter { (l: PlayerListing) -> Bool in sending.contains(l.id) }
            let waitingDeals: [MarketDeal] = state.outgoing.filter { (d: MarketDeal) -> Bool in sending.contains(d.id) }
            state = MarketState(listings: waitingListings + mine.listings, incoming: mine.incoming, outgoing: waitingDeals + mine.outgoing)
        } catch { failed = true }
        loadFailed = failed
        loaded = true
    }

    private func finish(_ store: GameStore, _ online: OnlineSession) async {
        await online.syncWorld(store: store)
        await refresh(online)
    }

    func buy(_ l: PlayerListing, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await request(l, op: "market_buy", price: l.price, args: ["p_listing": .string(l.id)], store: store, online: online)
    }

    func offer(_ l: PlayerListing, price: Double, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await request(l, op: "market_offer", price: price, args: ["p_listing": .string(l.id), "p_price": .number(price)], store: store, online: online)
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
        let spec = WriteSpec(op: op, args: args, label: label, scope: "deal:new:" + l.id, overlay: .insert, needsLiveLink: true, timeToLive: nil,
                             expect: l.rev.map { (r: Int) -> (table: String, id: String, rev: Int) in (table: "market_listings", id: l.id, rev: r) }, key: key)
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
            await finish(store, online)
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
        let spec = WriteSpec(op: op, args: args, label: label, scope: "deal:" + d.id, overlay: nil, needsLiveLink: true, timeToLive: nil,
                             expect: d.rev.map { (r: Int) -> (table: String, id: String, rev: Int) in (table: "market_offers", id: d.id, rev: r) })
        var undone = false
        let result: WriteResult = await actions.perform(spec, apply: { MBHaptics.play(.pressMain) }, undo: { undone = true })
        switch result {
        case .done:
            await finish(store, online)
            return .done
        case .rolledBack(let voice):
            await refresh(online)
            return undone ? .answered : .refused(voice.text)
        case .pending:
            return .answered
        }
    }

    func withdraw(_ d: MarketDeal, store: GameStore, online: OnlineSession) async -> MarketWrite {
        await dealWrite(d, op: "market_withdraw", args: ["p_deal": .string(d.id)], label: "Withdraw request", store: store, online: online)
    }

    func answer(_ d: MarketDeal, accept: Bool, store: GameStore, online: OnlineSession) async -> MarketWrite {
        if accept, let e = store.engine {
            let need: Double = e.internalAmount(d.specialPrice ?? d.price, currency: d.currency) - e.inventoryHeld(dealID: d.id)
            if need > 0, e.state.cash < need { return .refused("You do not have the cash for this.") }
        }
        return await dealWrite(d, op: "market_answer", args: ["p_deal": .string(d.id), "p_accept": .bool(accept)], label: "Answer " + d.otherName, store: store, online: online)
    }

    func respond(_ d: MarketDeal, reply: MarketReply, price: Double?, store: GameStore, online: OnlineSession) async -> MarketWrite {
        var args: [String: JSONScalar] = ["p_deal": .string(d.id), "p_action": .string(reply.rawValue)]
        if let price { args["p_price"] = .number(price) }
        return await dealWrite(d, op: "market_respond", args: args, label: "Answer " + d.otherName, store: store, online: online)
    }

    func list(itemID: String, price: Double, store: GameStore, online: OnlineSession) async -> MarketWrite {
        guard let e = store.engine else { return .refused("Not ready.") }
        if let why = e.inventoryListingProblem(itemID: itemID) { return .refused(why) }
        guard let payload = e.inventoryListingPayload(itemID: itemID),
              let encoded = try? JSONEncoder().encode(payload), let item = String(data: encoded, encoding: .utf8) else { return .refused("That item is gone.") }
        let key: String = actions.makeKey()
        let hold: String = "req-" + key
        let title: String = e.inventoryItems.first { (i: InventoryItem) -> Bool in i.id == itemID }?.title ?? payload["title"].string
        let row = PlayerListing(id: hold, sellerID: "me", sellerName: "You", sellerCode: nil, avatarColour: nil, avatarIcon: nil, sellerCountry: nil, sellerLevel: nil,
                                sellerOnline: true, sellerLastSeen: nil, kind: payload["kind"].string, title: title, item: payload, price: price, currency: e.homeCurrencyCode,
                                status: "active", postedAt: Date().timeIntervalSince1970, mine: true, offerUsed: false, myDeal: nil)
        var undone = false
        busy = true
        defer { busy = false }
        let spec = WriteSpec(op: "market_list", args: ["p_item": .string(item), "p_price": .number(price), "p_currency": .string(e.homeCurrencyCode)],
                             label: "List " + title, scope: "listing:new:" + itemID, overlay: .insert, needsLiveLink: true, timeToLive: nil, expect: nil, key: key)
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
        let spec = WriteSpec(op: "market_cancel", args: ["p_listing": .string(l.id)], label: "Take down " + l.title, scope: "listing:" + l.id,
                             overlay: .remove, needsLiveLink: false, timeToLive: 3600, expect: nil)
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
        return cur.short(e.internalAmount(v, currency: code)).tidyMoney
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

struct MarketSellerPick: Identifiable, Equatable {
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
            BrandPayBar(total: total, currencyCode: deal.currency, caption: deal.otherName + " made you a price", holdTitle: "Hold to buy",
                        blockedReason: nil, askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: e.homeCurrency),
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
        let party = MBTalkParty(name: d.seller, role: "Player seller")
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
        MBChatScreen(talk: MBTalkRouter.playerDeal(summary, thread: []), onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) },
                     onBack: { onClose() }, onPayChange: { (_: String, v: Double) in offerValue = v })
    }

    private func nextID(_ stem: String) -> String {
        lines += 1
        return "mk-player-\(stem)-\(lines)"
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        switch o.id {
        case "mk-player-buy":
            let l: PlayerListing = listing
            let text: String = "Request sent. \(store.marketShort(l.price, code: l.currency)) is held until \(l.sellerName) answers."
            return send(text) { await model.buy(l, store: store, online: online) }
        case "mk-player-offer":
            let start: Double = (listing.price * 0.9).rounded()
            offerValue = start
            let track = MBPayTrackModel(theirAsk: listing.price, yourOffer: start, range: (listing.price * 0.1)...listing.price,
                                        currency: summary.symbol)
            return MBTalkStep(messages: [
                MBChatMessage(id: nextID("note"), kind: .system, text: "You can make one offer. If \(listing.sellerName) does not answer, you cannot send another."),
                MBChatMessage(id: nextID("track"), kind: .payTrack, payTrack: track),
            ], options: [MBChatOption(id: "mk-player-send", title: "Send offer", role: .positive, identifier: "mk-player-send")], status: .needsAnswer)
        case "mk-player-send":
            let l: PlayerListing = listing
            let price: Double = offerValue.rounded()
            guard price > 0, price < l.price else {
                return MBTalkStep(messages: [MBChatMessage(id: nextID("sys"), kind: .system, text: "Offer less than the asking price.")],
                                  options: [MBChatOption(id: "mk-player-send", title: "Send offer", role: .positive, identifier: "mk-player-send")],
                                  status: .needsAnswer)
            }
            let text: String = "Offer sent. \(store.marketShort(price, code: l.currency)) is held until \(l.sellerName) answers."
            return send(text) { await model.offer(l, price: price, store: store, online: online) }
        default:
            return nil
        }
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

struct PlayerListingPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var listingID: String
    var namespace: Namespace.ID
    var onClose: () -> Void

    @State private var talking = false
    @State private var profile: MarketSellerPick? = nil
    @State private var pending: PendingAction? = nil

    private var listing: PlayerListing? { model.listings.first { (l: PlayerListing) -> Bool in l.id == listingID } }

    var body: some View {
        Group {
            if let l = listing {
                content(l)
            } else {
                MBEmptyState.nothingFound(title: "This listing is gone.", actionTitle: "Back", action: { onClose() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .mbConfirm($pending)
        .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
    }

    private func content(_ l: PlayerListing) -> some View {
        let item: JSONValue = l.item
        let cond: Double = item["seen"].isNull ? item["cond"].double : item["seen"].double
        var facts: [(label: String, value: String)] = [(label: "Condition", value: ListingFormat.condition(cond))]
        if item["age"].int > 0 { facts.append((label: "Age", value: "\(item["age"].int) years")) }
        if item["km"].int > 0 { facts.append((label: "Distance", value: "\(item["km"].int.formatted()) km")) }
        let currency: Currency? = MBReceiptMoney.currency(l.currency, store)
        let amount: Double = store.engine.map { (e: GameEngine) -> Double in e.internalAmount(l.price, currency: l.currency) } ?? l.price
        let photo: ArtSource? = MarketPhoto.source(family: l.family, art: "", seed: l.itemID)
        return MBScroll {
            ZStack(alignment: .topLeading) {
                BrandHero(source: photo, photoID: "mk-photo-" + l.id, namespace: namespace, fallbackIcon: .cart)
                MBRoundButton(icon: .back, label: "Back", size: 32) { onClose() }.padding(MB.Space.m)
            }
            .overlay(alignment: .bottomTrailing) {
                MBStatusPill(text: ListingFormat.condition(cond), state: .ok, overPicture: true).padding(MB.Space.m)
            }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack(spacing: MB.Space.s) {
                    Text(l.title).mbText(.screenTitle).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    MBPill(text: l.kind.capitalized, direction: .flat)
                    Spacer(minLength: 0)
                    if l.status == "sold" { MBStatusPill(text: "Sold", state: .closed).mbLivePulse(model.soldAway.contains(l.id)) }
                }
                .mbStagger(0)
                HStack(spacing: MB.Space.gutter) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Price").mbText(.micro)
                        if let currency { MBMoney(amount: amount, currency: currency, role: .cardFigure, kind: .cost) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
                    .mbWell()
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Posted").mbText(.micro)
                        Text(ListingFormat.posted(l.postedAt)).mbText(.cardFigure)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MB.Space.m)
                    .mbWell()
                }
                .mbStagger(1)
                VStack(spacing: MB.Space.xs) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { (_: Int, f: (label: String, value: String)) in
                        MBRow(title: f.label) { Text(f.value).mbText(.rowFigure) }
                    }
                }
                .padding(.vertical, MB.Space.s)
                .mbCard()
                .mbStagger(2)
                sellerCard(l).mbStagger(3)
                if let d = l.openDeal { dealNote(d).mbStagger(4) }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("mk-player-listing")
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(l) }
        .mbSheet(item: $profile, detent: .full) { (p: MarketSellerPick) in
            PlayerProfileView(playerID: p.id, knownName: p.name).environment(store)
        }
        .navigationDestination(isPresented: $talking) {
            PlayerDealChat(model: model, listing: l, onClose: { talking = false })
                .environment(store)
                .environment(online)
        }
    }

    @ViewBuilder private func sellerCard(_ l: PlayerListing) -> some View {
        let card = HStack(spacing: MB.Space.m) {
            PlayerAvatar(colour: l.avatarColour ?? AvatarCatalog.colour(for: l.sellerName), size: 40, seed: ArtLibrary.initials(l.sellerName))
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(l.sellerName).mbText(.name).lineLimit(1)
                if l.sellerOnline {
                    MBStatusPill(text: "Online", state: .live)
                } else {
                    MBStatusPill(text: ListingFormat.lastSeen(l.sellerLastSeen, online: false), state: .closed)
                }
            }
            Spacer(minLength: 0)
            if let lv = l.sellerLevel { Text("Level \(lv)").mbText(.caption) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        if l.mine {
            card
        } else {
            Button {
                MBHaptics.play(.tick)
                profile = MarketSellerPick(id: l.sellerID, name: l.sellerName)
            } label: { card }
                .buttonStyle(MBPressStyle())
                .accessibilityIdentifier("mk-seller-card")
        }
    }

    private func dealNote(_ d: MarketDeal) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Your request").mbText(.name)
            Text(d.statusText).mbText(.bodyStrong)
            if d.status == "discussing", let sp = d.specialPrice {
                Text("\(d.otherName) will sell it to you for \(store.marketShort(sp, code: d.currency)).").mbText(.body)
            } else {
                Text("The money is held until \(d.otherName) answers. You get it back if the deal does not go through.").mbText(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard()
    }

    @ViewBuilder private func actionBar(_ l: PlayerListing) -> some View {
        VStack(spacing: MB.Space.s) {
            if l.mine {
                Text("This is your listing.").mbText(.caption)
            } else if let d = l.openDeal {
                if d.status == "discussing" {
                    MarketAcceptBar(model: model, deal: d, identifier: "mk-player-accept")
                    Button { run("Not buying it.") { await model.answer(d, accept: false, store: store, online: online) } } label: {
                        MarketBusyLabel(title: "No thanks", busy: model.busy)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(model.busy)
                    .accessibilityIdentifier("mk-player-decline")
                } else {
                    Button { run("Request withdrawn. Your money is back.") { await model.withdraw(d, store: store, online: online) } } label: {
                        MarketBusyLabel(title: "Withdraw request", busy: model.busy)
                    }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .disabled(model.busy)
                    .accessibilityIdentifier("mk-player-withdraw")
                }
            } else {
                Button("Talk to \(l.sellerName)") {
                    MBHaptics.play(.tick)
                    talking = true
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-player-talk")
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(MB.ground)
    }

    private func run(_ success: String, _ work: @escaping () async -> MarketWrite) {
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
    }
}

struct MarketDealsView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    @Environment(\.mbMotion) private var motion
    @State private var discussing: MarketDeal? = nil
    @State private var special: Double = 0

    var body: some View {
        MBScroll {
            if model.state.incoming.isEmpty && model.state.outgoing.isEmpty {
                MBEmptyState.nothingYet(title: "Requests you send and receive show up here.", action: nil)
            }
            LazyVStack(alignment: .leading, spacing: MB.Space.gutter) {
                if !model.state.incoming.isEmpty {
                    Text("Wants to buy from you").mbText(.name)
                    ForEach(model.state.incoming) { (d: MarketDeal) in dealCard(d) }
                        .animation(MBMotion.enter, value: model.state.incoming.map(\.id))
                }
                if !model.state.outgoing.isEmpty {
                    Text("Your requests").mbText(.name)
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
        .mbSheet(item: $discussing, title: { _ in "Lower the price" }, detent: .fit) { (d: MarketDeal) in
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text("Set a price just for \(d.otherName). They can take it or leave it.").mbText(.body).fixedSize(horizontal: false, vertical: true)
                MarketPriceField(symbol: MBReceiptMoney.currency(d.currency, store)?.country.currencySymbol ?? "", value: $special)
                Button("Send price") {
                    discussing = nil
                    let p: Double = special
                    run("Price sent to \(d.otherName).") { await model.respond(d, reply: .discuss, price: p, store: store, online: online) }
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .marketBlocked(special <= 0 || special >= d.listingPrice ? "Enter a price below the asking price." : nil, store: store)
            }
            .padding(MB.Space.page)
        }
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
            HStack(spacing: MB.Space.s) {
                PlayerAvatar(colour: AvatarCatalog.colour(for: d.otherName), size: 28, seed: ArtLibrary.initials(d.otherName))
                Text(d.otherName).mbText(.name).lineLimit(1)
                if d.otherOnline { MBStatusPill(text: "Online", state: .live) } else { MBStatusPill(text: "Offline", state: .closed) }
                Spacer(minLength: 0)
            }
            Text(d.title).mbText(.name).lineLimit(2)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                if let currency { MBMoney(amount: amount, currency: currency, role: .cardFigure, kind: .cost) }
                Text("Asking " + store.marketShort(d.listingPrice, code: d.currency)).mbText(.caption)
                Spacer(minLength: 0)
                MBStatusPill(text: status.text, state: status.state)
            }
            actions(d)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .mbPending(model.sending.contains(d.id))
        .mbLivePulse(!d.isBuyer && d.status == "pending")
        .transition(motion.reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
        .accessibilityIdentifier(d.isBuyer ? "mk-outgoing-\(d.id)" : "mk-incoming-\(d.id)")
    }

    @ViewBuilder private func actions(_ d: MarketDeal) -> some View {
        if !d.isBuyer && d.status == "pending" {
            Button("Accept") {
                run("Sold to \(d.otherName) for \(store.marketShort(d.price, code: d.currency)).", tone: "good") { await model.respond(d, reply: .accept, price: nil, store: store, online: online) }
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .disabled(model.busy)
            HStack(spacing: MB.Space.s) {
                Button("Decline") { run("Declined.") { await model.respond(d, reply: .decline, price: nil, store: store, online: online) } }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .frame(maxWidth: .infinity)
                    .disabled(model.busy)
                Button("Discuss") {
                    special = (d.listingPrice * 0.95).rounded()
                    discussing = d
                }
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
    var gold: Int
    var onChoose: () -> Void
    var onOpenItem: (String) -> Void

    @State private var pending: PendingAction? = nil

    var body: some View {
        if let e = store.engine {
            MBScroll {
                goldCard
                listings(e)
                inventory(e)
            }
            .refreshable { await model.refresh(online) }
            .mbLive(topics: [.market], screen: .marketOrExchange) { await model.refresh(online) }
            .accessibilityIdentifier("mk-sell")
            .mbConfirm($pending)
        }
    }

    private var goldCard: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("List an item").mbText(.name)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Gold").mbText(.caption)
                Text(gold.formatted()).mbText(.rowFigure)
            }
            .accessibilityElement(children: .combine)
            Button("Choose an item") {
                MBHaptics.play(.tick)
                onChoose()
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("mk-new-listing")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }

    @ViewBuilder private func listings(_ e: GameEngine) -> some View {
        let mine: [PlayerListing] = model.state.listings.filter { (l: PlayerListing) -> Bool in l.status == "active" }
        if !mine.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("For sale").mbText(.name)
                VStack(spacing: MB.Space.xs) {
                    ForEach(mine) { (l: PlayerListing) in
                        MBRow(title: l.title, subtitle: store.marketShort(l.price, code: l.currency)) {
                            Button("Take down") { askTakeDown(l) }
                                .buttonStyle(MBSecondaryButtonStyle(size: .small))
                                .disabled(model.sending.contains(l.id))
                                .accessibilityIdentifier("mk-take-down-\(l.id)")
                        }
                        .mbPending(model.sending.contains(l.id))
                        .transition(.opacity)
                    }
                }
                .padding(.vertical, MB.Space.s)
                .mbCard(lift: .flat)
                .animation(MBMotion.exit, value: mine.map { (l: PlayerListing) -> String in l.id })
            }
        }
    }

    private func askTakeDown(_ l: PlayerListing) {
        pending = PendingAction(title: "Take down", message: "The item goes back to your inventory. Open requests on it are closed and the money goes back to the buyers.", button: "Take down") {
            Task { @MainActor in
                switch await model.cancel(l, store: store, online: online) {
                case .refused(let why):
                    MBHaptics.play(.refuse)
                    store.show(why, tone: "bad")
                case .done:
                    store.show("Taken down. It is back in your inventory.", tone: "n")
                case .answered:
                    break
                }
            }
        }
    }

    @ViewBuilder private func inventory(_ e: GameEngine) -> some View {
        let items: [InventoryItem] = e.inventoryItems
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack {
                Text("Inventory").mbText(.name)
                Spacer(minLength: MB.Space.s)
                if !items.isEmpty {
                    MBMoney(amount: e.inventoryWorth, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
                }
            }
            Text("Things you own and can sell, repair or keep.").mbText(.caption)
            if items.isEmpty {
                MBEmptyState(drawing: .emptyMarketplace, title: "Buy something here, or move a vehicle or machine in from a company.", action: nil)
                    .frame(maxWidth: .infinity, minHeight: 360)
                    .padding(.top, MB.Space.xxl)
                    .accessibilityIdentifier("empty-marketplace")
            } else {
                LazyVStack(spacing: MB.Space.xs) {
                    ForEach(items) { (i: InventoryItem) in inventoryRow(e, i) }
                }
                .padding(.vertical, MB.Space.s)
                .mbCard(lift: .flat)
            }
        }
    }

    private func inventoryRow(_ e: GameEngine, _ i: InventoryItem) -> some View {
        let photo: ArtSource? = MarketPhoto.source(family: i.family, art: "", seed: i.id)
        return Button {
            MBHaptics.play(.tick)
            onOpenItem(i.id)
        } label: {
            MBRow(title: i.title, subtitle: statusText(i), leading: {
                ArtImage(source: photo, size: CGSize(width: 36, height: 36), shape: .rounded(8)) {
                    MBIconView(.cart, size: 16, color: MB.inkFaint)
                }
            }, trailing: {
                MBMoney(amount: i.value, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
            })
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("mk-inv-\(i.id)")
    }

    private func statusText(_ i: InventoryItem) -> String {
        if i.isListed { return "For sale" }
        if i.inRepair { return "In repair" }
        return ListingFormat.condition(i.cond)
    }
}

struct MarketPickItemSheet: View {
    @Environment(GameStore.self) var store
    @ObservedObject var model: PlayerMarketModel
    var onPick: (String) -> Void

    @State private var pending: PendingAction? = nil

    private let columns: [GridItem] = [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible(), spacing: MB.Space.gutter)]

    var body: some View {
        let e: GameEngine? = store.engine
        let free: [InventoryItem] = (e?.inventoryItems ?? []).filter { (i: InventoryItem) -> Bool in i.isFree }
        let pieces: [Luxury.Piece] = e.map { (g: GameEngine) -> [Luxury.Piece] in Luxury.pieces(g.state).filter { (p: Luxury.Piece) -> Bool in p.companyID == 0 && g.luxurySaleProblem(pieceID: p.id) == nil } } ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            if free.isEmpty && pieces.isEmpty {
                MBEmptyState.nothingYet(title: "Move a vehicle or machine in from a company, or buy something here.", action: nil)
            } else if let e {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
                        ForEach(free) { (i: InventoryItem) in
                            card(title: i.title, value: i.value, photo: MarketPhoto.source(family: i.family, art: "", seed: i.id), e: e) { onPick(i.id) }
                        }
                        ForEach(pieces) { (p: Luxury.Piece) in
                            card(title: p.item.name, value: p.value, photo: nil, e: e) { askMove(p) }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(MB.Space.page)
        .mbConfirm($pending)
    }

    private func card(title: String, value: Double, photo: ArtSource?, e: GameEngine, action: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: MarketCard.bandHeight)
                    .overlay {
                        GeometryReader { geo in
                            ArtImage(source: photo, size: geo.size, shape: .rounded(0)) {
                                MBIconView(.cart, size: 24, color: MB.inkFaint).frame(width: geo.size.width, height: geo.size.height)
                            }
                        }
                    }
                    .clipped()
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(title).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                    MBMoney(amount: value, currency: e.homeCurrency, role: .rowFigure, kind: .amount)
                }
                .padding(MB.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .mbCard(lift: .flat)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        }
        .buttonStyle(MBPressStyle())
    }

    private func askMove(_ p: Luxury.Piece) {
        pending = PendingAction(title: "Move \(p.item.name) to your inventory?", message: "It leaves your vault so you can list it.", button: "Move it") {
            let before: Set<String> = Set((store.engine?.inventoryItems ?? []).map { (i: InventoryItem) -> String in i.id })
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.moveLuxuryToInventory(pieceID: p.id) }
            if let why = r?.reason { store.show(why, tone: "bad"); return }
            if let made = store.engine?.inventoryItems.first(where: { (i: InventoryItem) -> Bool in !before.contains(i.id) }) { onPick(made.id) }
        }
    }
}

struct InventoryItemPage: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject var model: PlayerMarketModel
    var itemID: String
    var onClose: () -> Void

    @State private var price: Double = 0
    @State private var listing = false
    @State private var pending: PendingAction? = nil
    @Namespace private var hero

    var body: some View {
        if let e = store.engine, let i = e.inventoryItem(itemID) {
            MBScroll {
                ZStack(alignment: .topLeading) {
                    BrandHero(source: MarketPhoto.source(family: i.family, art: "", seed: i.id), photoID: "mk-inv-photo-" + i.id, namespace: hero, fallbackIcon: .cart)
                    MBRoundButton(icon: .back, label: "Back", size: 32) { onClose() }.padding(MB.Space.m)
                }
                .overlay(alignment: .bottomTrailing) {
                    if i.inRepair { MBStatusPill(text: "At the garage", state: .tight, overPicture: true).padding(MB.Space.m) }
                }
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    MBMoney(amount: i.value, currency: e.homeCurrency, role: .heroFigure, kind: .amount)
                    Text(i.title).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: MB.Space.xs) {
                        ForEach(Array(facts(e, i).enumerated()), id: \.offset) { (_: Int, f: (label: String, value: String)) in
                            MBRow(title: f.label) { Text(f.value).mbText(.rowFigure) }
                        }
                    }
                    .padding(.vertical, MB.Space.s)
                    .mbCard()
                    repairSection(e, i)
                    stockSection(e, i)
                }
                .padding(.horizontal, MB.Space.page)
            }
            .accessibilityIdentifier("mk-inventory-item")
            .mbConfirm($pending)
            .safeAreaInset(edge: .bottom, spacing: 0) { actions(e, i) }
            .mbSheet(isPresented: $listing, title: "List for sale", detent: .fit) { listSheet(e, i) }
        } else {
            MBEmptyState.nothingFound(title: "That item is gone.", actionTitle: "Back", action: { onClose() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func facts(_ e: GameEngine, _ i: InventoryItem) -> [(label: String, value: String)] {
        var f: [(label: String, value: String)] = [(label: "Condition", value: ListingFormat.condition(i.cond)), (label: "Paid", value: store.short(i.paid))]
        if i.age > 0 { f.append((label: "Age", value: "\(i.age) years")) }
        if i.km > 0 { f.append((label: "Distance", value: "\(i.km.formatted()) km")) }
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
                                MBRow(title: o.shopName, subtitle: "\(o.weeks) weeks \u{00B7} worth \(store.short(o.valueGain)) more") {
                                    MBMoney(amount: o.price, currency: e.homeCurrency, role: .rowFigure, kind: .cost)
                                }
                            }
                            .buttonStyle(MBPressStyle())
                        }
                    }
                    .padding(.vertical, MB.Space.s)
                    .mbCard()
                }
            }
        }
    }

    private func askRepair(_ i: InventoryItem, _ o: InventoryRepairOffer) {
        pending = PendingAction(title: "Repair", message: "\(o.shopName) repairs it in \(o.weeks) weeks for \(store.short(o.price)). It should be worth about \(store.short(o.valueGain)) more.",
                                button: "Repair", amount: o.price) {
            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.startInventoryRepair(itemID: i.id, shopID: o.shopID) }
            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("Off to \(o.shopName) for \(o.weeks) weeks.", tone: "good") }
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
                            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is on the lot at \(c.name).", tone: "good"); onClose() }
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
                    price = e.serverAmount(e.inventorySuggestedPrice(itemID: i.id), currency: e.homeCurrencyCode).rounded()
                    listing = true
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("mk-list-item")
                if i.luxury && e.inventoryCanKeepLuxury(itemID: i.id) {
                    Button("Keep it") {
                        pending = PendingAction(title: "Keep \(i.title)?", message: "It goes back into your vault.", button: "Keep it") {
                            let r: SettingResult? = store.act { (g: inout GameEngine) -> SettingResult in g.keepInventoryLuxury(itemID: i.id) }
                            if let why = r?.reason { store.show(why, tone: "bad") } else { store.show("\(i.title) is back in your vault.", tone: "good"); onClose() }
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
        .background(MB.ground)
    }

    private func listSheet(_ e: GameEngine, _ i: InventoryItem) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Buyers see the item and how it looks. You can take the listing down any time.").mbText(.body).fixedSize(horizontal: false, vertical: true)
            MarketPriceField(symbol: e.homeCurrency.country.currencySymbol, value: $price)
            Button("List it") {
                listing = false
                let p: Double = price
                Task { @MainActor in
                    switch await model.list(itemID: i.id, price: p, store: store, online: online) {
                    case .refused(let why):
                        MBHaptics.play(.refuse)
                        store.show(why, tone: "bad")
                    case .done:
                        store.show("\(i.title) is for sale.", tone: "good")
                        onClose()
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
