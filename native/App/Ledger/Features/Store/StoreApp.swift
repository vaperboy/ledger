import SwiftUI
import StoreKit
import Simulation

@MainActor @Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
}

extension View {
    func storeGround() -> some View {
        environment(\.mbPlaceGround, .picture(.file("moment.yearend")))
            .environment(\.mbScreenBackground, MBSkinCatalog.defaultBackground)
    }
}

struct StoreApp: View {
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(Entitlements.self) private var ent
    @Environment(\.openURL) private var openURL
    @Environment(\.mbTabActive) private var tabActive
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    private let focus = StoreFocus.shared
    @State private var summary = StoreSummary()
    @State private var showInfo = false
    @State private var showFreeGold = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var stageRequest: BoxStageRequest?
    @State private var celebration: StoreCelebrationData?
    @State private var tryOn: TryOnRequest?

    private var summaryKey: Int {
        var h = Hasher()
        h.combine(session.priceVersion)
        h.combine(purchases.catalogLoaded)
        h.combine(season.pass.owned.count)
        h.combine(season.pass.tier)
        h.combine(session.state.firstPurchaseDone)
        h.combine(session.state.boxes)
        h.combine(ads.freeMoneyLeft)
        return h.finalize()
    }

    var body: some View {
        MBScroll(lazy: false) {
            ScrollViewReader { (proxy: ScrollViewProxy) in
                VStack(spacing: MB.Space.gutter) {
                    banner
                    if !summary.stock.isEmpty { stockRow }
                    EventBoxesSection(boxes: summary.eventBoxes, ends: summary.eventEnds, next: nextEventTitle, open: { (kind: BoxKind) in store.push(.box(kind)) }).id(StoreRow.events)
                    StoreOffersSection(offer: passOffer, ask: ask, openPass: { store.openGoals(tab: .season) }).id(StoreRow.pass)
                    StoreSeasonSection(picks: session.limited, daysLeft: session.limitedDaysLeft, ask: ask).id(StoreRow.featured)
                    StoreDealsSection(deals: restDeals, ends: session.dealsEnd, ask: ask).id(StoreRow.deals)
                    bundles.id(StoreRow.bundles)
                    gold.id(StoreRow.gold)
                    boxes.id(StoreRow.boxes)
                    pass
                }
                .id(StoreRow.top)
                .onChange(of: focus.target) { _, _ in takeFocus(proxy) }
                .onChange(of: tabActive) { _, now in
                    if now { takeFocus(proxy) } else { proxy.scrollTo(StoreRow.top, anchor: .top) }
                }
                .onAppear { takeFocus(proxy) }
            }
        }
        .task { await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
        .onChange(of: tabActive, initial: true) { _, now in if now { Analytics.shared.track(.storeView, ["screen": .text("store")]) } }
        .task(id: summaryKey) { refresh() }
        .mbScreen(title: "Store", accent: MBAccent.store, showsBack: false) {
            HStack(spacing: MB.Space.s) {
                AdGoldBubble()
                MBGoldPill(id: "store", showsPlus: false)
            }
        }
        .mbConfirm($pending)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: {
                shortOfGold = false
                StorePurchase.afterPopup { focus.target = "store-gold" }
            })
        }
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
            LootBoxInfoSheet(kind: .cabinet, others: [.grand, .elite] + BoxKind.cardPacks)
        }
        .boxStage($stageRequest)
        .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true })
        .mbSheet(isPresented: $showFreeGold, title: "Free gold", detent: .fit) { StoreFreeGoldSection() }
        .overlay {
            if let celebration {
                StoreCelebration(data: celebration, useNow: { self.celebration = nil; store.push(.customise) }, close: { self.celebration = nil })
                    .transition(.opacity)
            }
        }
        .animation(MBMotion.fade, value: celebration)
        .storeGround()
    }

    private var bannerDeal: StoreDeal? { session.deals.max { $0.percent < $1.percent } }

    private var restDeals: [StoreDeal] { session.deals.filter { $0.id != bannerDeal?.id } }

    @ViewBuilder private var banner: some View {
        if let deal = bannerDeal { StoreBanner(deal: deal, ends: session.dealsEnd, buy: { ask(.deal(deal)) }) }
    }

    @ViewBuilder private var bundles: some View {
        let starter: StarterPack? = summary.paidBoxesAllowed ? session.starter : nil
        if starter != nil || !session.itemSets.isEmpty || !summary.bundles.isEmpty || summary.offer.kind == .bundle {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Bundles")
                StoreSetsSection(starter: starter, sets: session.itemSets, ask: ask)
                if summary.offer.kind == .bundle { StoreOffersSection(offer: summary.offer, ask: ask, openPass: { store.openGoals(tab: .season) }) }
                StoreBundlesSection(bundles: summary.bundles, ask: ask, showsHeader: false)
            }
        }
    }

    @ViewBuilder private var gold: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreGoldCounter()
            ProPlansView(part: .packs)
            StoreMoneySection(money: summary.money, canSellForCash: session.canSellForCash, ask: ask, claimFree: claimFree)
            row("Free gold", icon: .coin, identifier: "store-free-gold") { showFreeGold = true }
            Text(StoreText.goldRule).mbText(.caption).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var boxes: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Boxes", info: { showInfo = true })
                if !summary.paidBoxesAllowed {
                    Text("Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.").mbText(.caption, color: MB.inkSoft)
                }
                grid(summary.boxes) { (kind: BoxKind) in boxCard(kind) }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Card packs")
                grid(summary.cardPacks) { (kind: BoxKind) in boxCard(kind) }
            }
        }
    }

    private var pass: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            ProPlansView(part: .offers)
            SkinShelfSection(preview: { (r: SeasonReward) in tryOn = TryOnRequest(r) })
            footer
        }
    }

    private var nextEventTitle: String? { EventBoxes.set(rotation: EventBoxes.currentRotation() + 1)?.title }

    private var passOffer: OfferSummary { summary.offer.kind == .bundle ? OfferSummary() : summary.offer }

    private var stockRow: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Your boxes", actionTitle: openAllTitle, action: openAll)
            MBHScroll(spacing: MB.Space.gutter) {
                ForEach(summary.stock, id: \.self) { (kind: BoxKind) in
                    stockCard(kind)
                        .containerRelativeFrame(.horizontal) { (w: CGFloat, _: Axis) -> CGFloat in (w - MB.Space.page - MB.Space.gutter * 2) / (type.isAccessibilitySize ? 1.25 : 2.5) }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ title: String, icon: MBIcon, identifier: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            MBRowStack { rowButton(title, icon: icon, identifier: identifier, action: action) }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
    }

    private func rowButton(_ title: String, icon: MBIcon, identifier: String, action: @escaping () -> Void) -> some View {
        Button { MBHaptics.play(.tick); action() } label: {
            MBRow(title: title, chevron: true) { MBIconView(icon, size: MB.Icon.m, color: MB.brass) }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private var stockTotal: Int { summary.stock.reduce(0) { (sum: Int, kind: BoxKind) -> Int in sum + session.state.count(kind) } }

    private var openAllTitle: String { "Open all · \(stockTotal)" }

    private func openAll() {
        let queue = BoxQueue(stock: session.state.boxes, allowed: { (kind: BoxKind) -> Bool in !kind.isPaid || paidBoxesAllowed })
        guard !queue.isEmpty else { return }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { stageRequest = .all(queue) }
    }

    private func grid(_ kinds: [BoxKind], @ViewBuilder card: @escaping (BoxKind) -> some View) -> some View {
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: MB.Space.gutter), count: type.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: MB.Space.gutter) {
            ForEach(kinds, id: \.self) { (kind: BoxKind) in card(kind) }
        }
    }

    private func boxCard(_ kind: BoxKind) -> some View {
        StoreCard(name: kind.title, rarity: kind.storeRarity, price: StorePricePill(gold: kind.price), action: { store.push(.box(kind)) }) {
            BoxPicture(kind: kind, size: 64)
        }
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }

    private func stockCard(_ kind: BoxKind) -> some View {
        StoreCard(name: kind.title, tag: "Ready to open", rarity: kind.storeRarity, price: StorePricePill(text: "Open"), action: { store.push(.box(kind)) }) {
            BoxPicture(kind: kind, size: 64)
        }
        .overlay(alignment: .topTrailing) {
            MBBadge(count: session.state.count(kind)).padding(MB.Space.s).allowsHitTesting(false)
        }
        .accessibilityIdentifier("store-stock-" + kind.rawValue)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.l) {
                Button { Task { await purchases.restore() } } label: { Text("Restore purchases") }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .disabled(purchases.isBusy)
                    .accessibilityIdentifier("plans-restore")
                Button { openURL(LedgerLinks.terms) } label: { Text("Terms") }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                Button { openURL(LedgerLinks.privacy) } label: { Text("Privacy") }
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func refresh() {
        let next = StoreSummary.make(session: session, season: season, purchases: purchases, ads: ads,
                                     premium: season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder), paidBoxesAllowed: paidBoxesAllowed)
        if next != summary { summary = next }
    }

    private func takeFocus(_ proxy: ScrollViewProxy) {
        guard tabActive, let target = focus.target, let row = StoreRow(target: target) else { return }
        withAnimation(MBMotion.enter) { proxy.scrollTo(row, anchor: .top) }
        focus.target = nil
    }

    private func claimFree() {
        Task {
            if await ads.watchForFreeMoney(), await session.claimFreeMoney() { MBHaptics.play(.rewardRise) }
        }
    }

    private func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, priceShown: true, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok else { return }
            if case .boxBundle(let b) = good {
                StorePurchase.afterPopup {
                    var t = Transaction()
                    t.disablesAnimations = true
                    withTransaction(t) { stageRequest = .open(b.kind, count: 1) }
                }
            } else if let data = StoreCelebrationData.make(good) {
                StorePurchase.afterPopup { celebration = data }
            }
        })
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }
}
