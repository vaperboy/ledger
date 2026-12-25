import SwiftUI
import Simulation
import GameCore

enum StorePage: String, Hashable {
    case looks, offers, boxes, freeGold, swap, plans, more, friends
}

struct StorePageFrame<Content: View>: View {
    var title: String
    var gold = true
    @ViewBuilder var content: () -> Content
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                content()
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MBStoreTone.navy.ignoresSafeArea())
        .mbScreen(title: title, accent: MBAccent.store) {
            if gold { MBGoldPill(id: "storePage", open: { store.openStoreGold() }) }
        }
        .environment(\.mbPlaceGround, .plain(MBStoreTone.navy))
        .task {
            await StoreSession.shared.load()
            if !purchases.catalogLoaded { await purchases.loadProducts() }
        }
    }
}

struct StoreHeadline: View {
    var title: String
    var line: String = ""

    var body: some View {
        VStack(spacing: MB.Space.xxs) {
            Text(title).storeText(.title).accessibilityAddTraits(.isHeader)
            if !line.isEmpty { Text(line).storeText(.note, MBStoreTone.soft) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

struct StoreSubPage: View {
    var page: StorePage

    var body: some View {
        switch page {
        case .looks: StoreLooksPage()
        case .offers: StoreLooksPage(part: .offers)
        case .boxes: StoreBoxesPage()
        case .freeGold: StoreFreeGoldPage()
        case .swap: StoreSwapPage()
        case .plans: StorePlansPage()
        case .more: StoreMorePage()
        case .friends: FriendsScreen()
        }
    }
}

struct StoreLooksPage: View {
    enum Part: String, CaseIterable {
        case backdrops = "Backdrops"
        case cards = "Bank cards"
        case offers = "Offers"
    }

    @State private var part: Part
    @State private var shop = StoreShop()
    @Environment(GameStore.self) private var store
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared

    init(part: Part = .backdrops) {
        _part = State(initialValue: part)
    }

    var body: some View {
        StorePageFrame(title: "Looks") {
            headline
            MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, style: .tabs, label: "Kind of look", identifier: { (p: Part) -> String in "store-looks-" + p.rawValue })
            switch part {
            case .backdrops: StoreLookShelf(part: .backdrops, tryOn: shop.preview)
            case .cards: StoreLookShelf(part: .cards, tryOn: shop.preview)
            case .offers: offers
            }
            StoreRowLink(title: "Clothes and hair are in My look", identifier: "store-beyond-wardrobe") { store.push(.customise) }
        }
        .storeShop(shop)
    }

    private var headline: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        let items: [MBSkinItem] = part == .cards ? StoreLooks.bankCards : StoreLooks.backgrounds
        let mine: Int = items.filter { StoreLooks.isOwned($0.id, owned) }.count
        let deals: Int = session.deals.count
        return Group {
            switch part {
            case .backdrops: StoreHeadline(title: "Backdrops", line: "\(items.count) backdrops, \(mine) are yours.")
            case .cards: StoreHeadline(title: "Bank cards", line: "\(items.count) bank cards, \(mine) are yours.")
            case .offers: StoreHeadline(title: deals == 0 ? "Offers" : deals == 1 ? "1 look costs less today" : "\(deals) looks cost less today")
            }
        }
    }

    @ViewBuilder private var offers: some View {
        let sets: [ItemBundle] = session.itemSets
        StoreTodayShelf(deals: session.deals, ends: session.dealsEnd, ask: shop.ask)
        StorePicksShelf(picks: session.limited, daysLeft: session.limitedDaysLeft, ask: shop.ask)
        StoreBundleShelf(title: "Sets", starter: nil, sets: sets, bundles: [], ask: shop.ask, open: { (o: StorePageOffer) in shop.offer = o })
        StoreCollectionShelves(owned: season.pass.owned, ask: shop.ask)
    }
}

struct StoreBoxesPage: View {
    enum Part: String, CaseIterable {
        case boxes = "Boxes"
        case cards = "Card packs"
        case bundles = "Bundles"
    }

    @State private var part: Part = .boxes
    @State private var shop = StoreShop()
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    private let session = StoreSession.shared

    private var paidAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }

    private var stock: [BoxKind] { BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || paidAllowed) } }

    var body: some View {
        StorePageFrame(title: "Boxes") {
            if !stock.isEmpty {
                StoreReadyBoxes(stock: stock, openAll: { shop.openAll(paidAllowed: paidAllowed) }, see: see)
            }
            event
            MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, style: .tabs, label: "Kind of box", identifier: { (p: Part) -> String in "store-boxes-" + p.rawValue })
            switch part {
            case .boxes:
                StoreBoxesShelf(title: "Boxes", kinds: BoxKind.standard.filter { $0.isPaid }.sorted { $0.price > $1.price },
                                note: paidAllowed ? "" : "Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.", see: see)
            case .cards:
                StoreBoxesShelf(title: "Card packs", kinds: BoxKind.cardPacks, see: see)
            case .bundles:
                StoreBundleShelf(starter: paidAllowed ? session.starter : nil, sets: [], bundles: StoreSummary.bundles(session: session), ask: shop.ask,
                                 open: { (o: StorePageOffer) in shop.offer = o })
            }
            if let next = EventBoxes.set(rotation: EventBoxes.currentRotation() + 1)?.title {
                Text("Next event: " + next).storeText(.note, MBStoreTone.faint).frame(maxWidth: .infinity).accessibilityIdentifier("store-event-next")
            }
            StoreRowLink(title: "Chances and rules", note: "The same for everyone", identifier: "box-info") {
                shop.info = session.eventBoxes.first?.kind ?? .cabinet
            }
        }
        .storeShop(shop)
    }

    @ViewBuilder private var event: some View {
        let boxes: [EventBox] = session.eventBoxes
        if let set = EventBoxes.currentSet(), let first = boxes.min(by: { $0.kind.price < $1.kind.price }) {
            let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
            let time: String = left <= 1 ? "Less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(left)
            StoreRowLink(title: set.title, note: "\(set.items.count) prizes only here. " + time, trailing: "From \(StoreText.gold(first.kind.price))", identifier: "store-event-row") {
                see(first.kind)
            }
        }
    }

    private func see(_ kind: BoxKind) {
        store.push(.box(kind))
    }
}

