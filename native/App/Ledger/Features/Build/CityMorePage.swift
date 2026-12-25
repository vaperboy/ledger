import SwiftUI
import GameCore
import Property
import Simulation

struct CityMoreRead: Equatable {
    var places = 0
    var taken = 0
    var free: Int { places - taken }

    static func of(_ places: [CityPlaceRead]) -> CityMoreRead {
        CityMoreRead(places: places.count, taken: places.filter { $0.status != .free }.count)
    }

    var headline: String {
        guard places > 0 else { return "No places here yet" }
        let share: Double = Double(taken) / Double(places)
        let spots: [(share: Double, words: String)] = [(0, "Almost every place is free"), (0.25, "One of four places is taken"), (0.33, "One of three places is taken"),
                                                       (0.5, "Half of the places are taken"), (0.67, "Two of three places are taken"),
                                                       (0.75, "Three of four places are taken"), (1, "Almost every place is taken")]
        return spots.min { abs($0.share - share) < abs($1.share - share) }?.words ?? ""
    }
}

enum CityMorePart: Equatable {
    case streets, offers
}

struct CityMorePage: View {
    var city: String
    var key: CityKey
    var summary: CityMapSummary
    var property: BuildRootSummary
    var showList: (() -> Void)?
    var openLate: (LatePage) -> Void
    var fly: (String) -> Void
    @Binding var part: CityMorePart?
    var back: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var feedback: FeedbackModel?

    private var offers: [OfferedPlace] { property.places.filter { $0.rentedByCity && $0.cityID == key.cityID } }

    private var isFirstCity: Bool {
        guard let e = store.engine else { return false }
        return e.data.countries.resolve(key.countryCode, orHome: e.state.homeCountryCode).cities.first?.id == key.cityID
    }

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    switch part {
                    case .streets?:
                        CityAreaNotices(summary: summary, selection: Binding(get: { nil }, set: { (id: String?) in if let id { fly(id) } }))
                            .padding(MB.Space.page)
                            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(CityMapGlass.card))
                    case .offers?:
                        CityPlaceRows(places: offers, focus: nil)
                            .padding(MB.Space.page)
                            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(CityMapGlass.card))
                    case nil: main
                    }
                }
                .padding(.horizontal, MB.Space.page)
                .padding(.bottom, MB.Space.xl)
            }
        }
        .background(LinearGradient(colors: [CityMapGlass.listTop, CityMapGlass.dark], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .mbFeedbackHost($feedback)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-more-page")
    }

    private var title: String {
        switch part {
        case .streets?: return "Streets"
        case .offers?: return "City offers"
        case nil: return "More in \(city)"
        }
    }

    private var top: some View {
        HStack(spacing: MB.Space.s) {
            CityMapRoundButton(icon: .back, label: "Back", identifier: "city-more-back") {
                if part == nil { back() } else { part = nil }
            }
            Text(title).mbFace(18, 800, CityMapGlass.ink, .title).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
            Color.clear.frame(width: MB.Space.touch, height: MB.Space.touch)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.vertical, MB.Space.xs)
    }

    @ViewBuilder private var main: some View {
        let read: CityMoreRead = CityMoreRead.of(summary.read?.places ?? [])
        Text(read.headline).mbFace(26, 800, CityMapGlass.ink, .title).fixedSize(horizontal: false, vertical: true)
        HStack(alignment: .top, spacing: MB.Space.s) {
            count(read.places, "places", CityMapGlass.ink)
            count(read.taken, "taken", CityMapGlass.ink)
            count(read.free, "still free", CityMapGlass.go)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-counts")
        rule
        row("Your property", line: property.things.isEmpty ? "Nothing yet" : "\(property.things.count == 1 ? "1 thing" : "\(property.things.count) things"), worth \(store.compact(property.totalValue))",
            identifier: "build-show-list") {
            if let showList { showList() } else { store.push(.findLand(nil)) }
        }
        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)], alignment: .leading, spacing: MB.Space.m) {
            tile("Landmarks", "Help build one", icon: .trophy, art: 0, identifier: "build-landmarks") { openLate(.landmarks) }
            tile("Built together", "Share a building", icon: .team, art: 1, identifier: "build-together") {
                store.push(.sharedBuild(.city(countryCode: key.countryCode, cityID: key.cityID)))
            }
            tile("Streets", "Weather, votes, winners", icon: .flag, art: 2, identifier: "city-streets") { part = .streets }
            tile("City offers", offers.count == 1 ? "1 place to rent" : "\(offers.count) homes and shops to rent", icon: .storefront, art: 3, identifier: "build-city-rentals") { part = .offers }
            tile("Events", "Host a fair or a gala", icon: .calendar, art: 4, identifier: "build-events") { openLate(.events) }
            tile("City records", "Oldest, busiest, fastest", icon: .newspaper, art: 5, identifier: "city-records-open") {
                store.push(.cityRecords(countryCode: key.countryCode, cityID: key.cityID))
            }
        }
        NewPlayerHeadStart(key: key, show: fly, asRow: true)
        if isFirstCity {
            rule
            row("Founders' wall", line: "", identifier: "build-founders-wall") { openLate(.foundersWall) }
        }
        if let online, FeedbackAccess.shared.canSend {
            rule
            row("Send feedback", line: "", identifier: "city-feedback") {
                feedback = FeedbackModel(service: online.service, device: FeedbackDevice.current(), screenshot: FeedbackScreenMemory.shared.take(), place: "Map")
            }
        }
    }

    private var rule: some View { Rectangle().fill(CityMapGlass.ink.opacity(0.14)).frame(height: MB.Stroke.hair) }

    private func count(_ value: Int, _ words: String, _ tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)").mbFace(24, 800, CityMapGlass.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(words).mbFace(12, 600, tone).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ title: String, line: String, identifier: String, open: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            HStack(spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(16, 800, CityMapGlass.ink).lineLimit(2)
                    if !line.isEmpty { Text(line).mbFace(12, 500, CityMapGlass.ink.opacity(0.75)).lineLimit(2) }
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: CityMapGlass.ink)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func picture(_ index: Int) -> ArtShape? {
        let built: [CityPlaceRead] = (summary.read?.places ?? []).filter { $0.place.floorM2 > 0 }
        guard !built.isEmpty, let engine = store.engine else { return nil }
        let place: CityPlaceRead = built[(index * 37) % built.count]
        return store.memo("map.art.\(place.id).\(CityShared.shared.revision)") { _ in CitySceneKeep.art(place, engine: engine) } ?? nil
    }

    private func tile(_ title: String, _ line: String, icon: MBIcon, art: Int, identifier: String, open: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        return Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                ZStack {
                    CityMapGlass.meadow
                    if let shown = picture(art) { BuildingPicture(art: shown, height: 72) }
                    MBIconView(icon, size: MB.Icon.l, color: CityMapGlass.ink)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(CityMapGlass.band))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(MB.Space.s)
                }
                .frame(height: 92)
                .clipShape(shape)
                Text(title).mbFace(15, 800, CityMapGlass.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(line).mbFace(12, 500, CityMapGlass.ink.opacity(0.75)).lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
