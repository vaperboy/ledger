import SwiftUI
import StoreKit
import Simulation

@MainActor @Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
}

@MainActor
private enum StoreOpening {
    static var played = false
}

private struct StoreStagger: ViewModifier {
    var index: Int
    var on: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if on { content.mbStagger(index) } else { content }
    }
}

private struct StoreGoldPill: View {
    private let session = StoreSession.shared

    var body: some View {
        let gold: Int = session.gold
        HStack(spacing: MB.Space.s) {
            MBCoin(size: 24)
            Text(gold, format: .number).mbText(.button, color: MB.brassPale).contentTransition(.numericText()).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(Capsule().fill(Color.clear).mbGlass(Capsule()))
        .overlay(Capsule().strokeBorder(MB.cardEdge, lineWidth: MB.Stroke.hair).allowsHitTesting(false))
        .animation(MBMotion.roll, value: gold)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(gold) gold")
        .accessibilityIdentifier("store-gold-pill")
    }
}

private struct BoxPush: Hashable, Identifiable {
    var kind: BoxKind
    var id: String { kind.rawValue }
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
    @State private var bundleRun: BundleRun?
    @State private var boxPush: BoxPush?
    @State private var showSlots = false
    @State private var showPass = false
    @State private var animates = !StoreOpening.played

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
        ScrollViewReader { proxy in
            MBScroll {
                sections(proxy)
            }
            .overlay(alignment: .bottomTrailing) {
                AdGoldBubble().padding(.trailing, MB.Space.m).padding(.bottom, MB.Space.m)
            }
            .onChange(of: focus.target) { _, new in
                guard let new else { return }
                scroll(proxy, to: new)
                focus.target = nil
            }
            .task { await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
            .task(id: summaryKey) { refresh() }
            .onChange(of: session.state.cabinet.items.count) { _, _ in refresh() }
            .task {
                try? await Task.sleep(nanoseconds: 800_000_000)
                StoreOpening.played = true
            }
        }
        .mbScreen(title: "Store", accent: PhoneApp.store.mbAccent) { StoreGoldPill() }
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
        .mbSheet(item: $bundleRun, title: "Opening your bundle", detent: .full, bleed: true) { (r: BundleRun) in BundleOpenSequence(run: r) }
        .mbSheet(isPresented: $showRedeem, title: "Redeem a code", detent: .fit) {
            RedeemCodeCard(startCode: redeemStart,
                           onGift: { (reward: ServerGiftReward) in showRedeem = false; StorePurchase.afterPopup { store.showRewards("Gift received", reward.unlockables) } },
                           onAppleCode: purchases.offerCodesAvailable ? { showRedeem = false; StorePurchase.afterPopup { showAppleCode = true } } : nil)
        }
        .mbSheet(isPresented: $showFreeGold, title: "Free gold", detent: .fit) { StoreFreeGoldSection() }
        .offerCodeRedemption(isPresented: $showAppleCode) { _ in Task { await purchases.codeRedeemed() } }
        .navigationDestination(item: $boxPush) { (p: BoxPush) in BoxView(kind: p.kind, paidBoxesAllowed: summary.paidBoxesAllowed) }
        .navigationDestination(isPresented: $showSlots) { StoreShelfView() }
        .navigationDestination(isPresented: $showPass) { SeasonView().appScreen(title: "Season Pass", subtitle: "Tiers and rewards") }
    }

