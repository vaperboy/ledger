import SwiftUI
import StoreKit
import Simulation

@MainActor @Observable
final class StoreFocus {
    static let shared = StoreFocus()
    var target: String?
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
    @State private var showAppleCode = false
    @State private var showInfo = false
    @State private var showFreeGold = false
    @State private var pending: PendingAction?
    @State private var shortOfGold = false
    @State private var shortNeed = 0
    @State private var stageRequest: BoxStageRequest?
    @State private var part: StorePart = .featured
    @State private var goldToday = 0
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
        MBPager(items: StorePart.allCases, selection: $part) { (p: StorePart) in
            MBScroll(lazy: false) {
                if p == .gold { goldSummary }
                if !summary.stock.isEmpty { stockRow }
                page(p)
            }
        }
        .onChange(of: focus.target) { _, _ in takeFocus() }
        .onAppear { takeFocus() }
        .task { await session.load(); if !purchases.catalogLoaded { await purchases.loadProducts() } }
        .task(id: summaryKey) { refresh() }
        .onChange(of: session.state.cabinet.items.count) { _, _ in refresh() }
        .onChange(of: GoldDayKey(gold: session.gold, loaded: session.loaded), initial: true) { _, key in
            if key.loaded { goldToday = GoldDay.change(key.gold) }
        }
        .mbScreen(title: "Store", accent: MBAccent.store, showsBack: false, pinned: { segments }) {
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
        .offerCodeRedemption(isPresented: $showAppleCode) { _ in Task { await purchases.codeRedeemed() } }
    }

    private var goldSummary: some View {
        let boxes: Int = session.state.boxes.values.reduce(0, +)
        let change: String = goldToday == 0 ? "No change today" : (goldToday > 0 ? "Up " : "Down ") + abs(goldToday).formatted() + " today"
        let tone: Color = goldToday == 0 ? MB.inkSoft : (goldToday > 0 ? MB.gain : MB.loss)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                MBIconView(.coin, size: 20, color: MB.brassHi)
                Text(session.gold.formatted()).mbText(.bigFigure).contentTransition(.numericText())
                Spacer(minLength: MB.Space.s)
                Text(change).mbText(.caption, color: tone).lineLimit(1)
            }
            HStack(spacing: MB.Space.l) {
                goldFigure("Free", session.available)
                goldFigure("Boxes", boxes)
                goldFigure("Pass tier", season.pass.tier)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("store-gold-headline")
    }

    private func goldFigure(_ label: String, _ value: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
            Text(label).mbText(.micro, color: MB.inkSoft)
            Text(value.formatted()).mbText(.smallFigure).monospacedDigit()
        }
        .lineLimit(1)
    }

    private var segments: some View {
        MBSegmented(selection: $part, items: StorePart.allCases, title: { (p: StorePart) -> String in p.rawValue }, style: .tabs, label: "Store",
                    identifier: { (p: StorePart) -> String in "store-part-" + p.rawValue.lowercased() })
            .padding(.horizontal, MB.Space.page)
            .padding(.bottom, MB.Space.xs)
    }

    private var stockRow: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Your boxes", actionTitle: openAllTitle, action: openAll)
            MBHScroll(spacing: MB.Space.gutter) {
                ForEach(summary.stock, id: \.self) { (kind: BoxKind) in
                    stockCard(kind)
                        .containerRelativeFrame(.horizontal) { (w: CGFloat, _: Axis) -> CGFloat in (w - MB.Space.page - MB.Space.gutter * 2) / 2.5 }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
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
        StoreOffersSection(offer: summary.offer, ask: ask, openPass: { store.openGoals(tab: .season) })
        if summary.firstPurchaseOpen {
            StoreCard(size: .wide, name: "Your first gold pack", fact: "Bonus gold on the first pack you buy", scene: .file("offer.firstpurchase"), sceneMode: .fit,
                      price: StorePricePill(text: "See packs"), action: { part = .gold }) { EmptyView() }
                .accessibilityIdentifier("store-first-visit")
        }
        EventBoxesSection(boxes: summary.eventBoxes, ends: summary.eventEnds, open: { (kind: BoxKind) in store.push(.box(kind)) })
        StoreShelfSection(picks: summary.shelf, owned: summary.shelfOwned, preview: { (c: GoldCosmetic) in tryOn = TryOnRequest(c.item, rarity: MBRarity(c.rarity)) })
        StoreBundlesSection(bundles: summary.bundles, ask: ask)
    }

    @ViewBuilder private var boxes: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreSectionHeader(title: "Boxes", info: { showInfo = true })
            if !summary.paidBoxesAllowed {
                Text("Where you are, boxes are sold with X-ray: you see the item inside first and buy that item.").mbText(.caption, color: MB.inkSoft)
            }
            grid(summary.boxes) { (kind: BoxKind) in boxCard(kind) }
        }
        EventBoxesSection(boxes: summary.eventBoxes, ends: summary.eventEnds, open: { (kind: BoxKind) in store.push(.box(kind)) })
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

    @ViewBuilder private var cosmetics: some View {
        StoreShelfSection(picks: summary.shelf, owned: summary.shelfOwned, preview: { (c: GoldCosmetic) in tryOn = TryOnRequest(c.item, rarity: MBRarity(c.rarity)) })
        SkinShelfSection(preview: { (r: SeasonReward) in tryOn = TryOnRequest(r) })
    }

    @ViewBuilder private var plans: some View {
        ProPlansView(part: .offers)
        VStack(spacing: 0) {
            MBRowStack {
                if purchases.offerCodesAvailable {
                    rowButton("Redeem a code", icon: .gift, identifier: "store-redeem") { showAppleCode = true }
                }
                rowButton("Save slots", icon: .store, identifier: "store-slots") { store.push(.storeShelf) }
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
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.gutter), GridItem(.flexible())], spacing: MB.Space.gutter) {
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
                withTransaction(t) { stageRequest = .open(b.kind, count: 1) }
            }
        })
    }

    private var paidBoxesAllowed: Bool {
        if case .open(let paid) = StoreGate.access(countryCode: online.profile?.countryCode) { return paid }
        return false
    }
}

private struct GoldDayKey: Equatable {
    let gold: Int
    let loaded: Bool
}

private enum GoldDay {
    private static let dayKey = "ledger.goldDay"
    private static let startKey = "ledger.goldDayStart"

    static func change(_ gold: Int) -> Int {
        let today: Double = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        let defaults = UserDefaults.standard
        if defaults.double(forKey: dayKey) != today {
            defaults.set(today, forKey: dayKey)
            defaults.set(gold, forKey: startKey)
        }
        return gold - defaults.integer(forKey: startKey)
    }
}
