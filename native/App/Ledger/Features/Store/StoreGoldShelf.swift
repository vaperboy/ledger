import SwiftUI
import StoreKit
import Simulation

struct StoreGoldShelf: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

    var body: some View {
        let first: Bool = !session.state.firstPurchaseDone
        let packs: [GoldPack] = GoldStore.packs.sorted { (a: GoldPack, b: GoldPack) -> Bool in a.gold > b.gold }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let lead = packs.first { featured(lead, first: first) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 1 : StoreGrid.columns(count: packs.count - 1, most: 3)), spacing: MB.Space.s) {
                ForEach(packs.dropFirst().reversed()) { (pack: GoldPack) in small(pack, first: first) }
            }
            if let problem = purchases.catalogError {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(problem).storeText(.body, MBStoreTone.urgent).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await purchases.loadProducts() } }
                        .buttonStyle(MBStoreQuietButtonStyle())
                }
            }
        }
        .padding(.horizontal, MBStoreTone.side)
        .padding(.vertical, MB.Space.page)
        .background { band }
    }

    private var band: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [MBStoreTone.goldBandTop, MBStoreTone.goldBandBottom], startPoint: .top, endPoint: .bottom)
            MBStoreRays(color: MBStoreTone.goldRay, size: 460, strength: 0.45).offset(x: -90, y: 70)
            RadialGradient(colors: [MBStoreTone.goldLo.opacity(0.7), .clear], center: .center, startRadius: 0, endRadius: 130)
                .frame(width: 260, height: 260)
                .offset(x: 40, y: -56)
        }
        .clipped()
    }

    private func money(_ pack: GoldPack) -> Decimal? {
        purchases.products[PurchaseCatalog.productID(.goldPack(pack.id))]?.price
    }

    private func comparison(_ pack: GoldPack) -> String? {
        guard let base = GoldStore.packs.min(by: { $0.gold < $1.gold }), base.id != pack.id,
              let price = money(pack), let basePrice = money(base),
              let percent = GoldCompare.extraPercent(gold: pack.gold, price: price, baseGold: base.gold, basePrice: basePrice) else { return nil }
        return GoldCompare.line(percent)
    }

    private func gold(_ pack: GoldPack, first: Bool) -> String {
        StoreText.gold(GoldStore.totalGold(pack, firstPurchase: first))
    }

    private func bonus(_ pack: GoldPack, first: Bool) -> String? {
        first ? "Includes " + GoldStore.firstPurchaseBonus(pack).formatted() + " extra on your first pack" : nil
    }

    private func priceText(_ pack: GoldPack) -> String {
        purchases.price(.goldPack(pack.id)) ?? (purchases.catalogLoaded ? "Unavailable" : "\u{2026}")
    }

    private func buy(_ pack: GoldPack) {
        MBHaptics.play(.tick)
        purchases.request(.goldPack(pack.id), leaving: popupClose)
    }

    private func blocked(_ pack: GoldPack) -> Bool {
        purchases.isBusy || purchases.price(.goldPack(pack.id)) == nil
    }

    private func featured(_ pack: GoldPack, first: Bool) -> some View {
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.l)) : AnyLayout(HStackLayout(spacing: MB.Space.s))
        return layout {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(gold(pack, first: first)).storeText(.title).accessibilityAddTraits(.isHeader)
                if let line = comparison(pack) { Text(line).storeText(.body) }
                if let line = bonus(pack, first: first) { Text(line).storeText(.note, MBStoreTone.gold) }
                Button(priceText(pack)) { buy(pack) }
                    .buttonStyle(MBStoreGoldButtonStyle(height: MB.Space.touch))
                    .disabled(blocked(pack))
                    .accessibilityLabel("Buy " + gold(pack, first: first) + " for " + priceText(pack))
                    .accessibilityIdentifier("pack-" + pack.id)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            GoldPackPicture(pack: pack, size: 112)
                .mbDrop(0.45, radius: 14, y: 8)
        }
    }

    private func small(_ pack: GoldPack, first: Bool) -> some View {
        Button { buy(pack) } label: {
            VStack(spacing: MB.Space.xs) {
                GoldPackPicture(pack: pack, size: 66)
                Text(gold(pack, first: first)).storeText(.name).lineLimit(1).minimumScaleFactor(0.8)
                if let line = bonus(pack, first: first) { Text(line).storeText(.note, MBStoreTone.gold) }
                Spacer(minLength: 0)
                Text(priceText(pack)).storeText(.name, MBStoreTone.goldInk)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, MB.Space.xxs)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Capsule().fill(MBStoreTone.ink))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(fill: MBStoreTone.goldRay.opacity(0.14), edge: MBStoreTone.goldRay.opacity(0.4))
        }
        .buttonStyle(MBPressStyle())
        .disabled(blocked(pack))
        .accessibilityLabel(spoken(pack, first: first))
        .accessibilityIdentifier("pack-" + pack.id)
    }

    private func spoken(_ pack: GoldPack, first: Bool) -> String {
        let parts: [String] = [gold(pack, first: first), priceText(pack), comparison(pack) ?? "", bonus(pack, first: first) ?? ""]
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

struct StoreMoneyShelf: View {
    var money: [MoneySummary]
    var canSellForCash: Bool
    var ask: (GoldGood) -> Void
    var claimFree: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreShelfTitle(title: "Money")
            if !canSellForCash { Text("Open a game to buy money").storeText(.body, MBStoreTone.soft) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), spacing: MBStoreTone.gap) {
                ForEach(money) { (m: MoneySummary) in tile(m) }
            }
            Text(StoreText.goldRule).storeText(.note, MBStoreTone.faint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ m: MoneySummary) -> some View {
        Button { tap(m) } label: {
            VStack(spacing: MB.Space.xs) {
                StoreItemPicture(name: "moneypack." + m.pack.id, symbol: m.isFree ? "play.rectangle.fill" : "banknote.fill", size: 88)
                    .mbDrop(0.4, radius: 10, y: 6)
                Text(m.name).storeText(.name)
                if !m.fact.isEmpty { Text(m.fact).storeText(.note, MBStoreTone.soft) }
                if let tag = m.tag { Text(tag).storeText(.note, MBStoreTone.gold) }
                if let back = m.back { Text(back).storeText(.note, MBStoreTone.urgent) }
                if !m.counter.isEmpty { Text(m.counter).storeText(.note, MBStoreTone.faint) }
                Spacer(minLength: 0)
                HStack(spacing: MB.Space.xs) {
                    if m.isFree {
                        Text("Free").storeText(.name, MBStoreTone.gold)
                    } else {
                        MBCoin(size: 16)
                        Text(m.pack.gold.formatted()).storeText(.name, MBStoreTone.gold).monospacedDigit()
                    }
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(fill: MBStoreTone.moneyRay.opacity(0.14), edge: MBStoreTone.moneyRay.opacity(0.35))
        }
        .buttonStyle(MBPressStyle())
        .disabled(!m.open && m.back == nil)
        .opacity(!m.open && m.back == nil ? 0.6 : 1)
        .accessibilityIdentifier(m.isFree ? "money-free" : "money-" + m.pack.id)
    }

    private func tap(_ m: MoneySummary) {
        if let back = m.back {
            MBHaptics.play(.refuse)
            store.tell("", "Sold out. " + back + ".", tone: "warn")
        } else if m.isFree {
            claimFree()
        } else {
            ask(.moneyPack(m.pack))
        }
    }
}
