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
        environment(\.mbPlaceGround, .picture(.file("ground.store")))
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
    @State private var friendsShown = false
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    private let focus = StoreFocus.shared
    @State private var summary = StoreSummary()
    @State private var tier: BoxKind = .eventElite
    @State private var showInfo = false
    @State private var showFreeGold = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var stageRequest: BoxStageRequest?
    @State private var celebration: StoreCelebrationData?
    @State private var tryOn: TryOnRequest?
    @State private var feedback: FeedbackModel?
    @State private var edge = MBScrollEdge()
    @State private var jump: StoreRow?
    @State private var offer: StorePageOffer?

    private var summaryKey: Int {
        var h = Hasher()
        h.combine(session.priceVersion)
        h.combine(purchases.catalogLoaded)
        h.combine(season.pass.owned.count)
        h.combine(season.pass.tier)
        h.combine(session.state.doubledPacks)
        h.combine(session.state.boxes)
        h.combine(ads.freeMoneyLeft)
        return h.finalize()
    }

    var body: some View {
        page
            .background(MBStoreTone.navy.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .mbClearsTabBar { MBStoreTone.navy.ignoresSafeArea() }
            .toolbar(.hidden, for: .navigationBar)
            .mbFeedbackHost($feedback)
            .task { await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
            .onChange(of: tabActive, initial: true) { _, now in if now { Analytics.shared.track(.storeView, ["screen": .text("store")]) } }
            .task(id: summaryKey) { refresh() }
            .mbConfirm($pending)
            .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .page) {
                ShortOfGoldCard(needed: shortNeed, onPacks: {
                    shortOfGold = false
                    StorePurchase.afterPopup { focus.target = "store-gold" }
                })
            }
            .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .page, bleed: true) {
                LootBoxInfoSheet(kind: infoKind, others: infoOthers)
            }
            .fullScreenCover(item: $offer) { (o: StorePageOffer) in
                StoreOfferPage(offer: o, close: { offer = nil }, buy: { (good: GoldGood) in
                    offer = nil
                    StorePurchase.afterPopup { ask(good) }
                })
                .presentationBackground(MBStoreTone.navy)
            }
            .boxStage($stageRequest)
            .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, onBox: { (kind: BoxKind) in store.push(.box(kind)) })
            .mbSheet(isPresented: $showFreeGold, title: "Free gold", detent: .page) {
                StoreFreeGoldSection(openPass: { leaveFreeGold { store.openGoals(tab: .pass) } },
                                     openLevels: { leaveFreeGold { store.openGoals(tab: .missions) } },
                                     openFriends: { leaveFreeGold { friendsShown = true } })
            }
            .navigationDestination(isPresented: $friendsShown) { FriendsScreen().environment(store).environment(online) }
            .overlay { celebrationLayer }
            .animation(MBMotion.fade, value: celebration)
            .storeGround()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .padding(.horizontal, MB.Space.page)
            StoreAisleBar(aisles: aisles) { (row: StoreRow) in jump = row }
        }
        .padding(.top, MB.Space.snug)
        .padding(.bottom, MB.Space.xxs)
        .background(MBStoreTone.navy.ignoresSafeArea(edges: .top).modifier(MBScrollEdgeReveal(edge: edge)))
        .overlay(alignment: .bottom) { headerEdge }
    }

    private var aisles: [StoreAisle] { StoreAisle.shown(hasSeason: summary.offer.kind != .none) }

    private var headerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { headerTitle; Spacer(minLength: MB.Space.s); headerTools }
            VStack(alignment: .leading, spacing: MB.Space.xs) { headerTitle; headerTools }
            VStack(alignment: .leading, spacing: MB.Space.xs) { headerTitle; stackedTools }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static let headerFade: CGFloat = 20

    private var headerEdge: some View {
        LinearGradient(colors: [MBStoreTone.navy, MBStoreTone.navy.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: Self.headerFade)
            .offset(y: Self.headerFade)
            .modifier(MBScrollEdgeReveal(edge: edge))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var stackedTools: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(spacing: MB.Space.s) {
                FeedbackHeaderButton(place: "Store", model: $feedback)
                MBGoldPill(id: "store", showsPlus: false)
            }
            freeGoldButton
        }
    }

    private var headerTitle: some View {
        Text("Store").storeText(.section).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
    }

    private var headerTools: some View {
        HStack(spacing: MB.Space.s) {
            FeedbackHeaderButton(place: "Store", model: $feedback)
            freeGoldButton
            MBGoldPill(id: "store", showsPlus: false)
        }
    }

    private var freeGoldButton: some View {
        Button { MBHaptics.play(.tick); showFreeGold = true } label: {
            Text("Free gold")
                .storeText(.name)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: 40)
                .background(Capsule().fill(MBStoreTone.navy.opacity(0.72)))
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("store-free-gold")
    }

    private func leaveFreeGold(_ then: @escaping @MainActor () -> Void) {
        showFreeGold = false
        StorePurchase.afterPopup(then)
    }

    private var page: some View {
        let sets: [ItemBundle] = session.itemSets
        return ScrollViewReader { (proxy: ScrollViewProxy) in
            ScrollView {
                LazyVStack(spacing: 0) {
                    front.id(StoreRow.top)
                    StoreLookShelf(part: .cards, tryOn: preview).id(StoreRow.looks)
                    StoreLookShelf(part: .backdrops, tryOn: preview).padding(.bottom, MB.Space.page).id(StoreRow.backdrops)
                    todayShelf
                    StoreGoldShelf().id(StoreRow.gold)
                    StorePassShelf(offer: summary.offer, openPass: { store.openGoals(tab: .pass) }).id(StoreRow.pass)
                    matchingShelf(sets)
                    outfitShelves(sets).id(StoreRow.outfits)
                    backdropShelves(sets)
                    collectionShelves
                    boxShelves.id(StoreRow.boxes)
                    moneyShelf.id(StoreRow.money)
                    planShelves.id(StoreRow.plans)
                    endShelf
                }
                .frame(maxWidth: 560)
                .containerRelativeFrame(.horizontal)
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, now in edge.note(now) }
            .onChange(of: focus.target) { _, _ in takeFocus(proxy) }
            .onChange(of: jump) { _, row in
                guard let row else { return }
                withAnimation(MBMotion.enter) { proxy.scrollTo(row, anchor: .top) }
                jump = nil
            }
            .onChange(of: tabActive) { _, now in
                if now { takeFocus(proxy) } else { proxy.scrollTo(StoreRow.top, anchor: .top) }
            }
            .onAppear { takeFocus(proxy) }
        }
    }

    private var front: some View {
        StoreHero(boxes: summary.eventBoxes, next: nextEventTitle, paidAllowed: paidBoxesAllowed, selected: tier,
                  select: { (kind: BoxKind) in tier = kind }, open: openBox, see: see,
                  prize: { (c: GoldCosmetic) in preview(c.item) }, info: { showInfo = true },
                  stock: summary.stock, openAll: openAll)
            .id(StoreRow.events)
    }

    private var todayShelf: some View {
        StoreTodayShelf(deals: session.deals, ends: session.dealsEnd, ask: ask)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, session.deals.isEmpty ? 0 : MB.Space.page)
            .frame(maxWidth: .infinity)
            .id(StoreRow.deals)
    }

    private func matchingShelf(_ sets: [ItemBundle]) -> some View {
        let matching: [ItemBundle] = sets.filter { $0.isMatching }
        return StoreBundleShelf(title: "Matching sets", starter: nil, sets: matching, bundles: [], ask: ask, open: { (o: StorePageOffer) in offer = o })
            .storeScene(top: MBStoreTone.matchTop, ray: MBStoreTone.matchRay, empty: matching.isEmpty)
    }

    @ViewBuilder private var collectionShelves: some View {
        let has: Bool = StoreCollection.allCases.contains { (c: StoreCollection) -> Bool in
            !StoreCollection.items(kind: c.kind, pool: GoldCosmetics.everything, owned: season.pass.owned).isEmpty
        }
        if has {
            StoreCollectionShelves(owned: season.pass.owned, ask: ask)
                .storeScene(top: MBStoreTone.collectionTop, ray: MBStoreTone.collectionRay)
        }
    }

    private func outfitShelves(_ sets: [ItemBundle]) -> some View {
        VStack(spacing: MB.Space.l) {
            StoreBundleShelf(title: "Complete sets", starter: nil, sets: sets.filter { !$0.isMatching && $0.kind != .backdrop }, bundles: [], ask: ask, open: { (o: StorePageOffer) in offer = o })
            StorePicksShelf(picks: session.limited, daysLeft: session.limitedDaysLeft, ask: ask).id(StoreRow.featured)
        }
        .storeScene(top: MBStoreTone.outfitTop, ray: MBStoreTone.outfitRay, empty: session.limited.isEmpty && !sets.contains { !$0.isMatching && $0.kind != .backdrop })
    }

    private func backdropShelves(_ sets: [ItemBundle]) -> some View {
        let grounds: [ItemBundle] = sets.filter { $0.kind == .backdrop }
        return StoreBundleShelf(title: "Backdrop sets", starter: nil, sets: grounds, bundles: [], ask: ask, open: { (o: StorePageOffer) in offer = o })
            .storeScene(top: MBStoreTone.backdropTop, ray: MBStoreTone.backdropRay, empty: grounds.isEmpty)
    }

    private var boxShelves: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            StoreBundleShelf(starter: summary.paidBoxesAllowed ? session.starter : nil, sets: [], bundles: summary.bundles, ask: ask, open: { (o: StorePageOffer) in offer = o })
                .id(StoreRow.bundles)
            StoreBoxesShelf(title: "Boxes", kinds: summary.boxes,
                            note: summary.paidBoxesAllowed ? "" : "Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.",
                            see: see)
            StoreBoxesShelf(title: "Card packs", kinds: summary.cardPacks, see: see)
        }
        .storeScene(top: MBStoreTone.boxTop, ray: MBStoreTone.boxRay)
    }

    private var moneyShelf: some View {
        StoreMoneyShelf(money: summary.money, canSellForCash: session.canSellForCash, ask: ask, claimFree: claimFree)
            .storeScene(top: MBStoreTone.moneyTop, ray: MBStoreTone.moneyRay)
    }

    private var planShelves: some View {
        ProPlansView()
            .storeScene(top: MBStoreTone.planTop, ray: MBStoreTone.planRay)
    }

    private var endShelf: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            StoreBeyondShelf()
            footer
        }
        .storeScene(top: MBStoreTone.collectionTop, ray: MBStoreTone.collectionRay)
    }

    @ViewBuilder private var celebrationLayer: some View {
        if let celebration {
            StoreCelebration(data: celebration, useNow: { self.celebration = nil; WardrobeFocus.shared.show(celebration.items.first?.item); store.push(.customise) }, close: { self.celebration = nil })
                .transition(.opacity)
        }
    }

    private var footer: some View {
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

    private var infoKind: BoxKind { summary.eventBoxes.isEmpty ? .cabinet : .eventBasic }

    private var infoOthers: [BoxKind] {
        let events: [BoxKind] = summary.eventBoxes.isEmpty ? [] : [.eventPremium, .eventElite, .cabinet]
        return events + [.grand, .elite] + BoxKind.cardPacks
    }

    private var nextEventTitle: String? { EventBoxes.set(rotation: EventBoxes.currentRotation() + 1)?.title }

    private func preview(_ reward: SeasonReward) {
        tryOn = TryOnRequest(reward)
    }

    private func see(_ kind: BoxKind) {
        store.push(.box(kind))
    }

    private func openBox(_ kind: BoxKind) {
        let plan: BoxPlan = BoxPlan(kind: kind, count: 1, stock: session.state.count(kind), gold: session.available)
        BoxTap.run(plan, pending: $pending, short: { (need: Int) in shortNeed = need; shortOfGold = true },
                   present: { (request: BoxStageRequest) in BoxTap.present(request, into: $stageRequest) })
    }

    private func openAll() {
        let allowed: Bool = paidBoxesAllowed
        let queue = BoxQueue(stock: session.state.boxes, allowed: { (kind: BoxKind) -> Bool in !kind.isPaid || allowed })
        guard !queue.isEmpty else { return }
        BoxTap.present(.all(queue), into: $stageRequest)
    }

    private func refresh() {
        let next = StoreSummary.make(session: session, season: season, purchases: purchases, ads: ads,
                                     premium: season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder), paidBoxesAllowed: paidBoxesAllowed)
        if next != summary { summary = next }
    }

    private func takeFocus(_ proxy: ScrollViewProxy) {
        guard tabActive, let target = focus.target, let row = StoreRow(target: target) else { return }
        withAnimation(MBMotion.enter) { proxy.scrollTo(row, anchor: .top) }
        focus.target = nil
    }

    private func claimFree() {
        guard ads.canOfferFreeMoney else { return }
        Task {
            guard await ads.watchForFreeMoney() else { store.tell("", AdCoordinator.missedLine, tone: "n"); return }
            if await session.claimFreeMoney() { MBHaptics.play(.rewardRise) }
        }
    }

    private func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, priceShown: true, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok else { return }
            if case .boxBundle(let b) = good {
                StorePurchase.afterPopup { BoxTap.present(.open(b.kind, count: 1), into: $stageRequest) }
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
