import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import LateGame
import Simulation

struct CityWhy: ScreenSummary {
    var reasons: [CityReason] = []
}

extension GameStore {
    func cityWhy(_ read: CityMapRead, placeID: String) -> [CityReason] {
        let held: CityWhy? = summary("city.why.\(read.countryCode).\(read.cityID).\(placeID)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityWhy in
            CityWhy(reasons: e.cityReasons(for: placeID, in: read))
        }
        return held?.reasons ?? []
    }
}

enum CityPlaceWords {
    static let reserved = "Reserved for new players"

    static func reservedRefusal(_ e: GameEngine, _ place: CityPlaceRead) -> String? {
        e.cityProfile(cityID: place.cityID, countryCode: place.countryCode).flatMap { e.starterRefusal(place.place, profile: $0) }
    }

    static func taxRules() -> String {
        let rules = CityTuning.bundled.rules
        return "Land tax goes up \(Figures.percentPoints(Double(rules.emptyPlotStepPercent), decimals: 0)) for every month a plot stays empty, up to \(rules.emptyPlotCapPercent / 100) times as much. Holding more than \(Figures.percent(rules.hoardFreeShare, decimals: 0)) of an area raises the tax and adds a one-time city fee when you buy."
    }

    static func households(_ residents: Int) -> Int {
        let each: Int = max(1, PeopleTuning.bundled.residents.household)
        return (residents + each - 1) / each
    }

    static func kind(_ kind: CityPlaceKind, residents: Int) -> String {
        kind == .house && households(residents) > 2 ? "Block of flats" : CityMapText.kind(kind)
    }

    static func heading(_ kind: CityPlaceKind, floorM2: Int, residents: Int, free: Bool, building: Bool, address: String) -> String {
        if building { return "Building here, \(address)" }
        let name: String = Self.kind(kind, residents: residents)
        guard free else { return "\(name), \(address)" }
        if floorM2 == 0 { return "\(name), \(address)" }
        return kind == .house ? "\(name) for sale, \(address)" : "\(name) to rent, \(address)"
    }

    static func heading(_ place: CityPlaceRead, building: Bool = false) -> String {
        heading(place.place.kind, floorM2: place.place.floorM2, residents: place.place.residents(), free: place.status == .free, building: building, address: place.place.address)
    }

    static func lives(_ kind: CityPlaceKind, residents: Int) -> String {
        let homes: Int = households(residents)
        return PlaceSentences.lives(residents: residents, homes: homes, flats: kind == .house && homes > 2)
    }

    static func freeState(_ kind: CityPlaceKind, floorM2: Int, residents: Int) -> String {
        if floorM2 == 0 { return "Free plot" }
        let sold: String = PlaceSentences.city(house: kind == .house, free: true, built: true)
        if kind != .house { return "Empty. " + sold }
        return PlaceSentences.lives(residents: residents, homes: 1, flats: false) + " " + sold
    }

    static func overline(_ place: CityPlaceRead) -> String {
        let residents: Int = place.place.residents()
        return PlaceSentences.overline(kind: kind(place.place.kind, residents: residents), residents: residents, free: place.status == .free)
    }

