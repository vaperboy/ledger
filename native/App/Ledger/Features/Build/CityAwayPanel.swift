import SwiftUI
import GameCore
import Property
import Simulation

struct CityAwayCard: View {
    var town: CityKey
    var read: CityMapRead?
    var changes: [CityChange]
    var fly: (String) -> Void
    @Environment(GameStore.self) private var store

    private var shared: CityNeighbours { CityNeighbours.shared }

    var body: some View {
        CityMapCard(title: "While you were away",
                    line: changes.count == 1 ? "One thing changed near your places." : "\(CityMapText.count(changes.count)) things changed near your places.",
                    close: { shared.dismissAway(town) }, identifier: "city-away") {
            CityMapCardFit(most: 0.4) {
                VStack(spacing: 0) {
                    ForEach(changes) { (change: CityChange) in
                        let words: (String, String) = CityNeighbourWords.changeTitle(change, engine: store.engine)
                        CityNewsRow(place: read?.place(change.placeID), title: words.0, line: words.1, identifier: "city-away-\(change.placeID)") {
                            shared.dismissAway(town)
                            fly(change.placeID)
                        }
                    }
                }
            }
            CityMapWideButton(title: "Look around", identifier: "city-away-done") { shared.dismissAway(town) }
        }
    }
}

struct CityLineCard: View {
    var place: CityPlaceRead? = nil
    var title: String
    var line: String
    var identifier: String
    var close: (() -> Void)? = nil
    var open: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MBLandShape.sheet, style: .continuous)
        HStack(spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                open()
            } label: {
                HStack(spacing: MB.Space.m) {
                    if let place { CityPlaceThumb(place: place, side: 48) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).mbFace(15, 800).lineLimit(2).minimumScaleFactor(0.8)
                        Text(line).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                    }
                    Spacer(minLength: MB.Space.xs)
                    if close == nil { MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft) }
                }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
            if let close { CityMapCross(identifier: identifier + "-close", action: close) }
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(shape.fill(CityMapGlass.card).mbMapShadow())
    }
}
