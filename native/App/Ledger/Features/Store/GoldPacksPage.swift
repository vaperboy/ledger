import SwiftUI
import Simulation

struct GoldPacksPage: View {
    @Environment(PurchaseManager.self) private var purchases
    @Environment(GameStore.self) private var store

    private var adLine: String {
        let terms: ServerStoreInfo.AdTerms? = StoreSession.shared.adTerms
        let gold: Int = terms?.gold ?? terms?.baseGold ?? 1
        let left: Int = terms?.left ?? terms?.perDay ?? 10
        return "\(StoreText.gold(gold)) each time, \(left) left today"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: MB.Space.m) {
                StoreHeadline(title: "Gold buys looks and boxes", line: "It never turns into real money.")
                HStack(spacing: MB.Space.s) {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Free: watch a short ad").storeText(.name)
                        Text(adLine).storeText(.note, MBStoreTone.soft)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    AdGoldBubble(listed: true)
                }
                .padding(MB.Space.m)
                .storeTile(edge: MBStoreTone.gold.opacity(0.5), radius: MBStoreTone.tileRadius)
                StoreRowLink(title: "More free gold", note: "Levels, pass, friends", identifier: "store-free-gold") { store.push(.storePage(.freeGold)) }
                StoreGoldShelf()
                StoreRowLink(title: "Swap for game money", identifier: "store-swap") { store.push(.storePage(.swap)) }
                StoreLegalFooter()
            }
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.m)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("gold-packs-page")
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MBStoreTone.navy.ignoresSafeArea())
        .mbScreen(title: "Gold", accent: MBAccent.store) {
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
