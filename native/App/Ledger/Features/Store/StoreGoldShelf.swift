import SwiftUI
import Countries
import StoreKit
import Simulation

extension PurchaseManager {
    func priceText(_ item: PurchaseItem) -> String {
        price(item) ?? (catalogLoaded ? "Unavailable" : "\u{2026}")
    }

    func extraGold(_ pack: GoldPack) -> Int? {
        guard let base = GoldStore.packs.min(by: { $0.gold < $1.gold }), base.id != pack.id,
              let price = products[PurchaseCatalog.productID(.goldPack(pack.id))]?.price,
              let basePrice = products[PurchaseCatalog.productID(.goldPack(base.id))]?.price else { return nil }
        return GoldCompare.extraPercent(gold: pack.gold, price: price, baseGold: base.gold, basePrice: basePrice)
    }
}

struct StoreGoldShelf: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.popupClose) private var popupClose
    @Environment(\.dynamicTypeSize) private var type
    private let session = StoreSession.shared

    var body: some View {
        let packs: [GoldPack] = GoldStore.packs
        let columns: Int = type.isAccessibilitySize ? 1 : StoreGrid.columns(count: packs.count, most: 3)
        VStack(alignment: .leading, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Gold packs").storeText(.section).accessibilityAddTraits(.isHeader)
                Text("The first time you buy each size you get double").storeText(.note, MBStoreTone.gold)
            }
            .fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: MB.Space.s, alignment: .top), count: columns), spacing: MB.Space.s) {
                ForEach(packs) { (pack: GoldPack) in tile(pack, first: session.state.isFirst(pack)) }
            }
            if let problem = purchases.catalogError {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text(problem).storeText(.body, MBStoreTone.urgent).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await purchases.loadProducts() } }
                        .buttonStyle(MBStoreQuietButtonStyle())
                }
            }
        }
    }

    private func buy(_ pack: GoldPack) {
        MBHaptics.play(.tick)
        purchases.request(.goldPack(pack.id), leaving: popupClose)
    }

    private func blocked(_ pack: GoldPack) -> Bool {
        purchases.isBusy || purchases.price(.goldPack(pack.id)) == nil
    }

    private func tile(_ pack: GoldPack, first: Bool) -> some View {
        let total: String = StoreText.gold(GoldStore.totalGold(pack, firstPurchase: first))
        let doubled: String = first ? "\(pack.gold.whole) + \(GoldStore.firstPurchaseBonus(pack).whole) first time" : ""
        let extra: Int? = purchases.extraGold(pack)
        return Button { buy(pack) } label: {
            VStack(spacing: MB.Space.xs) {
                GoldPackPicture(pack: pack, size: 66)
                Text(total).storeText(.name).lineLimit(1).minimumScaleFactor(0.7)
                if !doubled.isEmpty { Text(doubled).storeText(.note, MBStoreTone.gold).lineLimit(2).minimumScaleFactor(0.7) }
                if let extra { Text(Figures.percentPoints(Double(extra), decimals: 0) + " more gold").storeText(.note, MBStoreTone.soft).lineLimit(2).minimumScaleFactor(0.7) }
                Spacer(minLength: 0)
                Text(purchases.priceText(.goldPack(pack.id))).storeText(.name, MBStoreTone.goldInk)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, MB.Space.xxs)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(Capsule().fill(MBStoreTone.ink))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(MB.Space.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .storeTile(radius: MBStoreTone.tileRadius)
        }
        .buttonStyle(MBPressStyle())
        .disabled(blocked(pack))
        .accessibilityLabel([total, purchases.priceText(.goldPack(pack.id)), doubled, extra.map { GoldCompare.line($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityIdentifier("pack-" + pack.id)
    }
}

struct StoreMoneyShelf: View {
    var money: [MoneySummary]
    var canSellForCash: Bool
    var ask: (GoldGood) -> Void
    var claimFree: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !canSellForCash { Text("Open a game to buy money").storeText(.body, MBStoreTone.soft) }
            if canSellForCash, let first = money.first(where: { !$0.isFree }) {
                Text(StoreText.gold(first.pack.gold) + " is " + first.fact).storeText(.note, MBStoreTone.soft)
            }
            ForEach(money.filter { !$0.isFree }) { (m: MoneySummary) in row(m) }
            ForEach(money.filter { $0.isFree }) { (m: MoneySummary) in row(m) }
            Text("It does not count in the friends' weekly race.").storeText(.note, MBStoreTone.soft).fixedSize(horizontal: false, vertical: true)
            Text(StoreText.goldRule).storeText(.note, MBStoreTone.faint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func title(_ m: MoneySummary) -> String {
        m.isFree ? "Free: " + (m.fact.isEmpty ? "money" : m.fact) + " for an ad" : m.name + ", " + StoreText.gold(m.pack.gold)
    }

    private func notes(_ m: MoneySummary) -> [String] {
        let extra: String = m.isFree ? "" : m.pack.bonusPercent > 0 ? "\(Figures.percentPoints(Double(m.pack.bonusPercent), decimals: 0)) extra" : "A straight swap"
        return [extra, m.counter, m.back ?? ""].filter { !$0.isEmpty }
    }

    private func row(_ m: MoneySummary) -> some View {
        Button { tap(m) } label: {
            HStack(spacing: MB.Space.m) {
                StoreItemPicture(name: "moneypack." + m.pack.id, symbol: m.isFree ? "play.rectangle.fill" : "banknote.fill", size: 52)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title(m)).storeText(.name)
                    Text(notes(m).joined(separator: ", ")).storeText(.note, m.back == nil ? MBStoreTone.soft : MBStoreTone.urgent)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                Text(m.isFree ? "Watch" : m.fact).storeText(.name, MBStoreTone.gold).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(MB.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storeTile(radius: MBStoreTone.tileRadius)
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
