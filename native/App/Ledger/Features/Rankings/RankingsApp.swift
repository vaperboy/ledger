import SwiftUI
import GameCore
import Countries
import Events
import Businesses
import Simulation

struct RankingsApp: View {
    @Environment(GameStore.self) var store

    var body: some View {
        Group {
            if store.engine != nil { RankingsBoards() } else { Color.clear }
        }
        .accessibilityIdentifier("rankings-app")
        .mbScreen(title: "Rankings", accent: PhoneApp.rankings.mbAccent, showsBack: true, pinned: { PhoneTabBar() }, trailing: { EmptyView() })
    }
}

