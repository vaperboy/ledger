import SwiftUI
import GameCore
import Property
import Simulation

struct CityListRead: Equatable {
    var mine: [CityPlaceRead] = []
    var rent: [CityPlaceRead] = []
    var buy: [CityPlaceRead] = []

    static let few = 3

    static func of(_ places: [CityPlaceRead], seller: CitySeller = .anyone, need: CityPlaceNeed? = nil) -> CityListRead {
        func cheapest(_ a: CityPlaceRead, _ b: CityPlaceRead) -> Bool { (a.asked, a.id) < (b.asked, b.id) }
        if let need {
            return CityListRead(rent: places.filter { need.keeps($0) }.sorted(by: cheapest))
        }
        return CityListRead(mine: places.filter { $0.status == .mine }.sorted { $0.id < $1.id },
                            rent: places.filter { $0.shows(.rent, from: seller) }.sorted(by: cheapest),
                            buy: places.filter { $0.shows(.buy, from: seller) }.sorted(by: cheapest))
    }

    static func verdict(_ value: Double?, buying: Bool, able: Bool) -> (text: String, good: Bool) {
        if buying { return able ? ("you can pay this", true) : ("you cannot pay this yet", false) }
        let calm = CityMapCalm.bundled
        guard let value else { return ("a month", false) }
        if value >= calm.good { return ("cheap", true) }
        return value < calm.bad ? ("expensive", false) : ("usual", false)
    }
}

struct CityListMade {
    var read = CityListRead()
    var heat: [String: Double] = [:]
    var fits: [String: String] = [:]
    var names: [String: String] = [:]
    var marks: [String: CityVanMark] = [:]
}

struct CityPlaceThumb: View {
    var place: CityPlaceRead
    var mark: CityVanMark? = nil
    var side: CGFloat = 56
    @Environment(GameStore.self) private var store

    private var art: ArtShape? {
        if let drawn = CitySceneKeep.drawn(place) { return drawn }
        return store.memo("map.art.\(place.id).\(CityShared.shared.revision)") { CitySceneKeep.art(place, engine: $0) } ?? nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        Group {
            if let art { BuildingPicture(art: art, height: side - MB.Space.s) }
            else { CityPlotThumb(id: place.place.id, narrow: place.place.area == .oldTown) }
        }
        .frame(width: side, height: side)
        .background(shape.fill(CityMapGlass.soft.opacity(0.35)))
        .clipShape(shape)
        .overlay(alignment: .bottomTrailing) {
            if let mark {
                LogoTile(logoID: mark.logoID, tradeID: mark.trade, hue: mark.hue, mark: mark.mark, size: 26, still: true)
                    .offset(x: MB.Space.xs, y: MB.Space.xs)
            }
        }
        .accessibilityHidden(true)
    }
}

struct CityPlaceList: View {
    var summary: CityMapSummary
    var choice: CityMapChoice
    var need: CityPlaceNeed?
    var top: CGFloat
    @Binding var position: String?
    var seeAll: (CityMapChoice.Places) -> Void
    var show: (String) -> Void
    @Environment(GameStore.self) private var store

    private var made: CityListMade {
        let town: String = summary.read.map { $0.countryCode + "." + $0.cityID } ?? "-"
        let needText: String = need.map { "\($0.companyID ?? 0).\($0.trade ?? "").\($0.use ?? "")" } ?? "-"
        let places: [CityPlaceRead] = summary.read?.places ?? []
        let seller: CitySeller = choice.seller
        let wanted: CityPlaceNeed? = need
        let read = summary.read
        return store.memo("map.list.\(town).\(seller.rawValue).\(needText).\(CityShared.shared.revision)") { (e: GameEngine) -> CityListMade in
            var fits: [String: String] = [:]
            if wanted != nil, let read, let profile = e.cityProfile(cityID: read.cityID, countryCode: read.countryCode) {
                var known: [[String]: String] = [:]
                for place in places where place.status == .free && place.place.floorM2 > 0 {
                    let name: String = known[place.place.uses] ?? e.cityCompanies(for: place.place, in: profile).first?.name ?? ""
                    known[place.place.uses] = name
                    if !name.isEmpty { fits[place.id] = "Fits " + name }
                }
            }
            return CityListMade(read: CityListRead.of(places, seller: seller, need: wanted), heat: CityInsight.heat(.prices, places: places, money: e.state.cash),
                                fits: fits, names: CityMapOwn.names(e), marks: CityVanTrips.marks(e))
        } ?? CityListMade()
    }

