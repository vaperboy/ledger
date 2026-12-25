import SwiftUI
import Simulation

struct GoldPacksPage: View {
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        ScrollView {
            StoreGoldShelf()
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("gold-packs-page")
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MBStoreTone.navy.ignoresSafeArea())
        .mbScreen(title: "Gold packs", accent: MBAccent.store) {
            MBGoldPill(id: "goldPacks", showsPlus: false)
        }
        .environment(\.mbPlaceGround, .plain(MBStoreTone.navy))
        .task {
            await StoreSession.shared.load()
            if !purchases.catalogLoaded { await purchases.loadProducts() }
        }
    }
}

extension View {
    func goldPacksPage(isPresented: Binding<Bool>) -> some View {
        navigationDestination(isPresented: isPresented) { GoldPacksPage().storeGround() }
    }
}
