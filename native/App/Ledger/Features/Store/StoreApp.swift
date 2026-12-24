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
    @State private var scrolled = false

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
            .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
                ShortOfGoldCard(needed: shortNeed, onPacks: {
                    shortOfGold = false
                    StorePurchase.afterPopup { focus.target = "store-gold" }
                })
            }
            .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) {
                LootBoxInfoSheet(kind: infoKind, others: infoOthers)
            }
            .boxStage($stageRequest)
            .cosmeticTryOn($tryOn, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, onBox: { (kind: BoxKind) in store.push(.box(kind)) })
            .mbSheet(isPresented: $showFreeGold, title: "Free gold", detent: .fit) {
                StoreFreeGoldSection(openPass: { leaveFreeGold { store.openGoals(tab: .season) } },
                                     openLevels: { leaveFreeGold { store.openGoals(tab: .ladder) } },
                                     openFriends: { leaveFreeGold { store.openFriends() } })
            }
            .overlay { celebrationLayer }
            .animation(MBMotion.fade, value: celebration)
            .storeGround()
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { headerTitle; Spacer(minLength: MB.Space.s); headerTools }
            VStack(alignment: .leading, spacing: MB.Space.xs) { headerTitle; headerTools }
            VStack(alignment: .leading, spacing: MB.Space.xs) { headerTitle; stackedTools }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.snug)
        .background(MBStoreTone.navy.opacity(scrolled ? 1 : 0).ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { headerEdge }
        .animation(MBMotion.fade, value: scrolled)
    }

    private static let headerFade: CGFloat = 20

    private var headerEdge: some View {
        LinearGradient(colors: [MBStoreTone.navy, MBStoreTone.navy.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: Self.headerFade)
            .offset(y: Self.headerFade)
            .opacity(scrolled ? 1 : 0)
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
        ScrollViewReader { (proxy: ScrollViewProxy) in
            ScrollView {
                VStack(spacing: 0) {
                    front
                    StoreLookShelf(tryOn: preview).id(StoreRow.looks)
                    todayShelf
                    goldShelves
                    shelves
                    lastShelves
                }
                .id(StoreRow.top)
                .frame(maxWidth: 560)
                .containerRelativeFrame(.horizontal)
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, now in scrolled = now }
            .onChange(of: focus.target) { _, _ in takeFocus(proxy) }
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
            .padding(.vertical, MB.Space.l)
            .id(StoreRow.deals)
    }

    private var shelves: some View {
        VStack(spacing: MB.Space.l) {
            StorePicksShelf(picks: session.limited, daysLeft: session.limitedDaysLeft, ask: ask).id(StoreRow.featured)
            StoreBundleShelf(starter: summary.paidBoxesAllowed ? session.starter : nil, sets: session.itemSets, bundles: summary.bundles, ask: ask)
                .id(StoreRow.bundles)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.l)
    }

    private var goldShelves: some View {
        VStack(spacing: 0) {
            StoreGoldShelf().id(StoreRow.gold)
            StorePassShelf(offer: summary.offer, openPass: { store.openGoals(tab: .season) }).id(StoreRow.pass)
        }
    }

    private var lastShelves: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ProPlansView().id(StoreRow.plans)
            StoreBoxesShelf(title: "Boxes", kinds: summary.boxes,
                            note: summary.paidBoxesAllowed ? "" : "Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.",
                            see: see)
                .id(StoreRow.boxes)
            StoreBoxesShelf(title: "Card packs", kinds: summary.cardPacks, see: see)
            StoreMoneyShelf(money: summary.money, canSellForCash: session.canSellForCash, ask: ask, claimFree: claimFree)
            footer
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.l)
    }

    @ViewBuilder private var celebrationLayer: some View {
        if let celebration {
            StoreCelebration(data: celebration, useNow: { self.celebration = nil; store.push(.customise) }, close: { self.celebration = nil })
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
