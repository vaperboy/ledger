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

    static func freeState(_ kind: CityPlaceKind, floorM2: Int, residents: Int) -> String {
        if floorM2 == 0 { return "Free plot" }
        if kind != .house { return "Empty. Rent it from the city" }
        if residents == 0 { return "Free, the city sells it" }
        return "The city owns it. " + Figures.counted(residents, "person rents", "people rent") + " here"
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

    static func cardButton(_ kind: CityPlaceKind, free: Bool) -> String {
        guard free else { return "Open" }
        return kind == .house ? "See this house" : "See the place"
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
                CityAreaRow(icon: reason.good ? .check : .close, tint: reason.good ? MB.gain : MB.loss, title: reason.text)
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

struct CityOwnPlotTop: View {
    var place: CityPlaceRead
    var plot: BuildPlotRead
    var dress: () -> Void
    @Environment(GameStore.self) private var store

    var body: some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(plot.ref)
        let pieces: [PremisesLookItem] = store.engine?.plotDressing(placeID: place.id, area: place.place.area) ?? []
        let progress: Double? = store.engine?.buildProjectProgress(onPlot: plot.ref)
        let frozen: Bool = store.engine?.frozenReason(plot.ref) != nil
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let letting {
                PlotSurvey(tenant: letting.use.tenant, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: "Yours")
                    .padding(.horizontal, -MB.Space.page)
            } else {
                PlotBanner(placeID: place.id, squareMetres: plot.sizeM2, pieces: pieces, narrow: store.engine.map { PlotArt.narrow($0, plot: plot.ref) } ?? false,
                           logoCompany: store.engine?.state.companies.first { $0.status == .open })
                    .overlay {
                        if plot.projectID != nil { CityPlacePicture(read: place, height: 180).accessibilityIdentifier("city-build-site") }
                    }
            }
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(plot.projectID == nil ? "Your plot, \(place.place.address)" : CityPlaceWords.heading(place, building: true))
                    .mbFace(22, 800, MB.ink, .title)
                    .accessibilityAddTraits(.isHeader)
                if let progress, plot.projectID != nil {
                    BuildNote(text: CityPlaceWords.built(progress))
                } else {
                    BuildNote(text: "\(BuildText.size(plot.sizeM2)) of land. \(letting == nil ? "This land earns nothing yet. Rent it out or build on it." : "")")
                }
                if let letting {
                    Text("Let as \(letting.use.buildTitle.lowercased()), +\(store.buildMoney(letting.monthlyRent)) a month").mbFace(13, 700, MB.gain)
                }
            }
            PlotFigures(figures: PlotWords.dressing(pieces))
            if let projectID = plot.projectID {
                Button("Open the build") { store.push(.buildProject(projectID)) }
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-open-build")
            } else {
                Button("Build here") { store.push(.designBuilding(plot.ref.id)) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(frozen || letting != nil)
                    .accessibilityIdentifier("city-build-here")
                if letting != nil { BuildNote(text: "End the letting first") }
            }
            FrozenNotice(asset: plot.ref)
            HStack(spacing: MB.Space.s) {
                Button("Sell or build") { store.push(.plot(plot.ref.id)) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("city-open-property")
                if store.engine?.plotLookRead(plot: plot.ref) != nil {
                    Button("Dress plot", action: dress)
                        .buttonStyle(MBSecondaryButtonStyle(size: .large))
                        .accessibilityIdentifier("city-dress-plot")
                }
            }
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
        choose == nil && place.status == .free && place.offer == nil && (place.place.floorM2 == 0 || place.place.kind == .house || place.place.kind == .farm)
    }

    @ViewBuilder private var standard: some View {
        if freeCard {
            CityFreeCard(summary: summary, place: place, details: open, close: close)
        } else {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                title
                surroundings
                if place.status == .taken && choose == nil { FriendHomeDoor(placeID: place.id) }
                holderSafety(place)
                if choose != nil {
                    chooser
                    if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: summary.read?.cityName ?? "", select: choose == nil ? nil : show) }
                } else {
                    Button(CityPlaceWords.cardButton(place.place.kind, free: place.status == .free), action: open)
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("city-see")
                }
                if place.place.residents() > 0 && choose == nil { residents }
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
        Button("Who lives here") { store.push(.cityResidents(placeID: place.id)) }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("city-residents")
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                Text(CityPlaceWords.size(place, currency: summary.currency)).mbFace(12, 500, MB.inkSoft).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Text(CityPlaceWords.state(place)).mbFace(12, 700, place.status == .mine ? MB.gain : MB.ink).lineLimit(2)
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

struct CityPlaceScreen: View {
    var countryCode: String
    var cityID: String
    var placeID: String
    var full = false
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
        VStack(spacing: 0) {
            BuildHeader(title: plot != nil ? "Plot" : held?.read?.place(placeID)?.place.address ?? "Place")
            MBScroll(lazy: false) {
                if let held, let read = held.read, let place = read.place(placeID) {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        if let plot {
                            CityOwnPlotTop(place: place, plot: plot, dress: { dressing = PlotToDress(plot: plot.ref) })
                        } else if isCityLand(place) {
                            plotDetails(place, shared: held.shared)
                        } else {
                            PlaceArtLayer(key: .city(place.id)) { EmptyView() }
                                .frame(height: 180)
                                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        }
                        facts(place, currency: held.currency, headed: plot == nil && !isCityLand(place))
                        if place.status == .taken { CityPlaceStory(read: read, place: place, currency: held.currency) }
                        renovation(read, key: key)
                        CityReasonList(reasons: store.cityWhy(read, placeID: placeID))
                        if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: read.cityName) }
                        marketStrips(place)
                        if place.place.residents() > 0 {
                            Button("Who lives here") { store.push(.cityResidents(placeID: place.id)) }
                                .buttonStyle(BuildButtonStyle(kind: .outline))
                                .accessibilityIdentifier("city-page-residents")
                        }
                        land(place, read: read)
                        if let cityRetry { MBEmptyState.error(title: CityWords.unreachable, retry: cityRetry) }
                        actions(place, held: held, ownPlot: plot != nil)
                        CityNeighbourActions(town: key, place: place)
                        FundingPlaceSection(countryCode: countryCode, cityID: cityID, placeID: placeID, emptyPlot: CityPlaceWords.offersFunding(mine: place.status == .mine, floorM2: place.place.floorM2, ownLand: place.holder?.tenure == .own && place.holder?.companyKey == nil, building: plot?.projectID != nil), mine: place.status == .mine)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, MB.Space.page)
                } else {
                    BuildNote(text: "This place is not on the map right now.")
                }
            }
        }
        .buildPage()
        .mbPageLook(plot != nil ? MBAppLook.city : nil)
        .accessibilityIdentifier("city-place-page")
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) { lettingSheet }
        .mbSheet(item: $dressing, title: { (_: PlotToDress) -> String in "Dress your plot" }, detent: .page) { (p: PlotToDress) in
            PlotLookPage(plot: p.plot).environment(store)
        }
        .task { await CityShared.shared.load(key) }
        .navigationDestination(item: $renovating) { (id: String) in HomeFlipPage(flipID: id, country: countryCode) }
        .closesOnRetap(of: .build) { renovating = nil }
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

    private func facts(_ place: CityPlaceRead, currency: Currency, headed: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if headed { Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title) }
            Text("\(place.zoneName.isEmpty ? place.place.area.name() : place.zoneName). \(CityPlaceWords.state(place)).").mbFace(13, 500, MB.inkSoft)
            if place.place.kind == .house && place.place.residents() > 0 {
                Text(CityPlaceWords.homes(residents: place.place.residents())).mbFace(13, 700)
            }
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: MB.Space.s) {
                figure(place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}", place.place.floorM2 > 0 ? "floor space" : "land")
                if place.place.floorM2 > 0 { figure("\(place.customerCapacity)", "customers fit") }
                figure(place.place.footfall.formatted(), "pass a day")
                figure(currency.compact(Double(place.landValue)), "land about")
                if place.place.floorM2 > 0 { figure(currency.compact(Double(place.buildingValue)), "building about") }
                figure(currency.compact(Double(place.monthlyLandTax)), CityPlaceWords.taxLabel(floorM2: place.place.floorM2))
            }
            if !place.allowed.isEmpty {
                CityDisclosureRow(title: CityPlaceWords.allowedCount(place.allowed.count), identifier: "city-allowed") {
                    BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).")
                }
            }
            if place.place.starter && place.status != .taken {
                BuildNote(text: place.status == .mine ? "Starter place for new players. It can be sold \(LateTuning.bundled.newPlayer.starterResaleDays) days after you take it." : CityPlaceWords.reserved + ".")
            }
            if place.status == .free && place.hoardingFee > 0 {
                BuildNote(text: "City fee for holding much of this area: \(currency.amount(Double(place.hoardingFee))), included in the price.")
            }
            if place.place.floorM2 == 0 {
                CityDisclosureRow(title: "How land tax works", identifier: "city-tax-rules") { BuildNote(text: CityPlaceWords.taxRules()) }
            }
            if let holder = place.holder, !holder.mine { AuthorSafetyButton(author: ContentAuthor(kind: .place, ref: place.id, name: holder.name)) }
        }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(14, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbFace(11, 600, MB.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func land(_ place: CityPlaceRead, read: CityMapRead) -> some View {
        let rows: [CityLandRow] = store.memo("panel.land.\(place.id).\(CityShared.shared.revision)") { $0.cityLand(place.id, in: read) } ?? []
        if !rows.isEmpty { CityLandRows(rows: rows) }
        if place.status == .mine, let ref = store.engine?.areaRef(placeID: place.id), let status = store.engine?.areaStatus(ref) {
            if let weeks = status.surveyReadyInWeeks {
                BuildNote(text: weeks == 1 ? "The survey is out. The result comes next week." : "The survey is out. The result comes in \(weeks) weeks.")
                    .accessibilityIdentifier("city-survey-wait")
            }
            if status.canSurvey {
                Button("Survey for \(store.engine?.homeCurrency.amount(Double(status.surveyCost)) ?? "")") {
                    if store.act({ (e: inout GameEngine) in e.surveyLand(ref) }) != true { store.show("Not enough cash for the survey.", tone: "warn") }
                    else if let service = online?.service, online?.isSignedIn == true {
                        Task {
                            do { try await service.citySurvey(place: place.id) } catch { store.show("The survey is paid for, but the city did not record it. " + CityWords.refusal(error), tone: "warn") }
                        }
                    }
                }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("city-survey")
            }
            Button(CityPlaceWords.protect(floorM2: place.place.floorM2)) { store.push(.cityMeasures(placeID: place.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-protect")
        }
    }

    @ViewBuilder private func actions(_ place: CityPlaceRead, held: CityMapSummary, ownPlot: Bool) -> some View {
        if place.status == .taken { FriendHomeDoor(placeID: place.id) }
        if place.status == .mine {
            own(place, ownPlot: ownPlot)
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

    @ViewBuilder private func own(_ place: CityPlaceRead, ownPlot: Bool) -> some View {
        HomeEntry.mapCard(cityPlaceID: place.id)
        if let reputation = store.engine?.state.areaReputationRead(cityID: cityID, countryCode: countryCode) {
            CityReputationRows(read: reputation)
        }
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
            if !ownPlot {
                Button("Open the property") {
                    if ref.kind == .building, store.engine?.home(buildingID: ref.id) != nil {
                        store.openHome(buildingID: ref.id)
                    } else {
                        store.push(ref.kind == .plot ? .plot(ref.id) : .building(ref.id))
                    }
                }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-open-property")
                if store.engine?.plotLookRead(plot: ref) != nil {
                    Button("Dress plot") { dressing = PlotToDress(plot: ref) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("city-dress-plot")
                }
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
