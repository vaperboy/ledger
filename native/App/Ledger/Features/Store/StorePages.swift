import SwiftUI
import Simulation
import GameCore

enum StorePage: String, Hashable {
    case looks, cards, offers, boxes, freeGold, swap, plans, pass, rules, more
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
        case .cards: StoreLooksPage(part: .cards)
        case .offers: StoreLooksPage(part: .offers)
        case .boxes: StoreBoxesPage()
        case .freeGold: StoreFreeGoldPage()
        case .swap: StoreSwapPage()
        case .plans: StorePlansPage()
        case .pass: StoreSeasonPassPage()
        case .rules: StoreRulesPage()
        case .more: StoreMorePage()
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
            MBTabPages(items: Part.allCases, selection: $part) { (p: Part) in
                switch p {
                case .backdrops: StoreLookShelf(part: .backdrops, open: show)
                case .cards: StoreLookShelf(part: .cards, open: show)
                case .offers: offers
                }
            }
            Text("Clothes and hair are in My look, on your Profile.").storeText(.note, MBStoreTone.soft)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("store-looks-clothes")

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
            case .backdrops: StoreHeadline(title: "You wear " + wornBackdrop, line: "\(items.count) backdrops, \(CityMapText.mineCount(mine)).")
            case .cards: StoreHeadline(title: "You use " + MBSkinCatalog.skin(season.pass.equipped[SeasonReward.Kind.bankCard.rawValue]).title, line: "\(items.count) bank cards, \(CityMapText.mineCount(mine)).")
            case .offers: StoreHeadline(title: deals == 0 ? "Offers" : deals == 1 ? "1 look costs less today" : "\(deals) looks cost less today")
            }
        }
    }

    private func show(_ id: String) { store.push(.storeLook(id)) }

    private var wornBackdrop: String {
        let id: String = season.pass.equipped[SeasonReward.Kind.screenBackground.rawValue] ?? MBSkinCatalog.defaultBackground.id
        return SeasonRewards.item(id)?.title ?? MBSkinCatalog.defaultBackground.title
    }

    @ViewBuilder private var offers: some View {
        let sets: [ItemBundle] = session.itemSets
        StoreTodayShelf(deals: session.deals, ends: session.dealsEnd, open: show)
        StorePicksShelf(picks: session.limited, daysLeft: session.limitedDaysLeft, open: show)
        StoreBundleShelf(title: "Sets", starter: nil, sets: sets, bundles: [], ask: shop.ask, open: { (o: StorePageOffer) in shop.offer = o })
        StoreCollectionShelves(owned: season.pass.owned, open: show)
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
            MBSegmented(selection: $part, items: Part.allCases, title: { (p: Part) -> String in p.rawValue }, style: .tabs, label: "Kind of box", identifier: { (p: Part) -> String in "store-boxes-" + p.rawValue })
            MBTabPages(items: Part.allCases, selection: $part) { (p: Part) in
                switch p {
                case .boxes:
                    StoreBoxesShelf(title: "Boxes", kinds: BoxKind.standard.filter { $0.isPaid }.sorted { $0.price > $1.price },
                                    note: paidAllowed ? "" : "Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.", see: see)
                case .cards:
                    StoreBoxesShelf(title: "Card packs", kinds: BoxKind.cardPacks, see: see)
                case .bundles:
                    StoreBundleShelf(starter: paidAllowed ? session.starter : nil, sets: [], bundles: StoreSummary.bundles(session: session), ask: shop.ask,
                                     open: { (o: StorePageOffer) in shop.offer = o })
                }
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
                                 openRace: { store.openFriendRace() })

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
            StoreAdFreeDay()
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
        let price: String = premium ? "Owned" : purchases.priceText(.seasonBundle)
        return StorePlanRow(art: "offer.battlepass", title: "Season Pass", fact: "Every reward this season", price: price, per: premium ? "" : "once", identifier: "store-pass-row") {
            store.push(.storePage(.pass))
        }
    }
}

struct StoreAdFreeDay: View {
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads

    var body: some View {
        if ads.canOfferPass {
            StoreRowLink(title: "No ads for a day", note: "Watch one ad", identifier: "store-ad-free-day") {
                Task { if !(await ads.watchForPass()) { store.tell("", AdCoordinator.missedLine, tone: "n") } }
            }
            .disabled(ads.isShowing)
        }
    }
}

struct StoreSeasonPassPage: View {
    @Environment(Entitlements.self) private var ent
    @ObservedObject private var season = SeasonModel.shared

    var body: some View {
        StorePageFrame(title: "Season Pass") {
            StorePassShelf(offer: StoreSummary.offer(session: StoreSession.shared, season: season,
                                                     premium: season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder)))
            StoreLegalFooter()
        }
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
    @Environment(GameStore.self) private var store
    @Environment(Entitlements.self) private var ent

    private static let rarities: [BoxRarity] = [.common, .rare, .epic, .legendary]

    var body: some View {
        StorePageFrame(title: "More") {
            StoreHeadline(title: "The chances never change", line: "They are the same for everyone. Tap a box to see all its prizes.")
            table
            StoreRowLink(title: "All the rules", identifier: "store-rules") { store.push(.storePage(.rules)) }
            StoreLegalFooter()
            StoreRowLink(title: "Renew or cancel a plan", note: planLine, identifier: "plans-manage") { Task { await ent.manageSubscription() } }
            MBFeedbackRow(place: "Store")
        }
        .environment(\.mbFeedbackBelow, true)
    }

    private var planLine: String {
        let now: String = "You have: " + ent.planName
        return ent.plusRenews.map { (end: Date) -> String in now + ". Renews " + end.formatted(date: .abbreviated, time: .omitted) } ?? now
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