    @ViewBuilder private func sections(_ proxy: ScrollViewProxy) -> some View {
        StoreOffersSection(offer: summary.offer, ask: ask, openPass: { showPass = true })
            .modifier(StoreStagger(index: 0, on: animates))
        if summary.firstPurchaseOpen {
            StoreCard(size: .wide, name: "Your first gold pack", fact: "Bonus gold on the first pack you buy", scene: .file("offer.firstpurchase"),
                      price: StorePricePill(text: "See packs"), action: { scroll(proxy, to: "store-gold") }) { EmptyView() }
                .modifier(StoreStagger(index: 1, on: animates))
                .accessibilityIdentifier("store-first-visit")
        }
        if !summary.stock.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                StoreSectionHeader(title: "Your boxes")
                grid(summary.stock) { (kind: BoxKind) in stockCard(kind) }
            }
            .modifier(StoreStagger(index: 2, on: animates))
        }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Boxes", info: { showInfo = true })
            if !summary.paidBoxesAllowed {
                Text("Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.").mbText(.caption, color: MB.inkSoft)
            }
            grid(summary.boxes) { (kind: BoxKind) in boxCard(kind) }
        }
        .modifier(StoreStagger(index: 3, on: animates))
        EventBoxesSection(boxes: summary.eventBoxes, ends: summary.eventEnds, open: { (kind: BoxKind) in boxPush = BoxPush(kind: kind) })
            .modifier(StoreStagger(index: 4, on: animates))
        StoreBundlesSection(bundles: summary.bundles, ask: ask)
            .modifier(StoreStagger(index: 5, on: animates))
        ProPlansView(part: .packs).id("store-gold")
        StoreMoneySection(money: summary.money, canSellForCash: session.canSellForCash, ask: ask, claimFree: claimFree)
            .modifier(StoreStagger(index: 7, on: animates))
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Card packs")
            grid(summary.cardPacks) { (kind: BoxKind) in boxCard(kind) }
        }
        .modifier(StoreStagger(index: 8, on: animates))
        StoreShelfSection(picks: summary.shelf, owned: summary.shelfOwned, ask: askShelf)
            .modifier(StoreStagger(index: 9, on: animates))
        moreCard.modifier(StoreStagger(index: 10, on: animates))
        ProPlansView(part: .offers).modifier(StoreStagger(index: 11, on: animates))
        footer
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
            MBBadge(count: session.state.count(kind)).padding(9).allowsHitTesting(false)
        }
        .accessibilityIdentifier("store-stock-" + kind.rawValue)
    }

    private var moreCard: some View {
        VStack(spacing: 0) {
            MBRowStack {
                Button { MBHaptics.play(.tick); redeemStart = ""; showRedeem = true } label: {
                    MBRow(title: "Redeem a code", chevron: true) { MBIconView(.gift, size: MB.Icon.m, color: MB.brass) }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("store-redeem")
                Button { MBHaptics.play(.tick); showSlots = true } label: {
                    MBRow(title: "Save slots", chevron: true) { MBIconView(.store, size: MB.Icon.m, color: MB.brass) }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("store-slots")
                Button { MBHaptics.play(.tick); showFreeGold = true } label: {
                    MBRow(title: "Free gold", chevron: true) { MBIconView(.coin, size: MB.Icon.m, color: MB.brass) }
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("store-free-gold")
            }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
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
            Text(StoreText.goldRule).mbText(.caption).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, MB.Space.tabBarClearance)
    }

    private func refresh() {
        summary = StoreSummary.make(session: session, season: season, purchases: purchases, ads: ads,
                                    premium: season.premiumOpen(plus: ent.isPlus, founder: ent.isFounder), paidBoxesAllowed: paidBoxesAllowed)
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String) {
        withAnimation(MBMotion.enter) { proxy.scrollTo(id, anchor: .top) }
    }

    private func claimFree() {
        Task {
            if await ads.watchForFreeMoney(), await session.claimFreeMoney() { MBHaptics.play(.rewardRise) }
        }
    }

    private func ask(_ good: GoldGood) {
        StorePurchase.ask(good, pending: $pending, onShort: { (price: Int) in shortNeed = price; shortOfGold = true }, then: { (ok: Bool) in
            guard ok, case .boxBundle(let b) = good else { return }
            StorePurchase.afterPopup { bundleRun = BundleRun(kind: b.kind, total: b.count) }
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
