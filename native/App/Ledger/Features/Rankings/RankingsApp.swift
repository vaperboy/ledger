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
            if let e = store.engine {
                if FeatureUnlocks.isUnlocked(.rankings, e.state) { RankingsBoards() } else { RankingsBeforeUnlock() }
            } else {
                Color.clear
            }
        }
        .accessibilityIdentifier("rankings-app")
        .peoplePage(title: "Rankings") { RankHeader() }
    }
}

struct RankingsBeforeUnlock: View {
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @State private var friendsShown = false

    var body: some View {
        MBScroll {
            VStack(spacing: 0) {
                FriendRaceBoard(onFriends: { friendsShown = true })
                RankHeading(title: "All players")
                Text(FeatureUnlocks.lockLine(.rankings))
                    .mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, MB.Space.stageSide)
                    .padding(.vertical, MB.Space.m)
                    .accessibilityIdentifier("rankings-locked")
            }
            .padding(.horizontal, -MB.Space.page)
        }
        .navigationDestination(isPresented: $friendsShown) { FriendsScreen().environment(store).environment(online) }
    }
}