    static func cardLine(_ place: CityPlaceRead, currency: Currency) -> String {
        if place.place.floorM2 == 0 { return size(place, currency: currency) }
        let figure: String = CityMapText.figure(place, currency: currency)
        return [figure, "\(place.place.floorM2) m\u{00B2} \(PlaceSentences.floors(place.place.floors))"].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    static func state(_ place: CityPlaceRead) -> String {
        guard place.status == .free else { return CityMapText.state(place) }
        return freeState(place.place.kind, floorM2: place.place.floorM2, residents: place.place.residents())
    }

    static func homes(residents: Int) -> String {
        Figures.counted(households(residents), "home", "homes") + ", " + Figures.counted(residents, "person", "people")
    }

    static func plotSize(landM2: Int, price: String) -> String {
        "\(landM2) m\u{00B2}, costs \(price)"
    }

    static func size(_ place: CityPlaceRead, currency: Currency) -> String {
        let free: Bool = place.status == .free && place.offer == nil
        if place.place.floorM2 == 0 && free { return plotSize(landM2: place.place.landM2, price: currency.compact(Double(place.price))) }
        var parts: [String] = [place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2} of land"]
        if place.place.floorM2 > 0 { parts.append(place.place.floors == 1 ? "1 floor" : "\(place.place.floors) floors") }
        let house: Bool = place.place.kind == .house
        let figure: String = CityMapText.figure(place, currency: currency)
        if !figure.isEmpty && !(house && free) { parts.append(figure) }
        var sentences: [String] = [parts.joined(separator: ", ")]
        if house && place.place.residents() > 0 { sentences.insert(homes(residents: place.place.residents()), at: 0) }
        if house && free { sentences.append("Price " + figure) }
        return sentences.joined(separator: ". ")
    }

    static func cardButton(_ kind: CityPlaceKind, free: Bool, residents: Int = 0) -> String {
        guard free else { return "Open" }
        guard kind == .house else { return "See the place" }
        return residents > 0 ? "See this building" : "See this house"
    }

    static func suggestsBusiness(_ kind: CityPlaceKind, floorM2: Int) -> Bool {
        floorM2 > 0 && kind != .house
    }

    static func offersFunding(mine: Bool, floorM2: Int, ownLand: Bool, building: Bool) -> Bool {
        mine && floorM2 == 0 && ownLand && !building
    }

    static func allowedCount(_ kinds: Int) -> String {
        "Can build " + Figures.counted(kinds, "kind", "kinds") + " here"
    }

    static func taxLabel(floorM2: Int) -> String {
        floorM2 == 0 ? "land tax at the start" : "land tax a game month"
    }

    static func protect(floorM2: Int) -> String {
        floorM2 == 0 ? "Protect against damage" : "Protect the place"
    }

    static func built(_ progress: Double) -> String {
        Figures.percent(progress, decimals: 0) + " built."
    }
}

struct CityReasonList: View {
    var reasons: [CityReason]

    static func icon(good: Bool) -> MBIcon { good ? .check : .close }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, reason: CityReason) in
                CityAreaRow(icon: Self.icon(good: reason.good), tint: reason.good ? MB.gain : MB.loss, title: reason.text)
            }
        }
        .accessibilityIdentifier("city-reasons")
    }
}

struct CityDisclosureRow<Content: View>: View {
    var title: String
    var identifier: String
    @ViewBuilder var content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Button {
                MBHaptics.play(.tick)
                open.toggle()
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text(title).mbFace(13, 700, MB.ink)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
                        .rotationEffect(.degrees(open ? -90 : 90))
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier(identifier)
            if open { content() }
        }
    }
}

struct CityPlacePanel: View {
    var summary: CityMapSummary
    var place: CityPlaceRead
    var choose: ((CityPlaceChoice) -> Void)?
    var show: ((String) -> Void)? = nil
    var close: () -> Void
    @Environment(GameStore.self) private var store

    private func open() {
        store.push(.cityPlace(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "", placeID: place.id))
    }

