import SwiftUI
import GameCore
import Countries
import Simulation

struct RentPlacesScreen: View {
    @Environment(GameStore.self) private var store
    @Environment(\.mbPalette) private var palette

    var body: some View {
        let directory: AirStayDirectory? = store.summary("stay.directory.0", stamp: "\(CityShared.shared.revision)") {
            AirStayDirectory.make($0, focus: 0, towns: CityShared.shared.states)
        }
        let summary: AirStayExploreSummary? = directory.map { (d: AirStayDirectory) -> AirStayExploreSummary in AirStayExploreSummary.make(d, category: nil, query: "") }
        let places: [StayCard] = (summary?.offers ?? []).filter { !$0.isSale }
        VStack(spacing: 0) {
            BuildHeader(title: "Rent a place", trailing: places.count == 1 ? "1 place" : "\(places.count) places")
            MBScroll(lazy: true) {
                BuildCityMap(city: store.engine?.homeBuildCityID ?? "")
                    .aspectRatio(2, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous))
                if places.isEmpty {
                    BuildNote(text: summary?.emptyText ?? "No places are for rent right now.")
                }
                ForEach(places) { (card: StayCard) in row(card) }
            }
        }
        .buildPage()
        .task { await store.loadPlayerTowns() }
    }

    private func row(_ card: StayCard) -> some View {
        let shape = RoundedRectangle(cornerRadius: palette.look.radii.control, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            store.openApp(.airStay, request: .airStayListing(card.id))
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(card.title).mbFace(15, 700).lineLimit(2)
                Text(card.line).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("\(BuildText.money(card.amount, card.currency)) a month").mbFace(17, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: MB.Space.s)
                    if let fits = card.fits { Text(fits).mbFace(11, 700, MB.gain).lineLimit(1).minimumScaleFactor(0.7) }
                }
                if let reason = card.reason {
                    Text(reason).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(MB.Space.page)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surface))
            .overlay(shape.strokeBorder(palette.hair, lineWidth: MB.Stroke.hair))
            .contentShape(shape)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rent-place-\(card.id)")
    }
}
