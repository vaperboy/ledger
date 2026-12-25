import SwiftUI
import GameCore
import Businesses
import Property
import Simulation

struct CityOwnRow: Equatable, Identifiable {
    enum Kind: Equatable { case business, home, place }

    var id: String
    var kind: Kind
    var placeID: String?
    var title: String
    var line: String
    var profit: Double? = nil
    var mark: CityVanMark? = nil
    var ref: AssetRef? = nil
}

struct CityHomeWorker: Equatable {
    var name: String
    var profit: Double?
    var mark: CityVanMark? = nil
}

struct CityMyPlacesRead: Equatable {
    var rows: [CityOwnRow] = []
    var places = 0
    var emptyPlot = false
    var loser: String? = nil

    func line(city: String, elsewhere: Bool) -> String {
        if places == 0 && loser == nil && elsewhere { return "Nothing in \(city) yet." }
        return summary
    }

    var summary: String {
        var parts: [String] = []
        if let loser { parts.append(loser + " lost money.") }
        if emptyPlot { parts.append("Your plot is still empty.") }
        if !parts.isEmpty { return parts.joined(separator: " ") }
        return places == 0 ? "You own no property yet. Tap a free place on the map to rent or buy it." : CityMapText.yours(places)
    }

    static func of(_ e: GameEngine, read: CityMapRead) -> CityMyPlacesRead {
        var out = CityMyPlacesRead()
        let mine: [CityPlaceRead] = read.places.filter { $0.status == .mine }.sorted { $0.id < $1.id }
        out.places = mine.count
        let byPlace: [String: CityPlaceRead] = Dictionary(mine.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let home = e.homes().first { $0.isMain }
        let homeID: String? = home?.buildingRef.flatMap { e.state.cityPlaceID(of: $0) }
        var worked: Set<String> = []
        var atHomeWork: [CityHomeWorker] = []
        var lowest: (name: String, profit: Double)?
        for company in e.state.companies where company.status.isLive && company.cityID == read.cityID {
            let placeID: String? = e.state.premisesRecord(ofBusiness: company.id).flatMap { e.state.cityPlaceID(of: $0.ref) }
            let atHome: Bool = placeID != nil && placeID == homeID
            let style: (theme: String, badge: String) = e.companyStyle(companyID: company.id)
            let mark = CityVanMark(logoID: e.companyLogoID(companyID: company.id), trade: company.type, hue: style.theme, mark: style.badge)
            let profit: Double? = e.businessResults(companyID: company.id)?.lastSevenDays.estimatedProfit
            if let profit, profit < 0, profit < (lowest?.profit ?? 0) { lowest = (company.name, profit) }
            let held: CityPlaceRead? = placeID.flatMap { byPlace[$0] }
            if atHome {
                atHomeWork.append(CityHomeWorker(name: company.name, profit: profit, mark: mark))
                continue
            }
            if let placeID { worked.insert(placeID) }
            let line: String = held.map { "\($0.place.address). \(Self.tenure($0))" } ?? "Working in \(read.cityName)."
            out.rows.append(CityOwnRow(id: "company.\(company.id)", kind: .business, placeID: placeID, title: company.name, line: line, profit: profit, mark: mark,
                                       ref: e.state.premisesRecord(ofBusiness: company.id)?.ref))
        }
        out.loser = lowest?.name
        let homePlace: CityPlaceRead? = homeID.flatMap { byPlace[$0] }
        var house: CityOwnRow = homeRow(placeID: homePlace?.id, line: homePlace.map { "\($0.place.address). \(Self.tenure($0))" }, workers: atHomeWork)
        house.ref = home?.buildingRef
        out.rows.append(house)
        for place in mine where place.id != homeID && !worked.contains(place.id) {
            let plot: Bool = place.place.floorM2 == 0
            if plot { out.emptyPlot = true }
            out.rows.append(CityOwnRow(id: place.id, kind: .place, placeID: place.id, title: plot ? "Your plot" : "Your building",
                                       line: "\(place.place.address). \(Self.tenure(place))" + (plot ? " Empty." : ""), ref: e.state.cityRecord(placeID: place.id)?.ref))
        }
        return out
    }

    static func homeRow(placeID: String?, line: String?, workers: [CityHomeWorker]) -> CityOwnRow {
        let names: [String] = workers.map(\.name)
        let works: String? = names.isEmpty ? nil : names.count == 1 ? names[0] + " works here." : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1] + " work here."
        let words: String = [line, works].compactMap { $0 }.joined(separator: " ")
        let profits: [Double] = workers.compactMap(\.profit)
        return CityOwnRow(id: "home", kind: .home, placeID: placeID, title: "My home", line: words.isEmpty ? "See your home and change it." : words,
                          profit: profits.isEmpty ? nil : profits.reduce(0, +), mark: workers.first?.mark)
    }

