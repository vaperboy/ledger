import SwiftUI
import Simulation

struct PackTile: View {
    @Environment(PurchaseManager.self) private var purchases
    var pack: GoldPack
    var first: Bool
    var best: Bool
    var popular: Bool = false
    var wide: Bool = false

    var body: some View {
        let gold: Int = GoldStore.totalGold(pack, firstPurchase: first)
        let item: PurchaseItem = .goldPack(pack.id)
        let price: String = purchases.price(item) ?? (purchases.catalogLoaded ? "Unavailable" : "...")
        StoreCard(size: wide ? .wide : .half, name: pack.name, fact: "+" + gold.formatted() + " gold", tag: tag,
                  rarity: best ? .legendary : (popular ? .epic : nil), price: StorePricePill(text: price),
                  action: { MBHaptics.play(.tick); purchases.request(item) }) {
            packArt
        }
        .disabled(purchases.isBusy || purchases.price(item) == nil)
        .accessibilityIdentifier("pack-" + pack.id)
    }

    @ViewBuilder private var packArt: some View {
        ArtLoaded(source: StoreArt.source(pack.art), size: CGSize(width: 80, height: 80)) { phase in
            switch phase {
            case .image(let picture): picture.resizable().scaledToFit().frame(width: 80, height: 80).accessibilityHidden(true)
            case .loading: ArtPlaceholder(shape: .rounded(0.22)).frame(width: 80, height: 80)
            case .missing: MBCoin(size: 64)
            }
        }
    }

    private var tag: String? {
        if best { return "Best value" }
        if popular { return "Popular" }
        return first ? "Bonus" : nil
    }
}
