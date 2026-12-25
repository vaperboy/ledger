import SwiftUI
import GameCore
import Property
import Simulation

struct HomeLineRow: View {
    let icon: MBIcon
    let tint: Color
    let title: String
    let detail: String
    let look: PlayerLook
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.m) {
                MBIconView(icon, size: MB.Icon.m, color: tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(look.tile))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbText(.bodyStrong, color: look.ink).lineLimit(type.isAccessibilitySize ? 4 : 2)
                    if !detail.isEmpty { Text(detail).mbText(.caption, color: look.soft).lineLimit(type.isAccessibilitySize ? 4 : 2) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
    }
}

struct HomeCityCard: View {
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?

    private var town: CityKey? {
        store.engine.map { (e: GameEngine) -> CityKey in CityKey(countryCode: e.state.homeCountryCode, cityID: e.state.player.cityID) }
    }

    var body: some View {
        let changes: [CityChange] = town.map { (t: CityKey) -> [CityChange] in CityNeighbours.shared.away(t) } ?? []
        VStack(alignment: .leading, spacing: 0) {
            if let change = changes.first { changeRow(change, more: changes.count - 1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-city")
        .task(id: town) {
            guard let town, let online, online.isSignedIn else { return }
            await CityNeighbours.shared.load(town, service: online.service)
        }
    }

    static func detail(_ text: String, more: Int) -> String {
        more <= 0 ? text : text + ". \(more) more in town"
    }

    private func changeRow(_ change: CityChange, more: Int) -> some View {
        let words: (String, String) = CityNeighbourWords.changeTitle(change, engine: store.engine)
        return HomeLineRow(icon: .storefront, tint: look.second, title: words.0, detail: Self.detail(words.1, more: more), look: look) {
            guard let town else { return }
            store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: change.placeID))
        }
    }
}
