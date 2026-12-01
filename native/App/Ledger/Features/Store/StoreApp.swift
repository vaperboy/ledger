import SwiftUI
import StoreKit
import Simulation

struct StoreApp: View {
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store
    private let session = StoreSession.shared
    @State private var showRedeem = false
    @State private var redeemStart = ""
    @State private var showAppleCode = false
    @State private var showInfo = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var bundleRun: BundleRun?
    @State private var moreOpen = false

    var body: some View {
        let paid: Bool = paidBoxesAllowed
        let prices: Int = session.priceVersion
        PhonePageScroll(spacing: Theme.Space.xl) {
            StoreOffersSection(ask: ask).id(prices).storeAppear(0)
            StoreBundlesSection(ask: ask).id(prices).storeAppear(1)
            EventBoxesSection(paid: paid).id(prices)
            lootBoxes(paid: paid).id(prices).storeAppear(2)
            ProPlansView(part: .packs)
            StoreMoneySection(ask: ask)
            cardPacks(paid: paid).id(prices)
            moreRow
            if moreOpen {
                MBRow(title: "Redeem a code", chevron: true, leading: { MBIconView(.store, size: 20, color: MB.brass) }, trailing: { EmptyView() })
                    .contentShape(Rectangle())
                    .onTapGesture { redeemStart = ""; showRedeem = true }
                    .padding(.horizontal, Theme.Space.m)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("store-redeem")
                StoreShelfSection(ask: ask)
                StoreFreeGoldSection()
            }
            ProPlansView(part: .legal)
            footer
        }
        .overlay(alignment: .bottomTrailing) {
            AdGoldBubble().padding(.trailing, Theme.Space.m).padding(.bottom, Theme.Space.m)
        }
        .appScreen(title: "Store", subtitle: "") { StoreGoldChip(amount: session.gold) }
        .mbConfirm($pending)
        .mbSheet(isPresented: $shortOfGold, title: "Not enough gold", detent: .fit) {
            ShortOfGoldCard(needed: shortNeed, onPacks: { shortOfGold = false })
        }
        .mbSheet(isPresented: $showInfo, title: "Odds and rules", detent: .full, bleed: true) { LootBoxInfoSheet(kind: .cabinet, others: [.grand, .elite] + BoxKind.cardPacks) }
        .mbSheet(item: $bundleRun, title: "Opening your bundle", detent: .full, bleed: true) { (r: BundleRun) in BundleOpenSequence(run: r) }
        .mbSheet(isPresented: $showRedeem, title: "Redeem a code", detent: .fit) {
            RedeemCodeCard(startCode: redeemStart,
                           onGift: { (reward: ServerGiftReward) in showRedeem = false; StorePurchase.afterPopup { store.showRewards("Gift received", reward.unlockables) } },
                           onAppleCode: purchases.offerCodesAvailable ? { showRedeem = false; StorePurchase.afterPopup { showAppleCode = true } } : nil)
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

    private func boxRow(_ kinds: [BoxKind], paid: Bool) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.Space.s), count: 3), spacing: Theme.Space.s) {
            ForEach(kinds, id: \.self) { (kind: BoxKind) in
                NavigationLink { BoxView(kind: kind, paidBoxesAllowed: paid) } label: { BoxTile(kind: kind) }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("store-box-" + kind.rawValue)
            }
        }
        .padding(.horizontal, Theme.Space.m)
    }

    /// The rarely used rows (gift codes, the daily shelf, free gold) wait behind one row so a first visit stays short.
    private var moreRow: some View {
        Button {
            MBHaptics.play(.tick)
            withAnimation(Motion.quick(false)) { moreOpen.toggle() }
        } label: {
            HStack {
                Text("More in the store").font(.headline).foregroundStyle(Theme.ivory)
                Spacer(minLength: 0)
                Image(systemName: moreOpen ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Theme.ivoryMuted)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
            .padding(.horizontal, Theme.Space.m)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("More in the store")
        .accessibilityValue(moreOpen ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("store-more")
    }

    private func cardPacks(paid: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Card packs", tint: StoreColors.blue)
            boxRow(BoxKind.cardPacks, paid: paid)
        }
    }

    /// The boxes for sale, then the boxes already in stock, each a titled row of the same tiles.
    private func lootBoxes(paid: Bool) -> some View {
        let stock: [BoxKind] = BoxKind.allCases.filter { session.state.count($0) > 0 && (!$0.isPaid || paid) }
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            StoreBand(title: "Boxes", tint: StoreColors.orange, info: { showInfo = true })
            if !paid {
                Text("Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.").textStyle(.caption).padding(.horizontal, Theme.Space.m)
            }
            boxRow(BoxKind.standard.filter { $0.isPaid }, paid: paid)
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

    private var footer: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.l) {
                Link("Terms", destination: LedgerLinks.terms).textStyle(.caption)
                Link("Privacy", destination: LedgerLinks.privacy).textStyle(.caption)
            }
            Text(StoreText.goldRule).textStyle(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Theme.Space.m)
        // room under the last line so the floating free-gold button never sits on it
        .padding(.bottom, 64)
    }
}
