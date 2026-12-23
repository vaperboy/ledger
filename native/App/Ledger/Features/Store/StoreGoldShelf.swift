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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), spacing: MB.Space.s) {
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
        .padding(MBStoreTone.side)
        .background {
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [MBStoreTone.goldBandTop, MBStoreTone.goldBandBottom], startPoint: .top, endPoint: .bottom)
                MBStoreRays(color: MBStoreTone.goldRay, size: 460, strength: 0.3).offset(x: 160, y: -160)
            }
            .clipped()
        }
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
        let layout: AnyLayout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.l)) : AnyLayout(HStackLayout(spacing: MB.Space.l))
        return layout {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text(gold(pack, first: first)).storeText(.title).accessibilityAddTraits(.isHeader)
                if let line = comparison(pack) { Text(line).storeText(.body) }
                if let line = bonus(pack, first: first) { Text(line).storeText(.note, MBStoreTone.gold) }
                Button(priceText(pack)) { buy(pack) }
                    .buttonStyle(MBStoreGoldButtonStyle(height: 48))
                    .disabled(blocked(pack))
                    .accessibilityLabel("Buy " + gold(pack, first: first) + " for " + priceText(pack))
                    .accessibilityIdentifier("pack-" + pack.id)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            GoldPackPicture(pack: pack, size: 120)
        }
    }

    private func small(_ pack: GoldPack, first: Bool) -> some View {
        Button { buy(pack) } label: {
            VStack(spacing: MB.Space.xs) {
                GoldPackPicture(pack: pack, size: 62)
                Text(gold(pack, first: first)).storeText(.name)
                if let line = comparison(pack) { Text(line).storeText(.note, MBStoreTone.soft) }
                if let line = bonus(pack, first: first) { Text(line).storeText(.note, MBStoreTone.gold) }
                Spacer(minLength: 0)
                Text(priceText(pack)).storeText(.name, MBStoreTone.goldInk)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(MBStoreTone.ink))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(fill: MBStoreTone.navy.opacity(0.45), edge: MBStoreTone.gold.opacity(0.4))
        }
        .buttonStyle(MBPressStyle())
        .disabled(blocked(pack))
        .accessibilityIdentifier("pack-" + pack.id)
    }
}

struct StoreMoneyShelf: View {
    var money: [MoneySummary]
    var canSellForCash: Bool
    var ask: (GoldGood) -> Void
    var claimFree: () -> Void
    var freeGold: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            StoreShelfTitle(title: "Money")
            if !canSellForCash { Text("Open a game to buy money").storeText(.body, MBStoreTone.soft) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MBStoreTone.gap, alignment: .top), count: type.isAccessibilitySize ? 1 : 2), spacing: MBStoreTone.gap) {
                ForEach(money) { (m: MoneySummary) in tile(m) }
            }
            Button("Free gold") { MBHaptics.play(.tick); freeGold() }
                .buttonStyle(MBStoreQuietButtonStyle(wide: true))
                .accessibilityIdentifier("store-free-gold")
            Text(StoreText.goldRule).storeText(.note, MBStoreTone.faint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ m: MoneySummary) -> some View {
        Button { tap(m) } label: {
            VStack(spacing: MB.Space.xs) {
                StoreItemPicture(name: "moneypack." + m.pack.id, symbol: m.isFree ? "play.rectangle.fill" : "banknote.fill", size: 72)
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
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile()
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

struct StoreFreeGoldSection: View {
    private let session = StoreSession.shared

    var body: some View {
        let t: ServerStoreInfo.AdTerms? = session.adTerms
        let base: Int = t?.baseGold ?? 1
        let plus: Int = t?.supporterGold ?? 2
        let wait: Int = (t?.baseCooldown ?? 300) / 60
        let shortWait: Int = (t?.supporterCooldown ?? 180) / 60
        let perDay: Int = t?.perDay ?? 10
        let ads: Int = t?.supporterAds ?? 50
        let watched: Int = min(t?.watched ?? 0, ads)
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Tap the round ad button on Home or here: one ad pays \(StoreText.gold(base)), up to \(perDay) ads a day, with \(wait) minutes between ads.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Text("Buy anything with real money, or watch \(ads) ads, and you become a Supporter for good: a Supporter badge on your player card, \(StoreText.gold(plus)) per ad instead of \(base), and \(shortWait) minutes between ads instead of \(wait). That is all: no edge in the game.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MB.Space.m) {
                SupporterMark()
                if session.isSupporter {
                    Text("You are a Supporter").mbText(.name)
                } else if t != nil {
                    MBRingGauge(value: Double(watched) / Double(max(1, ads)), label: "Ads watched", tone: .brass, size: .s44)
                    Text("Ads watched \(watched) of \(ads)").mbText(.name).monospacedDigit()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("store-supporter-rules")
    }
}
