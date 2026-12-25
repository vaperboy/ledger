import SwiftUI
import Simulation
import GameCore

enum StorePage: String, Hashable {
    case looks, offers, boxes, freeGold, swap, plans, pass, rules, more, friends
}

struct StorePageFrame<Content: View>: View {
    var title: String
    var gold = true
    var plus = true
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
            if gold { MBGoldPill(id: "storePage", showsPlus: plus, open: { store.openStoreGold() }) }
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
        case .pass: StoreSeasonPassPage()
        case .rules: StoreRulesPage()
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
    @State private var shown: String?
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
            case .backdrops: StoreLookShelf(part: .backdrops, tryOn: { (r: SeasonReward) in shown = r.id })
            case .cards: StoreLookShelf(part: .cards, tryOn: { (r: SeasonReward) in shown = r.id })
            case .offers: offers
            }
            StoreRowLink(title: "Clothes and hair are in My look", identifier: "store-beyond-wardrobe") { store.push(.customise) }
        }
        .navigationDestination(item: $shown) { (id: String) in StoreLookPage(id: id) }
        .storeShop(shop)
    }

    private var headline: some View {
        let owned: Set<String> = LookKit.ownedLooks(level: AvatarModel.shared.bestLevel)
        let items: [MBSkinItem] = part == .cards ? StoreLooks.bankCards : StoreLooks.backgrounds
        let mine: Int = items.filter { StoreLooks.isOwned($0.id, owned) }.count
        let deals: Int = session.deals.count
        return Group {
            switch part {
            case .backdrops: StoreHeadline(title: "You wear " + wornBackdrop, line: "\(items.count) backdrops, \(mine) are yours.")
            case .cards: StoreHeadline(title: "You use " + MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).title, line: "\(items.count) bank cards, \(mine) are yours.")
            case .offers: StoreHeadline(title: deals == 0 ? "Offers" : deals == 1 ? "1 look costs less today" : "\(deals) looks cost less today")
            }
        }
    }

    private var wornBackdrop: String {
        let id: String = season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue] ?? MBSkinCatalog.defaultBackground.id
        return SeasonRewards.item(id)?.title ?? MBSkinCatalog.defaultBackground.title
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
                HStack(spacing: MB.Space.s) {
                    Text("Next event").storeText(.name)
                    Spacer(minLength: MB.Space.s)
                    Text(next).storeText(.note, MBStoreTone.faint).multilineTextAlignment(.trailing)
                }
                .frame(minHeight: MB.Space.touch)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("store-event-next")
            }
        }
        .storeShop(shop)
    }

    @ViewBuilder private var event: some View {
        if let set = EventBoxes.currentSet(), let first = session.eventBoxes.min(by: { $0.kind.price < $1.kind.price }),
           let lead = session.eventBoxes.max(by: { $0.kind.price < $1.kind.price }) {
            StoreEventCard(event: set, from: first.kind, chest: lead.kind) { see(first.kind) }
        }
    }

    private func see(_ kind: BoxKind) {
        store.push(.box(kind))
    }
}

struct StoreFreeGoldPage: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        StorePageFrame(title: "Free gold", plus: false) {
            StoreHeadline(title: "5 ways to get free gold", line: "An ad pays at once.")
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
        StorePageFrame(title: "Game money", plus: false) {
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
    @Environment(PurchaseManager.self) private var purchases
    @ObservedObject private var season = SeasonModel.shared

    private var premium: Bool { season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder) }

    var body: some View {
        StorePageFrame(title: "Plans and pass") {
            let offer: OfferSummary = StoreSummary.offer(session: StoreSession.shared, season: season, premium: premium)
            PurchasePagePicture(art: "offer.battlepass")
            if offer.kind != .none { progress }
            if offer.kind != .none { passRow }
            ProPlansView()
        }
    }

    @ViewBuilder private var progress: some View {
        let pass: SeasonPass = season.pass
        let ready: Int = pass.claimableCount(isPlus: premium)
        let left: String = RealTimeWords.daysLeft(pass.daysLeft(today: season.today))
        let fraction: Double = pass.isComplete ? 1 : (Double(pass.tier) + pass.tierProgress) / Double(SeasonPass.tierCount)
        StoreHeadline(title: ready == 0 ? "Season \(pass.seasonNumber) Pass" : ready == 1 ? "A reward is ready for you" : "\(ready) rewards are ready for you",
                      line: "Step \(pass.tier) of \(SeasonPass.tierCount) in Season \(pass.seasonNumber). " + left)
        MBProgressBar(fraction: fraction, tint: MBStoreTone.gold, height: 8)
        if ready > 0 {
            Button(ready == 1 ? "Collect it" : "Collect them") { MBHaptics.play(.tick); store.openGoals(tab: .pass) }
                .buttonStyle(MBStoreGoldButtonStyle(wide: true))
                .accessibilityIdentifier("store-pass-collect")
        }
        StoreRowLink(title: "All \(SeasonPass.tierCount) rewards", trailing: nextTitle.map { "next: " + $0 } ?? "", identifier: "store-open-pass") {
            store.openGoals(tab: .pass)
        }
    }