    private static func tenure(_ read: CityPlaceRead) -> String { read.holder?.tenure == .lease ? "You rent it." : "You own it." }
}

struct CityMyPlacesCard: View {
    var summary: CityMapSummary
    var key: CityKey
    var city: String
    var property: BuildRootSummary
    var crew: () -> Void
    var focused: [OfferedPlace]
    var news: Int
    var fly: (String) -> Void
    var openNews: () -> Void
    var openMore: () -> Void
    var close: () -> Void
    @Environment(GameStore.self) private var store
    @State private var filter: PropertyFilter = .all

    static let rowsShare: CGFloat = 0.28

    var body: some View {
        let read: CityMyPlacesRead = summary.read.flatMap { map in
            store.memo("map.myplaces.\(key.text).\(CityShared.shared.revision)") { (e: GameEngine) -> CityMyPlacesRead in CityMyPlacesRead.of(e, read: map) }
        } ?? CityMyPlacesRead()
        CityMapCard(title: "My places", line: read.line(city: city, elsewhere: !property.isEmpty), close: close, identifier: "city-myplaces") {
            CityMapCardFit(most: Self.rowsShare) { rows(read) }
            doors
        }
    }

    private func rows(_ read: CityMyPlacesRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !focused.isEmpty { CityPlaceRows(places: focused, focus: focused.first?.id) }
            if !property.isEmpty { CityPropertyTop(property: property, filter: $filter) }
            if filter == .all {
                VStack(spacing: 0) {
                    ForEach(read.rows) { (row: CityOwnRow) in
                        MBHairline()
                        line(row)
                    }
                }
                .accessibilityIdentifier(read.places == 0 ? "build-empty" : "city-own-rows")
            }
            CityPropertyThings(property: property, filter: filter, shown: filter == .all ? read.rows.compactMap(\.ref) : [], cityID: key.cityID, crew: crew)
        }
    }

    private var doors: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                CityMapWideButton(title: "Rent a place", identifier: "build-rent-place") { store.openAirStay(companyID: 0) }
                CityMapWideButton(title: "Buy land", main: false, identifier: "build-buy-plot") { store.push(.findLand(nil)) }
            }
            .coachAnchor(.mapActions)
            if !summary.shared {
                Text(CityShared.shared.trouble[key] ?? "Other players appear when the city is online.").mbFace(12, 500, MB.inkSoft)
            }
            VStack(spacing: 0) {
                MBHairline()
                door("News near you", detail: news == 0 ? "nothing new" : "\(news) new", identifier: "city-news", open: openNews)
                MBHairline()
                door("More in \(city)", detail: "city, events, records", identifier: "city-more", open: openMore)
            }
        }
    }

    private func line(_ row: CityOwnRow) -> some View {
        Button {
            MBHaptics.play(.tick)
            if row.kind == .home { store.openHouse() }
            else if let placeID = row.placeID { fly(placeID) }
        } label: {
            HStack(spacing: MB.Space.m) {
                if let placeID = row.placeID, let place = summary.read?.place(placeID) { CityPlaceThumb(place: place, mark: row.mark) }
                else {
                    ZStack {
                        if let mark = row.mark { LogoTile(logoID: mark.logoID, tradeID: mark.trade, hue: mark.hue, mark: mark.mark, size: 44, still: true) }
                        else { MBIconView(.home, size: MB.Icon.l, color: CityMapGlass.sign) }
                    }
                    .frame(width: 56, height: 56)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.title).mbFace(15, 800).lineLimit(2)
                    Text(row.line).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                }
                Spacer(minLength: MB.Space.xs)
                if let profit = row.profit {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text((profit >= 0 ? "+" : "\u{2212}") + store.compact(abs(profit))).mbFace(15, 800, profit >= 0 ? MB.gain : MB.loss, .figure).lineLimit(1).minimumScaleFactor(0.6).mbFixedUnlessLarge()
                        Text("last 7 days").mbFace(12, 500, MB.inkSoft).lineLimit(1)
                    }
                } else if let rent = property.rent(row.ref) {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("+" + store.compact(rent)).mbFace(15, 800, MB.gain, .figure).lineLimit(1).minimumScaleFactor(0.6).mbFixedUnlessLarge()
                        Text("a month").mbFace(12, 500, MB.inkSoft).lineLimit(1)
                    }
                } else {
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(row.kind == .home ? "build-my-home" : "city-own-\(row.id)")
    }

    private func door(_ title: String, detail: String, identifier: String, open: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            open()
        } label: {
            HStack(spacing: MB.Space.s) {
                Text(title).mbFace(15, 800).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: MB.Space.s)
                Text(detail).mbFace(12, 500, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier(identifier)
    }
}

