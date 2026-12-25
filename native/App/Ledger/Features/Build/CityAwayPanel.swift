import SwiftUI
import GameCore
import Property
import Simulation

struct CityNeighbourPanel: View {
    var town: CityKey
    var regular: AnyView
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var looked = false

    private var shared: CityNeighbours { CityNeighbours.shared }

    var body: some View {
        let away: [CityChange] = shared.away(town)
        Group {
            if !away.isEmpty {
                awayCard(away)
            } else if !looked, let opening = shared.openParty(town) {
                CityPartyCard(town: town, opening: opening) {
                    shared.closedParties.insert(opening.placeID)
                }
            } else {
                regular
            }
        }
        .task(id: town) {
            let now: Double = Date().timeIntervalSince1970
            if store.engine?.dueCityUseChanges(now: now).isEmpty == false { store.act { (e: inout GameEngine) in e.finishCityUseChanges(now: now) } }
            guard let online, online.isSignedIn else { return }
            await shared.load(town, service: online.service)
        }
    }

    private func awayCard(_ changes: [CityChange]) -> some View {
        let read: CityMapRead? = store.cityMapSummary(town)?.read
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("While you were away").mbFace(17, 800, MB.ink, .title)
                    Text("Near your places, closest first").mbFace(12, 500, MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                Button {
                    shared.dismissAway(town)
                } label: {
                    MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityLabel("Close")
                .accessibilityIdentifier("city-away-close")
            }
            ForEach(changes) { (change: CityChange) in
                MBHairline()
                row(change, read: read)
            }
            Button("Look around") {
                looked = true
                shared.dismissAway(town)
            }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-away-done")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-away")
    }

    private func row(_ change: CityChange, read: CityMapRead?) -> some View {
        let words: (String, String) = CityNeighbourWords.changeTitle(change, engine: store.engine)
        return Button {
            MBHaptics.play(.tick)
            store.push(.cityPlace(countryCode: town.countryCode, cityID: town.cityID, placeID: change.placeID))
        } label: {
            HStack(spacing: MB.Space.s) {
                CityPlacePicture(read: read?.place(change.placeID))
                    .frame(width: MB.Space.touch)
                VStack(alignment: .leading, spacing: 0) {
                    Text(words.0).mbFace(14, 800, MB.ink).lineLimit(2)
                    Text(words.1).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("city-away-\(change.placeID)")
    }
}
