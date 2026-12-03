import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

enum MarketSeller {
    static func sellerFace(_ name: String) -> FaceKey {
        let hash: Int = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return FaceKey(sheet: .casual, cell: hash % FaceSheetID.casual.cellCount)
    }

    static func art(_ name: String) -> MBArtKey { .face(sellerFace(name).string) }
}

struct HaggleSummary: Equatable {
    var listingID: String
    var title: String
    var seller: String
    var opening: String
    var priceText: String
    var amount: Double
    var symbol: String
    var patience: Double
    var closedDoor: Bool
    var canDiscuss: Bool
}

enum MarketHaggle {
    static func party(_ s: HaggleSummary) -> MBTalkParty {
        MBTalkParty(name: s.seller, role: "Seller", face: MarketSeller.art(s.seller), mood: s.patience)
    }

    static func line(_ id: String, _ party: MBTalkParty, _ text: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .theirs, sender: party, text: text)
    }

    static func system(_ id: String, _ text: String) -> MBChatMessage {
        MBChatMessage(id: id, kind: .system, text: text)
    }

    static func offer(_ id: String, _ party: MBTalkParty, amount: Double, symbol: String, was: String?) -> MBChatMessage {
        let details: [MBChatOffer.Detail] = was.map { (w: String) -> [MBChatOffer.Detail] in [MBChatOffer.Detail(label: "Was", value: w)] } ?? []
        return MBChatMessage(id: id, kind: .offer, sender: party, offer: MBChatOffer(kindLine: "Asking price", amount: amount, symbol: symbol, details: details))
    }

    static func options(priceText: String, price: Double, canDiscuss: Bool, closedDoor: Bool) -> [MBChatOption] {
        var out: [MBChatOption] = []
        if canDiscuss {
            out.append(MBChatOption(id: "mk-discuss", title: "Discuss price", role: .positive, identifier: "mk-discuss"))
        } else {
            out.append(MBChatOption(id: "mk-dont-buy", title: "Don't buy", role: .refusal, identifier: "mk-dont-buy"))
        }
        out.append(MBChatOption(id: "mk-offer-buy", title: "Buy for " + priceText, role: .positive, cost: price, holds: true,
                                blockedReason: closedDoor ? "Not selling to you." : nil, identifier: "mk-offer-buy"))
        return out
    }
}

extension MBTalkRouter {
    static func marketplaceHaggle(_ s: HaggleSummary) -> MBTalk {
        let party: MBTalkParty = MarketHaggle.party(s)
        var messages: [MBChatMessage] = [MarketHaggle.line("mk-open", party, s.closedDoor ? "Not selling to you." : s.opening)]
        if !s.closedDoor {
            messages.append(MarketHaggle.offer("mk-ask", party, amount: s.amount, symbol: s.symbol, was: nil))
        }
        return MBTalk(id: "mk-haggle." + s.listingID, kind: .haggle, party: party, title: s.title, status: s.closedDoor ? .closed : .needsAnswer,
                      messages: messages,
                      options: s.closedDoor ? [] : MarketHaggle.options(priceText: s.priceText, price: s.amount, canDiscuss: s.canDiscuss, closedDoor: false),
                      allowsFreeText: false)
    }
}

enum MarketPurchase {
    @MainActor static func buy(_ store: GameStore, listing: MarketListing, cur: Currency, companyID: Int, price: Double) -> SettingResult {
        let r: SettingResult = store.marketBuy(listingID: listing.id, companyID: companyID, price: price)
        guard r.reason == nil else { return r }
        let dateText: String = store.engine.map { (e: GameEngine) -> String in BrandMoney.dateText(week: e.state.week, day: 0) } ?? ""
        MBReceiptCenter.shared.show(MBReceiptSummary(id: "mk." + listing.id, app: .marketplace, brand: "Marketplace",
                                                     lines: [MBReceiptLine(id: listing.id, name: listing.title, amount: price)], total: price,
                                                     totalCaption: "Paid to " + listing.sellerName, currencyCode: cur.country.currencyCode,
                                                     dateText: dateText, reference: "MK-" + listing.id, targetID: "mk-tab-sell"))
        return r
    }
}

struct MarketplaceListingPage: View {
    @Environment(GameStore.self) var store
    var listing: MarketListing
    var cur: Currency
    var companyID: Int
    var today: Int
    var refusedHere: Bool
    var onRefused: (String) -> Void
    var onBought: () -> Void

    @State private var talking = false
    @State private var blocked = false
    @State private var agreed: Double?

