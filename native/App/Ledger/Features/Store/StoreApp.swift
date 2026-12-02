import SwiftUI
import StoreKit
import Simulation

@MainActor @Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
}

private struct BoxPush: Hashable, Identifiable {
    var kind: BoxKind
    var id: String { kind.rawValue }
}

enum StorePart: String, CaseIterable, Hashable {
    case featured = "Featured", boxes = "Boxes", gold = "Gold", cosmetics = "Cosmetics", plans = "Plans"

    init?(target: String) {
        switch target {
        case "store-offer": self = .featured
        case "store-boxes": self = .boxes
        case "store-gold": self = .gold
        case "store-shelf": self = .cosmetics
        case "store-plans": self = .plans
        default: return nil
        }
    }
}

struct StoreApp: View {
    @Environment(OnlineSession.self) private var online
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store
    @Environment(AdCoordinator.self) private var ads
    @Environment(Entitlements.self) private var ent
    @Environment(\.openURL) private var openURL
    @ObservedObject private var season = SeasonModel.shared
    private let session = StoreSession.shared
    private let focus = StoreFocus.shared
    @State private var summary = StoreSummary()
    @State private var showRedeem = false
    @State private var redeemStart = ""
    @State private var showAppleCode = false
    @State private var showInfo = false
    @State private var showFreeGold = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var stageRequest: BoxStageRequest?
    @State private var boxPush: BoxPush?
    @State private var showSlots = false
    @State private var showPass = false
    @State private var part: StorePart = .featured

    private var summaryKey: Int {
        var h = Hasher()
        h.combine(session.priceVersion)
        h.combine(purchases.catalogLoaded)
        h.combine(season.pass.owned.count)
        h.combine(season.pass.tier)
        h.combine(session.state.firstPurchaseDone)
        h.combine(ads.freeMoneyLeft)
        return h.finalize()
    }