    var body: some View {
        let made = self.made
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Color.clear.frame(height: top)
                switch choice.places {
                case .rent: group("To rent, cheapest first", made.read.rent, made: made, whole: true)
                case .buy: group("To buy, cheapest first", made.read.buy, made: made, whole: true)
                case .mine: group("Yours", made.read.mine, made: made, whole: true)
                case .jobs, nil:
                    if need != nil {
                        group(made.fits.isEmpty ? "To rent, cheapest first" : "To rent, the ones that fit first", CityMapText.fitsFirst(made.read.rent, suits: made.fits), made: made, whole: true)
                    } else {
                        if !made.read.mine.isEmpty { group("Yours", made.read.mine, made: made, whole: true) }
                        group("To rent, cheapest first", made.read.rent, made: made, whole: false, all: .rent)
                        group("To buy, cheapest first", made.read.buy, made: made, whole: false, all: .buy)
                    }
                }
                Color.clear.frame(height: 90)
            }
            .scrollTargetLayout()
            .padding(.horizontal, MB.Space.page)
        }
        .scrollPosition(id: $position, anchor: .top)
        .background(LinearGradient(colors: [CityMapGlass.listTop, CityMapGlass.dark], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .accessibilityIdentifier("city-place-list")
    }

    @ViewBuilder private func group(_ title: String, _ places: [CityPlaceRead], made: CityListMade,
                                    whole: Bool, all: CityMapChoice.Places? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(title).mbFace(14, 800, CityMapGlass.lit).accessibilityAddTraits(.isHeader)
            Spacer(minLength: MB.Space.s)
            if let all, places.count > CityListRead.few {
                Button("See all \(places.count)") {
                    MBHaptics.play(.select)
                    seeAll(all)
                }
                .buttonStyle(MBPressStyle())
                .mbFace(13, 800, CityMapGlass.lit)
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("city-see-all-\(all.rawValue)")
            }
        }
        .padding(.top, MB.Space.m)
        if places.isEmpty {
            Text(all == .buy || choice.places == .buy ? "Nothing to buy here right now." : choice.places == .mine ? "Nothing here is yours yet." : "Nothing to rent here right now.")
                .mbFace(13, 500, CityMapGlass.ink)
                .padding(.vertical, MB.Space.s)
        }
        ForEach(whole ? places : Array(places.prefix(CityListRead.few))) { (place: CityPlaceRead) in row(place, made: made) }
    }

    private func row(_ p: CityPlaceRead, made: CityListMade) -> some View {
        let area: String = p.place.area.name()
        let size: String = p.place.floorM2 > 0 ? "\(p.place.floorM2) m\u{00B2}" : "\(p.place.landM2) m\u{00B2}"
        let facts: String = "\(CityMapText.kind(p.place.kind)), \(size), \(area)"
        let subtitle: String = made.names[p.id].map { $0 + ". " + facts } ?? facts
        return Button {
            MBHaptics.play(.tick)
            show(p.id)
        } label: {
            HStack(alignment: .center, spacing: MB.Space.m) {
                CityPlaceThumb(place: p, mark: p.status == .mine ? made.marks[p.id] : nil)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.place.address).mbFace(15, 800, CityMapGlass.ink).lineLimit(2)
                    Text(subtitle).mbFace(12, 500, CityMapGlass.ink.opacity(0.75)).lineLimit(2)
                }
                Spacer(minLength: MB.Space.xs)
                trailing(p, made: made)
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(CityMapGlass.ink.opacity(0.14)).frame(height: MB.Stroke.hair) }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-row-\(p.status.rawValue)-\(p.id)")
        .id(p.id)
    }

    @ViewBuilder private func trailing(_ p: CityPlaceRead, made: CityListMade) -> some View {
        if p.status == .mine {
            Text(p.holder?.tenure == .lease ? "You rent it" : "You own it").mbFace(13, 600, CityMapGlass.ink.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
        } else {
            let buying: Bool = p.forBuying
            let verdict = CityListRead.verdict(made.heat[p.id], buying: buying, able: Double(p.asked) <= (store.engine?.state.cash ?? 0))
            VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                Text(summary.currency.compact(Double(p.asked))).mbFace(15, 800, CityMapGlass.ink, .figure).lineLimit(1).minimumScaleFactor(0.6).mbFixedUnlessLarge()
                Text(made.fits[p.id] ?? (buying ? verdict.text : "a month, " + verdict.text))
                    .mbFace(12, 700, verdict.good || made.fits[p.id] != nil ? CityMapGlass.go : CityMapGlass.ink.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }
}

struct CityPlotThumb: View {
    var id: String
    var narrow: Bool

    var body: some View {
        Canvas { (context: inout GraphicsContext, size: CGSize) in
            let half: Double = Double(size.width) / 2 - 3
            var path = Path()
            path.addLines(CityMapScene.lotShape(id, narrow: narrow).map { (share: (Double, Double)) -> CGPoint in
                CGPoint(x: Double(size.width) / 2 + (share.0 - share.1) * half, y: Double(size.height) / 2 + (share.0 + share.1 - 1) * half / 2)
            })
            path.closeSubpath()
            context.fill(path, with: .color(Color(cgColor: CityMapTones.colour(CityMapTones.mown))))
            context.stroke(path, with: .color(Color(cgColor: CityMapTones.colour(CityMapTones.paper))), lineWidth: 3)
        }
        .accessibilityHidden(true)
    }
}