struct CityNearNewsCard: View {
    var key: CityKey
    var read: CityMapRead?
    var fly: (String) -> Void
    var close: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let shared: CityNeighbours = CityNeighbours.shared
        let changes: [CityChange] = shared.listed(key)
        let openings: [CityOpeningNear] = shared.parties[key]?.near ?? []
        let contests: [CityRivalry] = shared.contests
        CityMapCard(title: "News near you", line: changes.isEmpty && openings.isEmpty && contests.isEmpty ? "Nothing new near your places." : "What changed near your places.", close: close, identifier: "city-near-news") {
            CityMapCardFit {
                VStack(spacing: 0) {
                    ForEach(changes) { (change: CityChange) in
                        let words: (String, String) = CityNeighbourWords.changeTitle(change, engine: store.engine)
                        CityNewsRow(place: read?.place(change.placeID), title: words.0, line: words.1, identifier: "city-away-\(change.placeID)") { fly(change.placeID) }
                    }
                    ForEach(openings) { (opening: CityOpeningNear) in
                        CityNewsRow(place: read?.place(opening.placeID), title: "\(opening.company) opened near you", line: opening.address,
                                    identifier: "city-opening-\(opening.placeID)") { store.push(.cityLife(.party(key, placeID: opening.placeID))) }
                    }
                    ForEach(contests) { (contest: CityRivalry) in
                        CityNewsRow(place: read?.place(contest.mine), title: "Contest with \(contest.them ?? "a neighbour")", line: read?.place(contest.mine)?.place.address ?? "",
                                    identifier: "city-contest-\(contest.id)") { store.push(.cityLife(.contest(id: contest.id))) }
                    }
                }
            }
        }
    }
}

struct CityNewsRow: View {
    var place: CityPlaceRead?
    var title: String
    var line: String
    var identifier: String
    var open: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                open()
            } label: {
                HStack(spacing: MB.Space.m) {
                    if let place { CityPlaceThumb(place: place, side: 48) }
                    else { MBIconView(.storefront, size: MB.Icon.l, color: CityMapGlass.sign).frame(width: 48, height: 48) }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).mbFace(15, 800).lineLimit(2)
                        if !line.isEmpty { Text(line).mbFace(12, 500, MB.inkSoft).lineLimit(2) }
                    }
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                }
                .padding(.vertical, MB.Space.s)
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
        }
    }
}