    private var yardLot: UsedCarLot? {
        guard let e = store.engine, let co = e.state.company(companyID), co.type == UsedCarDealer.tradeID else { return nil }
        let cat: MarketplaceApp.Filter = MarketplaceApp.category(listing.family)
        guard cat == .cars || cat == .vans else { return nil }
        return e.usedCarLot(companyID: companyID)
    }

    private var reason: String? {
        if let lot = yardLot, lot.free == 0 {
            return lot.spaces == 0 ? "These premises have no space for cars. You cannot buy this one." : "The lot is full. Sell a car before you buy this one."
        }
        return (blocked || refusedHere) ? "Not selling to you." : nil
    }

    var body: some View {
        let ago: Int = max(0, today - listing.postedDay)
        let agoText: String = ago == 0 ? "today" : (ago == 1 ? "yesterday" : "\(ago) days ago")
        let photo: ArtSource? = MarketPhoto.source(family: listing.family, art: listing.art, seed: listing.id)
        return MBScroll {
            BrandHero(source: photo, fallbackIcon: .cart)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBMoney(amount: listing.askingPrice, currency: cur, role: .heroFigure, kind: .cost).mbStagger(0)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(listing.title).mbText(.screenTitle).fixedSize(horizontal: false, vertical: true)
                    Text("\(listing.city) \u{00B7} posted \(agoText)").mbText(.caption)
                }
                .mbStagger(1)
                Text(listing.blurb).mbText(.body).fixedSize(horizontal: false, vertical: true).mbStagger(2)
                HStack(spacing: MB.Space.m) {
                    MBPortrait(face: MarketSeller.art(listing.sellerName), name: listing.sellerName, mood: nil, size: .m, label: listing.sellerName)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(listing.sellerName).mbText(.name)
                        Text(listing.city).mbText(.caption)
                    }
                    Spacer(minLength: 0)
                }
                .padding(MB.Space.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mbCard()
                .mbStagger(3)
                if let lot = yardLot {
                    VStack(spacing: MB.Space.xs) {
                        MBRow(title: "Spaces used") { Text("\(lot.used) of \(lot.spaces)").mbText(.rowFigure) }
                        MBRow(title: "Free spaces") { Text("\(lot.free)").mbText(.rowFigure, color: lot.free == 0 ? MB.caution : MB.ink) }
                    }
                    .padding(.vertical, MB.Space.s)
                    .mbCard()
                    .accessibilityIdentifier("mk-lot")
                    .mbStagger(4)
                }
            }
            .padding(.horizontal, MB.Space.page)
        }
        .accessibilityIdentifier("mk-listing")
        .safeAreaInset(edge: .bottom, spacing: 0) { messageBar }
        .onAppear { refresh() }
        .onChange(of: talking) { _, _ in refresh() }
        .navigationDestination(isPresented: $talking) {
            MarketplaceDealView(listing: listing, cur: cur, companyID: companyID, onRefused: { (id: String) in
                blocked = true
                onRefused(id)
            }, onClose: { talking = false }, onBought: {
                talking = false
                onBought()
            })
            .environment(store)
        }
    }

    private var price: Double { agreed ?? listing.askingPrice }

    private func refresh() {
        let n: MarketNegotiation? = store.marketBegin(listingID: listing.id, companyID: companyID)
        blocked = n.map { (x: MarketNegotiation) -> Bool in x.mood == .refusing && !x.canDiscuss } ?? true
        agreed = n?.price
    }

    private func buy() {
        let r: SettingResult = MarketPurchase.buy(store, listing: listing, cur: cur, companyID: companyID, price: price)
        if let why = r.reason {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
            return
        }
        onBought()
    }

    private var messageBar: some View {
        let why: String? = reason
        return VStack(spacing: MB.Space.s) {
            MBHoldButton(title: "Hold to buy \u{00B7} " + cur.short(price), doneTitle: "Bought", identifier: "mk-buy", action: buy)
                .disabled(why != nil)
                .guarded(why, store: store)
            Button("Make an offer") {
                MBHaptics.play(.tick)
                talking = true
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .disabled(why != nil)
            .guarded(why, store: store)
            .accessibilityIdentifier("mk-message")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.m)
        .background(MB.ground)
    }
}

private extension View {
    func guarded(_ why: String?, store: GameStore) -> some View {
        overlay {
            if let why {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        MBSound.play(.refuse)
                        store.show(why, tone: "warn")
                    }
            }
        }
    }
}

