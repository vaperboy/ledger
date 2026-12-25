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
        let cities: [String] = summary?.cities ?? []
        MBScroll(lazy: true) {
            PlaceHero(title: "Rent a place", subtitle: cities.count == 1 ? cities[0] : "", height: 300) { picture(places, city: cities.first ?? "") }
            if places.isEmpty {
                if summary != nil { none }
            } else {
                found(places)
            }
        }
        .buildPage()
        .mbDayNightLook()
        .task { await store.loadPlayerTowns() }
    }

    @ViewBuilder private var none: some View {
        PlaceHeadline(title: "No places are for rent right now.", sentence: "Players list buildings all the time. Look again later.")
        Button("Back to the Map") { store.selectTab(.build, resetRoot: true) }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("rent-back-to-map")
    }

    @ViewBuilder private func found(_ places: [StayCard]) -> some View {
        let fitting: Int = places.filter { $0.fits != nil }.count
        PlaceHeadline(title: RentPlaceWords.headline(count: places.count, fitting: fitting),
                      sentence: fitting == 0 ? "Each one says what is missing." : (fitting == 1 ? "It has a yellow line in the picture." : "They have a yellow line in the picture."))
        VStack(spacing: 0) {
            ForEach(places) { (card: StayCard) in
                MBHairline()
                row(card)
            }
        }
    }

    @ViewBuilder private func picture(_ places: [StayCard], city: String) -> some View {
        if places.isEmpty {
            BuildCityMap(city: city)
        } else {
            GeometryReader { (geo: GeometryProxy) in
                ZStack(alignment: .topLeading) {
                    MBLandTone.park
                    ForEach(Array(places.prefix(Self.spots.count).enumerated()), id: \.element.id) { (at: Int, card: StayCard) in
                        lot(card)
                            .position(x: geo.size.width * Self.spots[at].x, y: geo.size.height * Self.spots[at].y)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }

    private static let spots: [CGPoint] = [
        CGPoint(x: 0.2, y: 0.42), CGPoint(x: 0.52, y: 0.5), CGPoint(x: 0.82, y: 0.36),
        CGPoint(x: 0.22, y: 0.78), CGPoint(x: 0.56, y: 0.82), CGPoint(x: 0.84, y: 0.7),
    ]

    private func lot(_ card: StayCard) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return VStack(spacing: MB.Space.xxs) {
            MapPriceTag(price: BuildText.money(card.amount, card.currency), fits: card.fits != nil)
            thumb(card, side: 72)
                .overlay(shape.strokeBorder(card.fits != nil ? MB.litBrass : MB.paper, lineWidth: MB.Stroke.rim * 2))
        }
        .frame(width: 110)
    }

    private func thumb(_ card: StayCard, side: CGFloat) -> some View {
        ArtImage(source: card.photo, size: CGSize(width: side, height: side), contentMode: .fill, shape: .rounded(0)) { MB.well }
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
    }

    private func row(_ card: StayCard) -> some View {
        Button {
            MBHaptics.play(.tick)
            store.openApp(.airStay, request: .airStayListing(card.id))
        } label: {
            HStack(spacing: MB.Space.m) {
                thumb(card, side: 68)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(card.title).mbFace(16, 800, MB.ink).lineLimit(2)
                        Spacer(minLength: MB.Space.s)
                        Text(BuildText.money(card.amount, card.currency)).mbFace(16, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text(card.line).mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: MB.Space.s)
                        Text("a month").mbFace(13, 500, MB.inkSoft).fixedSize()
                    }
                    if let fits = card.fits { Text(fits).mbFace(13, 700, MB.gain) }
                    if let reason = card.reason { Text(reason).mbFace(13, 700, MB.caution).fixedSize(horizontal: false, vertical: true) }
                }
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, MB.Space.s)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rent-place-\(card.id)")
    }
}

enum RentPlaceWords {
    static func headline(count: Int, fitting: Int) -> String {
        if count == 1 { return fitting == 1 ? "1 place, and it fits you." : "1 place, it does not fit you yet." }
        return fitting == 0 ? "\(count) places, none fits you yet." : "\(count) places, \(fitting) \(fitting == 1 ? "fits" : "fit") you."
    }
}
