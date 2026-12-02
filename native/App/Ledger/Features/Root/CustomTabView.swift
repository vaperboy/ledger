import SwiftUI
import GameCore
import Businesses
import Simulation

struct CustomTabView: View {
    @Environment(GameStore.self) var store

    var body: some View {
        NavigationStack(path: Binding<[NavRoute]>(get: { store.customPath }, set: { store.setCustomPath($0) })) {
            StoreApp()
                .id(store.rootToken(.custom))
                .mbPageUnder(.custom)
                .companyRouteDestinations()
        }
        .accessibilityIdentifier("store-tab")
    }
}