    var body: some View {
        Group {
            if choose == nil, place.status == .mine, isHome {
                home
            } else if choose == nil, place.status == .mine, let own = floorsRead {
                OwnBuildingCard(read: own, areaName: place.zoneName.isEmpty ? place.place.area.name() : place.zoneName,
                                open: { store.push(.ownBuilding(place.id, .floors)) },
                                details: { store.push(.cityPlace(countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "", placeID: place.id)) },
                                close: close)
            } else if choose == nil, let read = summary.read {
                SharedPlacePanel(key: CityKey(countryCode: read.countryCode, cityID: read.cityID), place: place, currency: summary.currency, close: close) { standard }
            } else {
                standard
            }
            if choose == nil, place.status == .mine, isHome || floorsRead != nil, let request = store.cityListingRequest(place) { listing(request) }
            if choose == nil, let read = summary.read { CityNeighbourActions(town: CityKey(countryCode: read.countryCode, cityID: read.cityID), place: place) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("city-place")
    }

    private func held(_ name: String) -> String { "panel.\(name).\(place.id).\(CityShared.shared.revision)" }

    private var isHome: Bool { store.memo(held("home")) { $0.homeKey(cityPlaceID: place.id) != nil } ?? false }

    private var floorsRead: BuildingFloorsRead? { store.memo(held("floors")) { $0.buildingFloors(placeID: place.id) } ?? nil }

    private func listing(_ request: AppRequest) -> some View {
        Button("Open in AirStay") { store.openApp(.airStay, request: request) }
            .buttonStyle(BuildButtonStyle())
            .accessibilityIdentifier("city-offer-open")
    }

    private var freeCard: Bool {
        choose == nil && place.status == .free && place.offer == nil && (place.place.floorM2 == 0 || place.place.kind == .farm)
    }

    @ViewBuilder private var standard: some View {
        if freeCard {
            CityFreeCard(summary: summary, place: place, details: open, close: close)
        } else {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                title
                if place.place.residents() > 0 && choose == nil { residents }
                surroundings
                if place.status == .taken && choose == nil { FriendHomeDoor(placeID: place.id) }
                holderSafety(place)
                if choose != nil {
                    chooser
                    if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: summary.read?.cityName ?? "", select: choose == nil ? nil : show) }
                } else {
                    Button(CityPlaceWords.cardButton(place.place.kind, free: place.status == .free, residents: place.place.residents()), action: open)
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-see")
                }
            }
        }
    }

    @ViewBuilder private var surroundings: some View {
        if let read = summary.read, place.status == .taken { CityPlaceStory(read: read, place: place, currency: summary.currency) }
        if let read = summary.read {
            if let noise = store.memo(held("noise"), { $0.cityNoise(place.id, in: read) }) ?? nil {
                CityNoiseRows(note: noise)
                if place.status == .mine && choose == nil {
                    Button("See what a filter costs") { store.push(.cityMeasures(placeID: place.id)) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("city-filter")
                }
            } else {
                CityReasonList(reasons: Array(store.cityWhy(read, placeID: place.id).prefix(3)))
            }
        }
    }

    @ViewBuilder private func holderSafety(_ place: CityPlaceRead) -> some View {
        if let holder = place.holder, !holder.mine {
            AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name))
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            title
            CityEmptyNote(placeID: place.id)
        HomeEntry.mapCard(cityPlaceID: place.id)
            if floorsRead != nil {
                Button("Open the building") { store.push(.ownBuilding(place.id, .floors)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-open-building")
            }
            Button("Place details", action: open)
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-see")
        }
    }

    private var residents: some View {
        let id: String = place.id
        let held: CityResidentsSummary? = store.summary("city.residents.\(id)", stamp: "\(CityShared.shared.revision)") { (e: GameEngine) -> CityResidentsSummary in
            CityResidentsSummary.make(e, placeID: id)
        }
        let known: [CityResidentsSummary.Person] = held?.known ?? []
        let shown: [CityResidentsSummary.Person] = Array((known.isEmpty ? held?.others ?? [] : known).prefix(2))
        return Button {
            MBHaptics.play(.tick)
            store.push(.cityResidents(placeID: id))
        } label: {
            HStack(spacing: MB.Space.m) {
                HStack(spacing: -MB.Space.s) {
                    ForEach(shown) { (person: CityResidentsSummary.Person) in CityFace(art: CityFaces.art(person.face), name: person.name) }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Who lives here").mbFace(16, 700, MB.ink)
                    Text(known.isEmpty ? Figures.counted(held?.people ?? 0, "person", "people") : "You know " + PlaceSentences.together(known.prefix(2).map { PlaceSentences.first($0.name) }))
                        .mbFace(13, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .overlay(alignment: .top) { MBHairline() }
            .overlay(alignment: .bottom) { MBHairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-residents")
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(place.place.address).mbFace(20, 800, MB.ink, .title).lineLimit(2).minimumScaleFactor(0.8)
                Text(CityPlaceWords.state(place)).mbFace(15, 600, place.status == .mine ? MB.gain : MB.ink).fixedSize(horizontal: false, vertical: true)
                Text(CityPlaceWords.cardLine(place, currency: summary.currency)).mbFace(12, 500, MB.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if place.place.starter && place.status != .taken {
                    Text(CityPlaceWords.reserved).mbFace(12, 700, MB.brass).lineLimit(2).accessibilityIdentifier("city-reserved")
                }
            }
            Spacer(minLength: MB.Space.s)
            Button(action: close) {
                MBIconView(.close, size: MB.Icon.m, color: MB.ink)
                    .frame(width: MB.Space.touch, height: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityLabel("Close")
            .accessibilityIdentifier("city-place-close")
        }
    }

    @ViewBuilder private var chooser: some View {
        if place.status == .free {
            if let why = store.engine.flatMap({ CityPlaceWords.reservedRefusal($0, place) }) { BuildNote(text: why) }
            Button("Choose this place") {
                choose?(CityPlaceChoice(placeID: place.id, countryCode: summary.read?.countryCode ?? "", cityID: summary.read?.cityID ?? "",
                                        address: place.place.address, monthlyRent: place.monthlyRent, price: place.price))
            }
            .buttonStyle(BuildButtonStyle())
            .coachAnchor(.mapChoose)
            .disabled(store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) } != nil)
            .accessibilityIdentifier("city-choose")
        } else {
            BuildNote(text: "This place is taken. Pick a free one.")
        }
    }
}

struct CityOwnedFacts {
    var ref: AssetRef?
    var noun: String
    var worth: Double
    var rentIn: Double = 0
    var company: String?
    var owned = true
    var lived = false
    var rented = false
    var protection = ""
}

struct CityPlaceScreen: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    var full = false
    @State private var showsMore = false
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(OnlineSession.self) private var online: OnlineSession?
    @State private var sending = false
    @State private var letting = false
    @State private var dressing: PlotToDress?
    @State private var renovating: String?
    @State private var cityRetry: (() -> Void)?

    private var key: CityKey { CityKey(countryCode: countryCode, cityID: cityID) }

    var body: some View {
        let held: CityMapSummary? = store.cityMapSummary(key)
        let plot: BuildPlotRead? = held?.read?.place(placeID).flatMap { ownPlot($0) }
        if let plot, !full {
            PlotScreen(plotID: plot.id)
                .task { await CityShared.shared.load(key) }
        } else {
            page(held, plot: plot)
        }
    }

    private func page(_ held: CityMapSummary?, plot: BuildPlotRead?) -> some View {
        let place: CityPlaceRead? = held?.read?.place(placeID)
        let mine: CityOwnedFacts? = place.flatMap { facts(of: $0) }
        return VStack(spacing: 0) {
            if showsMore {
                PlacePageHeader(title: "More about this place", subtitle: place?.place.address ?? "")
            } else {
                PlacePageHeader(title: mine.map { "Your \($0.noun)" } ?? place?.place.address ?? "Place", subtitle: mine == nil ? "" : place?.place.address ?? "")
            }
            MBScroll(lazy: false) {
                if let held, let read = held.read, let place {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        if showsMore {
                            more(place, read: read, held: held, mine: mine)
                        } else if plot == nil && isCityLand(place) {
                            plotDetails(place, shared: held.shared)
                            moreRow
                        } else {
                            main(place, read: read, held: held, mine: mine)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    BuildNote(text: "This place is not on the map right now.")
                }
            }
        }
        .buildPage()
        .mbDayNightLook()
        .mbBack(showsMore ? { showsMore = false } : nil)
        .swipeBackEnabled(canStep: { showsMore }, step: { showsMore = false })
        .accessibilityIdentifier("city-place-page")
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) { lettingSheet }
        .mbSheet(item: $dressing, title: { (_: PlotToDress) -> String in "Dress your plot" }, detent: .page) { (p: PlotToDress) in
            PlotLookPage(plot: p.plot).environment(store)
        }
        .task { await CityShared.shared.load(key) }
        .navigationDestination(item: $renovating) { (id: String) in HomeFlipPage(flipID: id, country: countryCode) }
        .closesOnRetap(of: .build) { renovating = nil; showsMore = false }
    }

    private var moreRow: some View {
        PlaceLinkRow(icon: .info, title: "More about this place", detail: "Prices nearby, good and bad", identifier: "city-more-place") { showsMore = true }
    }

    @ViewBuilder private func main(_ place: CityPlaceRead, read: CityMapRead, held: CityMapSummary, mine: CityOwnedFacts?) -> some View {
        PlaceArtLayer(key: .city(place.id)) { EmptyView() }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
        PlaceHeadline(title: headline(place, mine: mine), sentence: sentence(place, held: held, mine: mine))
        if let mine {
            PlaceFacts(facts: [PlaceFact(value: district(place), label: "the district"),
                               PlaceFact(value: "\(place.place.floorM2) m\u{00B2}", label: "floor space"),
                               PlaceFact(value: held.currency.amount(mine.worth), label: "worth now")])
            HStack {
                Text("Rent coming in a month").mbFace(15, 500, MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(held.currency.amount(mine.rentIn)).mbFace(15, 800, MB.ink, .figure)
            }
            .accessibilityElement(children: .combine)
        } else {
            PlaceFacts(facts: [PlaceFact(value: place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}",
                                         label: "\(place.place.floorM2 > 0 ? "floor" : "land"), \(district(place))"),
                               PlaceFact(value: place.place.floorM2 > 0 ? "\(place.customerCapacity)" : place.place.kind == .house ? "\(place.place.residents())" : "-",
                                         label: place.place.kind == .house ? "live here" : "customers fit"),
                               PlaceFact(value: place.place.footfall.formatted(), label: "people pass a day")])
        }
        if let cityRetry { MBEmptyState.error(title: CityWords.unreachable, retry: cityRetry) }
        actions(place, held: held)
        if mine == nil {
            CityReasonList(reasons: Array(store.cityWhy(read, placeID: placeID).prefix(3)))
        }
        VStack(spacing: 0) {
            if let mine, let ref = mine.ref, ref.kind != .plot {
                PlaceLinkRow(icon: .building, title: "Open the property", detail: "Floors, who works here, sell it", identifier: "city-open-property") {
                    openProperty(ref)
                }
            }
            if place.place.residents() > 0 {
                PlaceLinkRow(icon: .team, title: "Who lives here", detail: Figures.counted(place.place.residents(), "person", "people"), identifier: "city-page-residents") {
                    store.push(.cityResidents(placeID: place.id))
                }
            }
            if let mine {
                PlaceLinkRow(icon: .shield, title: CityPlaceWords.protect(floorM2: place.place.floorM2), detail: mine.protection, identifier: "city-protect") {
                    store.push(.cityMeasures(placeID: place.id))
                }
            }
            moreRow
        }
    }

    @ViewBuilder private func more(_ place: CityPlaceRead, read: CityMapRead, held: CityMapSummary, mine: CityOwnedFacts?) -> some View {
        let reasons: [CityReason] = store.cityWhy(read, placeID: placeID)
        PlaceHeadline(title: summaryLine(reasons), sentence: valueLine(place, currency: held.currency))
        PlaceFacts(facts: [PlaceFact(value: place.place.floorM2 > 0 ? "\(place.customerCapacity)" : "\(place.place.landM2) m\u{00B2}", label: place.place.floorM2 > 0 ? "customers fit" : "land"),
                           PlaceFact(value: place.place.footfall.formatted(), label: "people pass a day"),
                           PlaceFact(value: held.currency.compact(Double(place.monthlyLandTax)), label: CityPlaceWords.taxLabel(floorM2: place.place.floorM2))])
        if let ref = mine?.ref, store.engine?.plotLookRead(plot: ref) != nil {
            PlaceLinkRow(icon: .edit, title: "Dress the plot", detail: "Plants, tables, signs and lights", identifier: "city-dress-plot") {
                dressing = PlotToDress(plot: ref)
            }
        }
        CityNeighbourActions(town: key, place: place)
        if !reasons.isEmpty {
            Text("Good and bad here").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
            CityReasonList(reasons: reasons)
        }
        if !place.allowed.isEmpty { BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).") }
        if mine != nil, let reputation = store.engine?.state.areaReputationRead(cityID: cityID, countryCode: countryCode) {
            CityReputationRows(read: reputation)
        }
        if place.status == .taken { CityPlaceStory(read: read, place: place, currency: held.currency) }
        renovation(read, key: key)
        if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: read.cityName) }
        marketStrips(place)
        PlaceLandSection(place: place, read: read, protect: false)
        if place.place.starter && place.status != .taken {
            BuildNote(text: place.status == .mine ? "Starter place for new players. It can be sold \(LateTuning.bundled.newPlayer.starterResaleDays) days after you take it." : CityPlaceWords.reserved + ".")
        }
        if place.status == .free && place.hoardingFee > 0 {
            BuildNote(text: "City fee for holding much of this area: \(held.currency.amount(Double(place.hoardingFee))), included in the price.")
        }
        if place.place.floorM2 == 0 {
            CityDisclosureRow(title: "How land tax works", identifier: "city-tax-rules") { BuildNote(text: CityPlaceWords.taxRules()) }
        }
        FundingPlaceSection(countryCode: countryCode, cityID: cityID, placeID: placeID, emptyPlot: CityPlaceWords.offersFunding(mine: place.status == .mine, floorM2: place.place.floorM2, ownLand: place.holder?.tenure == .own && place.holder?.companyKey == nil, building: false), mine: place.status == .mine)
        if let holder = place.holder, !holder.mine { AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name)) }
    }

    private func district(_ place: CityPlaceRead) -> String {
        place.zoneName.isEmpty ? place.place.area.name() : place.zoneName
    }

    private func facts(of place: CityPlaceRead) -> CityOwnedFacts? {
        guard place.status == .mine, let e = store.engine else { return nil }
        let ref: AssetRef? = e.state.cityRecord(placeID: place.id)?.ref
        var out = CityOwnedFacts(ref: ref, noun: CityMapText.kind(place.place.kind).lowercased(), worth: Double(place.buildingValue + place.landValue))
        guard let ref else { return out }
        if ref.kind == .building, let built = e.buildBuilding(ref.id) {
            out.worth = built.value
            switch built.usage {
            case .townTenants, .rentedToPlayer: out.rentIn = built.monthlyRent
            default: break
            }
            out.lived = built.usage == .livedIn
            out.rented = out.rentIn > 0
        }
        if let company = e.state.holdings.record(ref)?.usedBy { out.company = e.state.company(company)?.name }
        out.owned = place.holder?.tenure != .lease
        let status = e.areaStatus(ref)
        let fitted: Int = status?.measures.filter { $0.fitted }.count ?? 0
        let left: Int = (status?.measures.count ?? 0) - fitted
        out.protection = fitted == 0 ? "Nothing fitted yet, \(left) to choose" : "\(fitted) fitted, \(left) more to choose"
        return out
    }

    private func headline(_ place: CityPlaceRead, mine: CityOwnedFacts?) -> String {
        if let mine {
            if let company = mine.company { return "\(company) works here." }
            if mine.ref.map({ store.publishedListing($0) != nil }) == true { return "Waiting for a tenant." }
            if place.holder?.askPrice != nil { return "It is for sale." }
            if mine.lived { return "You live here." }
            if mine.rented { return "It is rented out." }
            return "It stands empty."
        }
        if place.status == .free { return CityPlaceWords.state(place) }
        let first: String = PlaceSentences.first(place.holder?.name ?? "A player")
        if place.holder?.askPrice != nil { return "\(first) sells this \(CityMapText.kind(place.place.kind).lowercased())." }
        if let offer = place.offer { return offer.isSale ? "\(offer.landlord) sells this." : "\(offer.landlord) rents this out." }
        return "This \(CityMapText.kind(place.place.kind).lowercased()) is in use."
    }

    private func sentence(_ place: CityPlaceRead, held: CityMapSummary, mine: CityOwnedFacts?) -> String {
        if let mine {
            if mine.company != nil { return mine.owned ? "You own the place, so it pays no rent." : "You rent it for \(held.currency.amount(Double(place.monthlyRent))) a month." }
            if let row = mine.ref.flatMap({ store.publishedListing($0) }) { return "You own it. You ask \(store.unitPrice(row.unitPrice)) a month." }
            if let ask = place.holder?.askPrice { return "You ask \(held.currency.amount(Double(ask)))." }
            return mine.owned ? "You own it." : "You rent it."
        }
        if place.status == .free { return "" }
        return [place.holder?.name, place.holder?.company].compactMap { $0 }.joined(separator: ", ")
    }

    private func summaryLine(_ reasons: [CityReason]) -> String {
        let good: CityReason? = reasons.first { $0.good }
        let bad: CityReason? = reasons.first { !$0.good }
        switch (good, bad) {
        case (let good?, let bad?): return "\(good.text), but \(bad.text.lowercased())."
        case (let good?, nil): return "\(good.text)."
        case (nil, let bad?): return "\(bad.text)."
        default: return "About this place"
        }
    }

    private func valueLine(_ place: CityPlaceRead, currency: Currency) -> String {
        if place.place.floorM2 == 0 { return "Land \(currency.amount(Double(place.landValue)))." }
        return "Land \(currency.amount(Double(place.landValue))), building \(currency.amount(Double(place.buildingValue)))."
    }

    private func openProperty(_ ref: AssetRef) {
        if ref.kind == .building, store.engine?.home(buildingID: ref.id) != nil {
            store.openHome(buildingID: ref.id)
        } else {
            store.push(ref.kind == .plot ? .plot(ref.id) : .building(ref.id))
        }
    }

    private func ownPlot(_ place: CityPlaceRead) -> BuildPlotRead? {
        guard place.status == .mine, let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref, ref.kind == .plot else { return nil }
        return store.buildPlotNow(ref.id)
    }

    private func isCityLand(_ place: CityPlaceRead) -> Bool {
        place.status == .free && place.place.floorM2 == 0 && place.offer == nil
    }

    @ViewBuilder private func plotDetails(_ place: CityPlaceRead, shared: Bool) -> some View {
        let seekers: [CityHomeSeeker] = store.citySeekers(placeID: place.id)
        let flats: Bool = !seekers.isEmpty && PlotFit.refusal(.apartments, at: place.place, country: countryCode, city: cityID) == nil
        PlotBanner(placeID: place.id, squareMetres: Double(place.place.landM2),
                   pieces: store.engine?.plotDressing(placeID: place.id, area: place.place.area) ?? [], narrow: place.place.area == .oldTown)
        Text(flats ? "Flats would do best here." : "Plot for sale").mbFace(24, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        if !seekers.isEmpty { CitySeekerList(place: place, seekers: seekers) }
        let reserved: String? = store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) }
        if let reserved { BuildNote(text: reserved) }
        Button("Buy for \(store.cityMapSummary(key)?.currency.amount(Double(place.price)) ?? "")") { openPurchase(place, shared: shared) }
            .buttonStyle(BuildButtonStyle())
            .disabled(reserved != nil)
            .accessibilityIdentifier("city-buy")
        Text("Good and bad").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func renovation(_ read: CityMapRead, key: CityKey) -> some View {
        if let flip = CityFlips.shared.placed(key: key, homeCity: store.engine?.state.player.cityID ?? "", places: read.places)[placeID] {
            BuildNote(text: "Your renovation: \(flip.title), \(HomeFlipStage.of(flip).rawValue.lowercased()).")
            Button("Open your renovation") { renovating = flip.id }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-renovation")
        }
    }

    @ViewBuilder private var lettingSheet: some View {
        if let ref = store.engine?.state.cityRecord(placeID: placeID)?.ref {
            TradeListingEditor(target: .place(ref), listed: { letting = false })
        }
    }

    @ViewBuilder private func marketStrips(_ place: CityPlaceRead) -> some View {
        let land: Bool = place.place.floorM2 == 0
        if place.status != .mine {
            let price: Double = place.holder?.askPrice.map { Double($0) } ?? Double(place.price)
            PlaceMarketStrip(placeID: place.id, countryCode: countryCode, rent: false, land: land, yours: price,
                             yoursWhat: land ? "This plot" : "This place", sales: true)
            if place.status == .free && !land {
                PlaceMarketStrip(placeID: place.id, countryCode: countryCode, rent: true, land: false, yours: Double(place.monthlyRent), yoursWhat: "This rent")
            }
        }
    }

    @ViewBuilder private func actions(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
        if place.status == .taken { FriendHomeDoor(placeID: place.id) }
        if place.status == .mine {
            own(place)
        } else if let offer = place.offer {
            Button(offer.isSale ? "See the sale" : "See it in AirStay") { store.openApp(.airStay, request: .airStayListing(offer.offerID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-offer")
        } else if place.status == .free {
            free(place, held: held)
        } else if let ask = place.holder?.askPrice {
            Button("Buy for \(held.currency.amount(Double(ask)))") { deal(.buy, place: place, price: ask, currency: held.currency) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending || !(held.shared || online?.isGuest == true))
                .accessibilityIdentifier("city-buy-player")
        } else {
            BuildNote(text: "This place is in use. It is not for sale or rent.")
        }
    }

    @ViewBuilder private func own(_ place: CityPlaceRead) -> some View {
        HomeEntry.mapCard(cityPlaceID: place.id)
        if let ref = store.engine?.state.cityRecord(placeID: place.id)?.ref {
            if let row = store.publishedListing(ref) { PublishedPlaceCard(row: row) }
            if let company = store.engine?.state.holdings.record(ref)?.usedBy {
                Button("Go inside") { store.openCompany(company) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-company")
            } else if ref.kind == .building && store.engine?.buildBuilding(ref.id)?.kind == .house {
                Button("Go inside") { store.openHome(buildingID: ref.id) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-home")
            }
            if canLet(ref) {
                Button("Let it out in AirStay") { letting = true }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-let")
            }
            if place.holder?.askPrice != nil {
                Button("Stop selling") { stopSelling(ref) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("city-stop-selling")
            }
        } else {
            BuildNote(text: "This place is held in your name online.")
        }
    }

    private func canLet(_ ref: AssetRef) -> Bool {
        store.engine?.placeLettables().contains { (p: PlaceLettable) -> Bool in p.ref == ref && p.block == nil } ?? false
    }

    @ViewBuilder private func free(_ place: CityPlaceRead, held: CityMapSummary) -> some View {
        let companies: [Company] = store.engine.flatMap { (e: GameEngine) -> [Company]? in
            e.cityProfile(cityID: cityID, countryCode: countryCode).map { e.cityCompanies(for: place.place, in: $0) }
        } ?? []
        let reserved: String? = store.engine.flatMap { CityPlaceWords.reservedRefusal($0, place) }
        if let reserved { BuildNote(text: reserved) }
        if place.place.kind == .house && !isCityLand(place) || place.place.floorM2 == 0 && !isCityLand(place) {
            Button(place.place.floorM2 == 0 ? "See price" : "Buy for \(held.currency.amount(Double(place.price)))") { openPurchase(place, shared: held.shared) }
                .buttonStyle(BuildButtonStyle())
                .disabled(reserved != nil)
                .accessibilityIdentifier("city-buy")
        }
        if place.place.floorM2 > 0 && place.place.kind != .house {
            Button("See it in AirStay") { store.openApp(.airStay, request: .airStayListing("city:" + place.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-airstay")
        }
        ForEach(companies) { (company: Company) in offer(company, place: place, currency: held.currency).disabled(reserved != nil) }
        if companies.isEmpty && CityPlaceWords.suggestsBusiness(place.place.kind, floorM2: place.place.floorM2) {
            BuildNote(text: "No business of yours in this city can use this place. It suits: \(place.place.uses.joined(separator: ", ")).")
            Button("Start a business") { store.push(.newCompany) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-new-company")
        }
    }

    @ViewBuilder private func offer(_ company: Company, place: CityPlaceRead, currency: Currency) -> some View {
        let terms: CityDealTerms? = store.engine?.cityDealTerms(placeID: place.id, companyID: company.id, cityID: cityID, countryCode: countryCode,
                                                               rent: place.monthlyRent, price: place.price)
        if let terms {
            Button("Rent for \(company.name), \(currency.amount(terms.monthlyRent)) a game month") { deal(.rent(company: company.id, replacing: false), place: place, price: place.price, currency: currency) }
                .buttonStyle(BuildButtonStyle())
                .disabled(sending)
                .accessibilityIdentifier("city-rent-\(company.id)")
            BuildNote(text: "\(currency.amount(terms.toRent)) now for the deposit and fit-out.")
            BuildNote(text: "Rent is paid when your game reaches month end. Left unused for 30 real days, the place goes back to the city.")
            if place.place.floorM2 > 0 {
                Button("Buy for \(company.name), \(currency.amount(terms.price))") { deal(.buyFor(company: company.id), place: place, price: place.price, currency: currency) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .disabled(sending)
                    .accessibilityIdentifier("city-buy-\(company.id)")
                BuildNote(text: "\(currency.amount(terms.toBuy)) now, the rest is a mortgage.")
            }
        }
    }

    private func choice(_ place: CityPlaceRead, price: Int) -> CityPlaceChoice {
        CityPlaceChoice(placeID: place.id, countryCode: countryCode, cityID: cityID, address: place.place.address,
                        monthlyRent: place.monthlyRent, price: price)
    }

    private func openPurchase(_ place: CityPlaceRead, shared: Bool) {
        guard !AccountGate.shared.stops(.cityPlace) else { return }
        store.push(.contractDeal(.cityPlace(choice(place, price: place.price), shared: shared)))
    }

    private func deal(_ order: CityDealOrder, place: CityPlaceRead, price: Int, currency: Currency) {
        guard !sending else { return }
        sending = true
        cityRetry = nil
        let picked: CityPlaceChoice = choice(place, price: price)
        Task { @MainActor in
            defer { sending = false }
            switch await store.cityDeal(order, at: picked, online: online) {
            case .done:
                MBHaptics.play(.outcomeGood)
                store.show("\(picked.address) is yours.", tone: "good")
            case .refused(let why) where why == CityWords.unreachable: cityRetry = { deal(order, place: place, price: price, currency: currency) }
            case .refused(let why): store.show(why, tone: "warn")
            }
        }
    }

    private func stopSelling(_ ref: AssetRef) {
        guard !sending else { return }
        sending = true
        Task { @MainActor in
            defer { sending = false }
            if let why = await store.cityAsk(ref, price: nil) { store.show(why, tone: "warn") }
        }
    }
}

private struct CityEmptyNote: View {
    var placeID: String
    @State private var hold: CityMineRead.Hold?

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            if let returns = hold?.returnsAt {
                RealTimeLabel("Empty. Returns to the city on \(RealTimeWords.day(Date(timeIntervalSince1970: returns))).", color: MB.caution, identifier: "city-empty-returns")
            }
            if let rises = hold?.taxRisesAt {
                RealTimeLabel("Tax is rising while empty: next rise on \(RealTimeWords.day(Date(timeIntervalSince1970: rises))).", color: MB.caution, identifier: "city-empty-tax")
            }
        }
        .task(id: placeID) {
            let mine: CityMineRead? = try? await CityShared.shared.service.cityMine()
            hold = mine?.holds.first { (h: CityMineRead.Hold) -> Bool in h.placeID == placeID }
        }
    }
}