struct StoreFreeGoldPage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        StorePageFrame(title: "Free gold") {
            StoreHeadline(title: "Ways to get free gold", line: "An ad pays at once.")
            StoreFreeGoldSection(openPass: { store.openGoals(tab: .pass) },
                                 openLevels: { store.openGoals(tab: .missions) },
                                 openFriends: { store.push(.storePage(.friends)) })
        }
    }
}

struct StoreSwapPage: View {
    @State private var shop = StoreShop()
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(PurchaseManager.self) private var purchases
    private let session = StoreSession.shared

    var body: some View {
        StorePageFrame(title: "Game money") {
            StoreHeadline(title: "Swap gold for game money", line: "It lands in your bank account at once.")
            StoreMoneyShelf(money: StoreSummary.money(session: session, ads: ads), canSellForCash: session.canSellForCash, ask: shop.ask, claimFree: claimFree)
        }
        .storeShop(shop)
    }

    private func claimFree() {
        guard ads.canOfferFreeMoney else { return }
        Task {
            guard await ads.watchForFreeMoney() else { store.tell("", AdCoordinator.missedLine, tone: "n"); return }
            if await session.claimFreeMoney() { MBHaptics.play(.rewardRise) }
        }
    }
}

struct StorePlansPage: View {
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        StorePageFrame(title: "Plans and pass") {
            pass
            ProPlansView()
            StoreLegalFooter()
        }
    }

    @ViewBuilder private var pass: some View {
        let offer: OfferSummary = StoreSummary.offer(session: StoreSession.shared, season: season,
                                                     premium: season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder))
        StorePassShelf(offer: offer, openPass: { store.openGoals(tab: .pass) })
    }
}

struct StoreLegalFooter: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: MB.Space.s) {
            Button("Restore purchases") { Task { await purchases.restore() } }
                .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                .disabled(purchases.isBusy)
                .accessibilityIdentifier("plans-restore")
            HStack(spacing: MB.Space.s) {
                Button("Terms") { openURL(LedgerLinks.terms) }.buttonStyle(MBStoreQuietButtonStyle(wide: true))
                Button("Privacy") { openURL(LedgerLinks.privacy) }.buttonStyle(MBStoreQuietButtonStyle(wide: true))
            }
        }
    }
}

struct StoreMorePage: View {
    @State private var shop = StoreShop()
    @State private var feedback: FeedbackModel?
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent

    private static let rarities: [BoxRarity] = [.common, .rare, .epic, .legendary]

    var body: some View {
        StorePageFrame(title: "More") {
            StoreHeadline(title: "The chances never change", line: "They are the same for everyone. Tap a box to see all its prizes.")
            table
            StoreRowLink(title: "All the rules", identifier: "store-rules") { shop.info = .cabinet }
            StoreRowLink(title: "Renew or cancel a plan", identifier: "plans-manage") { Task { await ent.manageSubscription() } }
            HStack(spacing: MB.Space.s) {
                FeedbackHeaderButton(place: "Store", model: $feedback)
                Text("Tell us what you think").storeText(.name)
            }
            StoreLegalFooter()
            StoreBeyondShelf()
        }
        .mbFeedbackHost($feedback)
        .storeShop(shop)
    }

    private var table: some View {
        VStack(spacing: 0) {
            line("Box", Self.rarities.map { $0.title }, color: MBStoreTone.faint)
            ForEach(StoreChances.kinds, id: \.self) { (kind: BoxKind) in
                Button { MBHaptics.play(.tick); store.push(.box(kind)) } label: {
                    line(StoreChances.name(kind), Self.rarities.map { StoreChances.share(kind, $0) }, color: MBStoreTone.ink)
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel(StoreChances.name(kind) + ", " + StoreOdds.line(kind))
                .accessibilityIdentifier("store-chances-" + kind.rawValue)
            }
        }
        .padding(MB.Space.s)
        .storeTile(radius: MBStoreTone.tileRadius)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func line(_ name: String, _ values: [String], color: Color) -> some View {
        HStack(spacing: MB.Space.xxs) {
            Text(name).storeText(.note, color).lineLimit(2).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(values.enumerated()), id: \.offset) { (entry: EnumeratedSequence<[String]>.Element) in
                Text(entry.element).storeText(.note, color).lineLimit(1).minimumScaleFactor(0.5).monospacedDigit()
                    .frame(width: 54, alignment: .trailing)
            }
        }
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }
}
