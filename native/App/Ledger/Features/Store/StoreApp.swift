import SwiftUI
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
    @Environment(Entitlements.self) private var ent
    @Environment(\.mbTabActive) private var tabActive
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    private let focus = StoreFocus.shared
    @State private var tier: BoxKind = .eventElite
    @State private var shop = StoreShop()
    @State private var edge = MBScrollEdge()

    var body: some View {
        ScrollView {
            VStack(spacing: MB.Space.xl) {
                StoreHero(boxes: session.eventBoxes, paidAllowed: paidBoxesAllowed, selected: tier,
                          select: { (kind: BoxKind) in tier = kind }, open: shop.openBox, see: see,
                          openAll: { shop.openAll(paidAllowed: paidBoxesAllowed) },
                          openBoxes: { push(.boxes) }, stock: stock)
                StoreFrontCards { push(.cards) }
                StoreFrontBackdrops { push(.looks) }
                StoreFrontToday(deals: session.deals, ends: session.dealsEnd) { push(.offers) }
                VStack(spacing: 0) {
                    StoreFrontGold { store.openStoreGold() }
                    StoreFrontPass(offer: offer, ready: rewards) { push(.plans) }
                }
                StoreRowLink(title: "More", note: "Chances, restore, help", identifier: "store-more") { push(.more) }
                    .padding(.horizontal, MB.Space.page)
            }
            .padding(.bottom, MB.Space.m)
            .frame(maxWidth: 560)
            .containerRelativeFrame(.horizontal)
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, now in edge.note(now) }
        .background(MBStoreTone.navy.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { header }
        .mbClearsTabBar { MBStoreTone.navy.ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .task { StorePlayer.gameName = store.engine?.state.player.name ?? ""; await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
        .onChange(of: tabActive, initial: true) { _, now in if now { Analytics.shared.track(.storeView, ["screen": .text("store")]); takeFocus() } }
        .onChange(of: focus.target) { _, _ in takeFocus() }
        .storeShop(shop)
        .storeGround()
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: MB.Space.s) { title; Spacer(minLength: MB.Space.s); freeGold; balance }
            VStack(alignment: .leading, spacing: MB.Space.xs) { HStack { title; Spacer(minLength: MB.Space.s); balance }; freeGold }
            VStack(alignment: .leading, spacing: MB.Space.xs) { title; balance; freeGold }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.snug)
        .background(MBStoreTone.navy.ignoresSafeArea(edges: .top).modifier(MBScrollEdgeReveal(edge: edge)))
    }

    private var title: some View {
        Text("Store").storeText(.section).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
    }

    private var freeGold: some View {
        Button { MBHaptics.play(.tick); push(.freeGold) } label: {
            Text("Free gold").storeText(.name)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, MB.Space.m)
                .frame(minHeight: MB.Space.touch)
                .background(Capsule().fill(MBStoreTone.navy.opacity(0.72)))
                .contentShape(Capsule())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("store-free-gold")
    }

    private var balance: some View {
        MBGoldPill(id: "store", showsPlus: false)
            .allowsHitTesting(false)
            .accessibilityRemoveTraits(.isButton)
            .accessibilityHint("")
    }

    private var stock: [BoxKind] {
        let allowed: Bool = paidBoxesAllowed
        return BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || allowed) }
    }

    private var premium: Bool { season.premiumOpen(plus: ent.hasPlusPerks, founder: ent.isFounder) }

    private var offer: OfferSummary { StoreSummary.offer(session: session, season: season, premium: premium) }

    private var rewards: Int {
        let pass: SeasonPass = season.pass
        guard pass.daysLeft(today: season.today) > 0 else { return 0 }
        return pass.claimableCount(isPlus: premium)
    }

    private func push(_ page: StorePage) {
        store.push(.storePage(page))
    }

    private func see(_ kind: BoxKind) {
        store.push(.box(kind))
    }

    private func takeFocus() {
        guard tabActive, let target = focus.target, let row = StoreRow(target: target) else { return }
        focus.target = nil
        switch row {
        case .pass, .plans: push(.plans)
        case .boxes: push(.boxes)
        case .gold: store.openStoreGold()
        case .deals: push(.offers)
        default: break
        }
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }
}