    private var nextTitle: String? {
        let pass: SeasonPass = season.pass
        guard pass.tier < SeasonPass.tierCount else { return nil }
        return (pass.reward(.premium, tier: pass.tier + 1) ?? pass.reward(.free, tier: pass.tier + 1))?.title
    }

    private var passRow: some View {
        let price: String = premium ? "Owned" : purchases.price(.seasonBundle) ?? (purchases.catalogLoaded ? "Unavailable" : "\u{2026}")
        return StorePlanRow(art: "offer.battlepass", title: "Season Pass", fact: "Every reward this season", price: price, per: premium ? "" : "once", identifier: "store-pass-row") {
            store.push(.storePage(.pass))
        }
    }
}

struct StoreSeasonPassPage: View {
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        StorePageFrame(title: "Season Pass") {
            StorePassShelf(offer: StoreSummary.offer(session: StoreSession.shared, season: season,
                                                     premium: season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder)),
                           openPass: { store.openGoals(tab: .pass) })
            StoreLegalFooter()
        }
    }
}

struct StoreEventCard: View {
    var event: EventSet
    var from: BoxKind
    var chest: BoxKind
    var action: () -> Void

    private var hall: SeasonReward? {
        event.items.compactMap { (id: String) -> GoldCosmetic? in GoldCosmetics.cosmetic(id) }
            .first { (c: GoldCosmetic) -> Bool in c.item.kind == .backdrop }?.item
    }

    private var time: String {
        let left: Int = max(0, EventBoxes.nextChangeDay() - EventBoxes.utcDay())
        return left <= 1 ? "Less than \(RealTimeWords.days(1)) left" : RealTimeWords.daysLeft(left)
    }

    var body: some View {
        Button { MBHaptics.play(.tick); action() } label: {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(event.title).storeText(.section)
                    Text("\(event.items.count) prizes only here").storeText(.note, MBStoreTone.soft)
                    HStack(spacing: MB.Space.xs) {
                        MBIconView(.clock, size: 12, color: MBStoreTone.soft)
                        Text(time).storeText(.note, MBStoreTone.soft)
                    }
                    Text("From " + StoreText.gold(from.price)).storeText(.name, MBStoreTone.goldInk)
                        .padding(.horizontal, MB.Space.m)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(MBStoreTone.gold))
                        .padding(.top, MB.Space.xs)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                BoxPicture(kind: chest, size: 96)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    if let hall {
                        GeometryReader { (g: GeometryProxy) in
                            StorePrizeArt(reward: hall, width: g.size.width, height: g.size.height)
                                .frame(width: g.size.width, height: g.size.height)
                                .clipped()
                        }
                    }
                    LinearGradient(colors: [MBStoreTone.navy.opacity(0.95), MBStoreTone.navy.opacity(0.25)], startPoint: .leading, endPoint: .trailing)
                }
            }
            .storeTile(radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.title + ", \(event.items.count) prizes only here, " + time + ", from " + StoreText.gold(from.price))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("store-event-row")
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
    @State private var feedback: FeedbackModel?
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @Environment(Entitlements.self) private var ent
    private let access = FeedbackAccess.shared

    private static let rarities: [BoxRarity] = [.common, .rare, .epic, .legendary]

    var body: some View {
        StorePageFrame(title: "More") {
            StoreHeadline(title: "The chances never change", line: "They are the same for everyone. Tap a box to see all its prizes.")
            table
            StoreRowLink(title: "All the rules", identifier: "store-rules") { store.push(.storePage(.rules)) }
            StoreLegalFooter()
            StoreRowLink(title: "Renew or cancel a plan", identifier: "plans-manage") { Task { await ent.manageSubscription() } }
            if access.canSend {
                StoreRowLink(title: "Tell us what you think", identifier: "store-feedback") {
                    feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take(), place: "Store")
                }
            }
            StoreBeyondShelf()
        }
        .mbFeedbackHost($feedback)
    }

    private var table: some View {
        VStack(spacing: 0) {
            line("Box", Self.rarities.map { $0.title }, color: MBStoreTone.faint, chevron: false)
            ForEach(Array(StoreChances.kinds.enumerated()), id: \.element) { (i: Int, kind: BoxKind) in
                if i > 0 && StoreOdds.family(kind) != StoreOdds.family(StoreChances.kinds[i - 1]) {
                    Rectangle().fill(MBStoreTone.ink.opacity(0.15)).frame(height: 1)
                }
                Button { MBHaptics.play(.tick); store.push(.box(kind)) } label: {
                    line(StoreChances.name(kind), Self.rarities.map { StoreChances.share(kind, $0) }, color: MBStoreTone.ink, chevron: true)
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

    private func line(_ name: String, _ values: [String], color: Color, chevron: Bool) -> some View {
        HStack(spacing: MB.Space.xxs) {
            Text(name).storeText(.note, color).lineLimit(2).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(values.enumerated()), id: \.offset) { (entry: EnumeratedSequence<[String]>.Element) in
                Text(entry.element).storeText(.note, color).lineLimit(1).minimumScaleFactor(0.5).monospacedDigit()
                    .frame(width: 50, alignment: .trailing)
            }
            MBIconView(.chevron, size: 10, color: MBStoreTone.faint).opacity(chevron ? 1 : 0)
        }
        .frame(minHeight: MB.Space.touch)
        .contentShape(Rectangle())
    }
}
