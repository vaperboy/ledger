import SwiftUI
import StoreKit
import Simulation

struct StoreApp: View {
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases
    private let session = StoreSession.shared
    @State private var showRedeem = false
    @State private var redeemStart = ""
    @State private var gift: ServerGiftReward?
    @State private var showGift = false
    @State private var showAppleCode = false
    @State private var showInfo = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var bundleRun: BundleRun?

    var body: some View {
        let paid: Bool = paidBoxesAllowed
        let prices: Int = session.priceVersion
        PhonePageScroll(spacing: Theme.Space.xl) {
            RedeemGiftRow { (start: String) in redeemStart = start; showRedeem = true }
            StoreOffersSection(ask: ask).id(prices).storeAppear(0)
            StoreBundlesSection(ask: ask).id(prices).storeAppear(1)
            if paid { EventBoxesSection().id(prices) }
            lootBoxes(paid: paid).id(prices).storeAppear(2)
            StoreShelfSection(ask: ask)
            ProPlansView(part: .packs)
            StoreMoneySection(ask: ask)
            StoreFreeGoldSection()
            collectionGroup
            ProPlansView(part: .legal)
            footer
        }
        .overlay(alignment: .bottomTrailing) {
            AdGoldBubble().padding(.trailing, Theme.Space.m).padding(.bottom, Theme.Space.m)
        }
        .appScreen(title: "Store", subtitle: "") { StoreGoldChip(amount: session.gold) }
        .confirmAction($pending)
        .centerSheet(isPresented: $shortOfGold, title: "Not enough gold") {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false })
        }
        .centerSheet(isPresented: $showInfo, title: "Odds and rules", size: .tallBleed) { LootBoxInfoSheet(kind: .cabinet, others: [.grand, .elite] + BoxKind.cardPacks) }
        .centerSheet(item: $bundleRun, title: "Opening your bundle", size: .tallBleed) { (r: BundleRun) in BundleOpenSequence(run: r) }
        .centerSheet(isPresented: $showRedeem, title: "Redeem a code") {
            RedeemCodeCard(startCode: redeemStart,
                           onGift: { (reward: ServerGiftReward) in showRedeem = false; StorePurchase.afterPopup { gift = reward; showGift = true } },
                           onAppleCode: purchases.offerCodesAvailable ? { showRedeem = false; StorePurchase.afterPopup { showAppleCode = true } } : nil)
        }
        .centerSheet(isPresented: $showGift, title: "Gift received") {
            if let gift { GiftReceivedCard(reward: gift, onDone: { showGift = false }) }
        }
        .offerCodeRedemption(isPresented: $showAppleCode) { _ in Task { await purchases.codeRedeemed() } }
        .task { await session.load(); await purchases.loadProducts() }
    }

    /// A bought bundle is opened straight away, box by box.
    private func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok, case .boxBundle(let b) = good else { return }
            StorePurchase.afterPopup { bundleRun = BundleRun(kind: b.kind, total: b.count) }
        })
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }

    private func boxRow(_ kinds: [BoxKind]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3), spacing: Theme.Space.s) {
            ForEach(kinds, id: \.self) { (kind: BoxKind) in
                NavigationLink { BoxView(kind: kind, paidBoxesAllowed: true) } label: { BoxTile(kind: kind) }
                    .buttonStyle(PressableStyle())
                    .adminPrice(kind: "box", id: kind.rawValue, current: kind.price)
                    .accessibilityIdentifier("store-box-" + kind.rawValue)
            }
        }
        .padding(.horizontal, Theme.Space.m)
    }

    /// Boxes, card packs and the boxes in stock, each a titled row of the same tiles.
    private func lootBoxes(paid: Bool) -> some View {
        let stock: [BoxKind] = BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || paid) }
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Boxes", tint: StoreColors.orange, info: { showInfo = true })
            if paid {
                boxRow(BoxKind.standard.filter { $0.isPaid })
                StoreBand(title: "Card packs", tint: StoreColors.blue).padding(.top, Theme.Space.s)
                boxRow(BoxKind.cardPacks)
            } else {
                Text("Paid boxes are not offered where you are.").textStyle(.caption).padding(.horizontal, Theme.Space.m)
            }
            if !stock.isEmpty {
                StoreBand(title: "Your boxes", tint: StoreColors.cyan).padding(.top, Theme.Space.s)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3), spacing: Theme.Space.s) {
                    ForEach(stock, id: \.self) { (kind: BoxKind) in
                        NavigationLink { BoxView(kind: kind, paidBoxesAllowed: paid) } label: { StockBoxTile(kind: kind, count: session.state.count(kind)) }
                            .buttonStyle(PressableStyle())
                            .accessibilityIdentifier("store-stock-" + kind.rawValue)
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
        }
    }

    private var collectionGroup: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Collection", tint: StoreColors.violet)
            NavigationLink { CabinetView() } label: {
                StoreTile(title: "Artifacts and cards", tint: StoreColors.violet, height: 150, fills: true, wide: true) {
                    if let picture = StoreArt.image("store.band.collection") { StoreFill(picture: picture) }
                } price: {
                    StorePriceLabel(text: "OPEN", minHeight: 36)
                }
            }
            .buttonStyle(PressableStyle())
            .padding(.horizontal, Theme.Space.m)
            .accessibilityLabel("Artifacts and cards")
            .accessibilityIdentifier("store-collection")
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.l) {
                Link("Terms", destination: LedgerLinks.terms).textStyle(.caption)
                Link("Privacy", destination: LedgerLinks.privacy).textStyle(.caption)
            }
            Text(StoreText.goldRule).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.m)
    }
}
