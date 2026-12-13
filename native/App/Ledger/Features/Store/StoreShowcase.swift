import SwiftUI
import Simulation

struct GoldPackPicture: View {
    var pack: GoldPack
    var size: CGFloat

    var body: some View {
        ArtLoaded(source: StoreArt.source(pack.art), size: CGSize(width: size, height: size)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: size, height: size)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: size, height: size)
            case .missing: MBCoin(size: size * 0.8).frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

struct PackTile: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(\.popupClose) private var popupClose
    var pack: GoldPack
    var first: Bool
    var best: Bool
    var popular: Bool = false
    var wide: Bool = false

    var body: some View {
        let gold: Int = GoldStore.totalGold(pack, firstPurchase: first)
        let item: PurchaseItem = .goldPack(pack.id)
        let price: String = purchases.price(item) ?? (purchases.catalogLoaded ? "Unavailable" : "...")
        StoreCard(size: wide ? .wide : .half, name: pack.name, fact: fact(gold), tag: tag,
                  rarity: best ? .legendary : (popular ? .epic : nil), price: StorePricePill(text: price),
                  action: { MBHaptics.play(.tick); purchases.request(item, leaving: popupClose) }) {
            GoldPackPicture(pack: pack, size: 80)
        }
        .disabled(purchases.isBusy || purchases.price(item) == nil)
        .accessibilityIdentifier("pack-" + pack.id)
    }

    private var tag: String? {
        if best { return "Best value" }
        if popular { return "Most popular" }
        return first ? "Bonus" : nil
    }

    private func fact(_ gold: Int) -> String {
        if first { return gold.formatted() + " gold, " + GoldStore.firstPurchaseBonus(pack).formatted() + " of it bonus" }
        let extra: Int = GoldStore.extraPercent(pack)
        return gold.formatted() + " gold" + (extra > 0 ? ", " + extra.formatted() + "% more gold for the money" : "")
    }
}
