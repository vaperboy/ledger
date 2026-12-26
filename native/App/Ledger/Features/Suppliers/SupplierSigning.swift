import SwiftUI
import GameCore
import Simulation

@MainActor
enum SupplierSigning {
    static func choose(store: GameStore, companyID: Int, good: GoodID, sellerID: String) async -> String? {
        guard let engine = store.engine else { return "The game is not loaded." }
        if let listing = engine.supplierServerListing(sellerID: sellerID) {
            guard let offer = engine.supplierOffers(companyID: companyID, good: good).first(where: { $0.sellerID == sellerID }) else {
                return "That offer is no longer there."
            }
            return await GoodsDealsStore.shared.take(store: store, companyID: companyID, listing: listing, quantity: max(1, min(offer.weeklyOrder, offer.freeCapacity)))
        }
        let result: SupplierChoice? = store.act { (e: inout GameEngine) -> SupplierChoice in e.supplierChoose(companyID: companyID, good: good, sellerID: sellerID) }
        if case .refused(let why)? = result { return why }
        return nil
    }
}

struct PriceAgeLine: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var prices = GoodsPriceFeed.shared

    var body: some View {
        if prices.unread, let at = store.engine?.sharedGoodsPricesAt {
            Text("Prices read \(Date(timeIntervalSince1970: at).formatted(.relative(presentation: .named))). Connect for new ones.")
                .mbText(.caption, color: MB.caution)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("supplier-price-age")
        }
    }
}