    var body: some View {
        VStack(spacing: MB.Space.s) {
            if !summary.stock.isEmpty { stockRow }
            MBSegmented(selection: $part, items: StorePart.allCases, title: { (p: StorePart) -> String in p.rawValue }, style: .tabs, label: "Store",
                        identifier: { (p: StorePart) -> String in "store-part-" + p.rawValue.lowercased() })
                .padding(.horizontal, MB.Space.page)
            MBPager(items: StorePart.allCases, selection: $part) { (p: StorePart) in
                MBScroll { page(p) }
            }
        }
        .onChange(of: focus.target) { _, _ in takeFocus() }
        .onAppear { takeFocus() }
        .task { await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
        .task(id: summaryKey) { refresh() }
        .onChange(of: session.state.cabinet.items.count) { _, _ in refresh() }
        .mbScreen(title: "Store", accent: PhoneApp.store.mbAccent) {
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
        .mbSheet(isPresented: $showRedeem, title: "Redeem a code", detent: .fit) {
            RedeemCodeCard(startCode: redeemStart,
                           onGift: { (reward: ServerGiftReward) in showRedeem = false; StorePurchase.afterPopup { store.showRewards("Gift received", reward.unlockables) } },
                           onAppleCode: purchases.offerCodesAvailable ? { showRedeem = false; StorePurchase.afterPopup { showAppleCode = true } } : nil)
        }
        .mbSheet(isPresented: $showFreeGold, title: "Free gold", detent: .fit) { StoreFreeGoldSection() }
        .offerCodeRedemption(isPresented: $showAppleCode) { _ in Task { await purchases.codeRedeemed() } }
        .navigationDestination(item: $boxPush) { (p: BoxPush) in BoxView(kind: p.kind) }
        .navigationDestination(isPresented: $showSlots) { StoreShelfView() }
        .navigationDestination(isPresented: $showPass) { SeasonView() }
    }

    private var stockRow: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text("Your boxes").mbText(.cardTitle).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { store.openAllBoxes() } label: { Text("Open all") }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .accessibilityIdentifier("store-open-all")
            }
            .padding(.horizontal, MB.Space.page)
            ScrollView(.horizontal) {
                LazyHStack(spacing: MB.Space.gutter) {
                    ForEach(summary.stock, id: \.self) { (kind: BoxKind) in
                        stockCard(kind).frame(width: 156)
                    }
                }
                .padding(.horizontal, MB.Space.page)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func page(_ p: StorePart) -> some View {
        switch p {
        case .featured: featured
        case .boxes: boxes
        case .gold: gold
        case .cosmetics: cosmetics
        case .plans: plans
        }
    }

    @ViewBuilder private var featured: some View {
        StoreOffersSection(offer: summary.offer, ask: ask, openPass: { showPass = true })
        if summary.firstPurchaseOpen {
            StoreCard(size: .wide, name: "Your first gold pack", fact: "Bonus gold on the first pack you buy", scene: .file("offer.firstpurchase"),
                      price: StorePricePill(text: "See packs"), action: { part = .gold }) { EmptyView() }
                .accessibilityIdentifier("store-first-visit")
        }
    }

    @ViewBuilder private var boxes: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Boxes", info: { showInfo = true })
            if !summary.paidBoxesAllowed {
                Text("Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.").mbText(.caption, color: MB.inkSoft)
            }
            grid(summary.boxes) { (kind: BoxKind) in boxCard(kind) }
        }
        EventBoxesSection(boxes: summary.eventBoxes, ends: summary.eventEnds, open: { (kind: BoxKind) in boxPush = BoxPush(kind: kind) })
        StoreBundlesSection(bundles: summary.bundles, ask: ask)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Card packs")
            grid(summary.cardPacks) { (kind: BoxKind) in boxCard(kind) }
        }
    }

    @ViewBuilder private var gold: some View {
        ProPlansView(part: .packs)
        StoreMoneySection(money: summary.money, canSellForCash: session.canSellForCash, ask: ask, claimFree: claimFree)
        row("Free gold", icon: .coin, identifier: "store-free-gold") { showFreeGold = true }
        Text(StoreText.goldRule).mbText(.caption).fixedSize(horizontal: false, vertical: true)
    }

    private var cosmetics: some View {
        StoreShelfSection(picks: summary.shelf, owned: summary.shelfOwned, ask: askShelf)
    }

    @ViewBuilder private var plans: some View {
        ProPlansView(part: .offers)
        VStack(spacing: 0) {
            MBRowStack {
                rowButton("Redeem a code", icon: .gift, identifier: "store-redeem") { redeemStart = ""; showRedeem = true }
                rowButton("Save slots", icon: .store, identifier: "store-slots") { showSlots = true }
            }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
        footer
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

    private func grid(_ kinds: [BoxKind], @ViewBuilder card: @escaping (BoxKind) -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
            ForEach(kinds, id: \.self) { (kind: BoxKind) in card(kind) }
        }
    }

    private func boxCard(_ kind: BoxKind) -> some View {
        StoreCard(name: kind.title, rarity: kind.storeRarity, price: StorePricePill(gold: kind.price), action: { boxPush = BoxPush(kind: kind) }) {
            BoxPicture(kind: kind, size: 64)
        }
        .accessibilityIdentifier("store-box-" + kind.rawValue)
    }

    private func stockCard(_ kind: BoxKind) -> some View {
        StoreCard(name: kind.title, tag: "Ready to open", rarity: kind.storeRarity, price: StorePricePill(text: "Open"), action: { boxPush = BoxPush(kind: kind) }) {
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
        summary = StoreSummary.make(session: session, season: season, purchases: purchases, ads: ads,
                                    premium: season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder), paidBoxesAllowed: paidBoxesAllowed)
    }

    private func takeFocus() {
        guard let target = focus.target, let next = StorePart(target: target) else { return }
        part = next
        focus.target = nil
    }

    private func claimFree() {
        Task {
            if await ads.watchForFreeMoney(), await session.claimFreeMoney() { MBHaptics.play(.rewardRise) }
        }
    }

    private func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok, case .boxBundle(let b) = good else { return }
            StorePurchase.afterPopup {
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { stageRequest = .bundle(b.kind, total: b.count) }
            }
        })
    }

    private func askShelf(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok, case .cosmetic(let c) = good else { return }
            refresh()
            StorePurchase.afterPopup { store.showRewards("Bought", [Unlockable(c)]) }
        })
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }
}