struct MarketplaceDealView: View {
    @Environment(GameStore.self) var store
    var listing: MarketListing
    var cur: Currency
    var companyID: Int
    var onRefused: (String) -> Void
    var onClose: () -> Void
    var onBought: () -> Void

    @State private var talk: MBTalk?
    @State private var neg: MarketNegotiation?
    @State private var price: Double = 0
    @State private var topPatience = 1
    @State private var lines = 0

    var body: some View {
        Group {
            if let talk {
                MBChatScreen(talk: talk, onAnswer: { (o: MBChatOption) -> MBTalkStep? in answer(o) }, onBack: { onClose() })
            } else {
                MBGround().ignoresSafeArea()
            }
        }
        .onAppear { begin() }
    }

    private func summary(opening: String, price p: Double, patience: Double, closed: Bool, canDiscuss: Bool) -> HaggleSummary {
        HaggleSummary(listingID: listing.id, title: listing.title, seller: listing.sellerName, opening: opening, priceText: cur.short(p),
                      amount: p / cur.rate, symbol: cur.country.currencySymbol, patience: patience, closedDoor: closed, canDiscuss: canDiscuss)
    }

    private func begin() {
        guard talk == nil else { return }
        guard let n = store.marketBegin(listingID: listing.id, companyID: companyID) else {
            price = listing.askingPrice
            onRefused(listing.id)
            talk = MBTalkRouter.marketplaceHaggle(summary(opening: "", price: listing.askingPrice, patience: 0, closed: true, canDiscuss: false))
            return
        }
        neg = n
        price = n.price
        topPatience = max(1, n.patienceLeft)
        talk = MBTalkRouter.marketplaceHaggle(summary(opening: n.lastMessage, price: n.price, patience: 1, closed: false, canDiscuss: n.canDiscuss))
    }

    private func nextID(_ stem: String) -> String {
        lines += 1
        return "mk-\(stem)-\(lines)"
    }

    private func answer(_ o: MBChatOption) -> MBTalkStep? {
        switch o.id {
        case "mk-discuss": return discuss()
        case "mk-offer-buy": return buy()
        case "mk-dont-buy":
            onClose()
            return nil
        default: return nil
        }
    }

    private func discuss() -> MBTalkStep? {
        let old: Double = price
        guard let n = store.marketPush(listingID: listing.id, companyID: companyID) else { return nil }
        neg = n
        price = n.price
        let patience: Double = min(1, max(0, Double(n.patienceLeft) / Double(topPatience)))
        let s: HaggleSummary = summary(opening: n.lastMessage, price: n.price, patience: patience, closed: false, canDiscuss: n.canDiscuss)
        let party: MBTalkParty = MarketHaggle.party(s)
        let their: MBChatMessage = MarketHaggle.line(nextID("line"), party, n.lastMessage)
        if n.mood == .refusing {
            MBHaptics.play(.dealLost)
            MBSound.play(.dealLost)
            onRefused(listing.id)
            return MBTalkStep(messages: [their, MarketHaggle.system(nextID("sys"), "\(listing.sellerName) is not talking any more")],
                              options: [], status: .closed, mood: 0)
        }
        var messages: [MBChatMessage] = [their]
        if n.price < old - 0.0001 {
            MBHaptics.play(.outcomeGood)
            MBSound.play(.outcomeGood)
            messages.append(MarketHaggle.offer(nextID("ask"), party, amount: s.amount, symbol: s.symbol, was: cur.short(old)))
        }
        return MBTalkStep(messages: messages,
                          options: MarketHaggle.options(priceText: s.priceText, price: n.price, canDiscuss: n.canDiscuss, closedDoor: false),
                          status: .needsAnswer, mood: patience)
    }

    private func buy() -> MBTalkStep? {
        let at: Double = price
        let r: SettingResult = MarketPurchase.buy(store, listing: listing, cur: cur, companyID: companyID, price: at)
        if let why = r.reason {
            MBHaptics.play(.refuse)
            let canDiscuss: Bool = neg?.canDiscuss ?? false
            return MBTalkStep(messages: [MarketHaggle.system(nextID("sys"), why)],
                              options: MarketHaggle.options(priceText: cur.short(at), price: at, canDiscuss: canDiscuss, closedDoor: false),
                              status: .needsAnswer)
        }
        onBought()
        return MBTalkStep(messages: [MarketHaggle.system(nextID("sys"), "Bought " + listing.title)], options: [], status: .resolved)
    }
}
