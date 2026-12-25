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

    static func heading(_ place: CityPlaceRead) -> String {
        let kind: String = CityMapText.kind(place.place.kind)
        let free: String = place.place.floorM2 == 0 ? "Free plot" : "Empty " + kind.lowercased()
        return "\(place.status == .free ? free : kind), \(place.place.address)"
    }

    static func offered(_ place: CityPlaceRead) -> String {
        let word: String
        switch place.place.kind {
        case .shopBuilding: word = "Shop"
        case .office: word = "Office"
        case .warehouse: word = "Warehouse"
        case .farm: word = "Farm"
        case .forest: word = "Forest"
        case .house: word = "House"
        case .emptyPlot: word = "Plot"
        }
        let plot: Bool = place.place.floorM2 == 0
        return "\(plot ? "Plot" : word) to \(place.forBuying ? "buy" : "rent"), \(place.place.address)"
    }

    static func offer(_ place: CityPlaceRead) -> String {
        place.forBuying ? "Free now. The city sells it." : "Empty now. The city rents it out."
    }

    static func size(_ place: CityPlaceRead, currency: Currency) -> String {
        var parts: [String] = [place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2} of land"]
        if place.place.floorM2 > 0 { parts.append(place.place.floors == 1 ? "1 floor" : "\(place.place.floors) floors") }
        let figure: String = CityMapText.figure(place, currency: currency)
        if !figure.isEmpty { parts.append(figure) }
        return parts.joined(separator: ", ")
    }
}

struct CityReasonList: View {
    var reasons: [CityReason]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(reasons.enumerated()), id: \.offset) { (_: Int, reason: CityReason) in
                CityAreaRow(icon: reason.good ? .check : .close, tint: reason.good ? MB.gain : MB.loss, title: reason.text)
            }
        }
        .accessibilityIdentifier("city-reasons")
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

    private var seekersShown: Bool {
        choose == nil && place.status == .free && place.place.floorM2 == 0 && (store.memo(held("seekers")) { !$0.cityWantsHome(placeID: place.id).isEmpty } ?? false)
    }

    private var standard: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !seekersShown { title }
            if !seekersShown && place.status == .free {
                MBHairline()
                stats
                MBHairline()
            }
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
            if place.status == .taken && choose == nil { FriendHomeDoor(placeID: place.id) }
            holderSafety(place)
            if choose != nil {
                chooser
                if place.status == .free, place.place.floorM2 > 0 { CityStaffingCard(placeID: place.id, town: summary.read?.cityName ?? "", select: choose == nil ? nil : show) }
            } else if place.status == .free && place.place.floorM2 == 0 {
                CityWantsHome(place: place, price: summary.currency.compact(Double(place.price)), close: close, build: open)
            } else if let request = store.cityListingRequest(place) {
                listing(request)
                Button("See the place", action: open)
                    .buttonStyle(MBQuietButtonStyle(textOnly: true))
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                    .accessibilityIdentifier("city-see")
            } else {
                Button(place.status == .free ? "See the place" : "Open", action: open)
                    .buttonStyle(BuildButtonStyle())
                    .accessibilityIdentifier("city-see")
            }
            if place.place.residents() > 0 && choose == nil && place.status != .free { residents }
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

    private var cheapness: (text: String, good: Bool) {
        let value: Double? = summary.read.flatMap { read in
            store.memo(held("cheap")) { (e: GameEngine) -> Double? in CityInsight.heat(.prices, places: read.places, money: e.state.cash)[place.id] } ?? nil
        }
        return CityListRead.verdict(value, buying: place.forBuying, able: Double(place.asked) <= (store.engine?.state.cash ?? 0))
    }

    private var stats: some View {
        let verdict = cheapness
        let floor: Bool = place.place.floorM2 > 0
        return HStack(alignment: .top, spacing: MB.Space.s) {
            stat(summary.currency.compact(Double(place.asked)), place.forBuying ? verdict.text : "a month, " + verdict.text, good: verdict.good)
            stat(floor ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}", floor ? "floor space" : "of land")
            if floor { stat(place.place.floors == 1 ? "1 floor" : "\(place.place.floors) floors", "all yours") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("city-stats")
    }

    private func stat(_ value: String, _ words: String, good: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(17, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(words).mbFace(12, good ? 700 : 500, good ? MB.gain : MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            if place.status == .free { CityPlaceThumb(place: place) }
            VStack(alignment: .leading, spacing: 0) {
                if place.status == .free {
                    Text(CityPlaceWords.offered(place)).mbFace(17, 800, MB.ink, .title).lineLimit(3)
                    Text(CityPlaceWords.offer(place)).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                } else {
                    Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title).lineLimit(2)
                    Text(CityPlaceWords.size(place, currency: summary.currency)).mbFace(12, 500, MB.inkSoft).lineLimit(2)
                    Text(CityMapText.state(place)).mbFace(12, 700, place.status == .mine ? MB.gain : MB.ink).lineLimit(2)
                }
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
        VStack(spacing: 0) {
            BuildHeader(title: held?.read?.place(placeID)?.place.address ?? "Place")
            MBScroll(lazy: false) {
                if let held, let read = held.read, let place = read.place(placeID) {
                    VStack(alignment: .leading, spacing: MB.Space.m) {
                        if isCityLand(place) {
                            CityLandCard(place: place, close: { dismiss() }, seePrice: { openPurchase(place, shared: held.shared) })
                        } else {
                            PlaceArtLayer(key: .city(place.id)) { EmptyView() }
                                .frame(height: 180)
                                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous))
                        }
                        facts(place, currency: held.currency)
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
                        actions(place, held: held)
                        CityNeighbourActions(town: key, place: place)
                        FundingPlaceSection(countryCode: countryCode, cityID: cityID, placeID: placeID, emptyPlot: place.status == .mine && place.place.floorM2 == 0 && place.holder?.tenure == .own && place.holder?.companyKey == nil, mine: place.status == .mine)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, MB.Space.page)
                } else {
                    BuildNote(text: "This place is not on the map right now.")
                }
            }
        }
        .buildPage()
        .mbPageLook(cityLandShown ? MBAppLook.city : nil)
        .accessibilityIdentifier("city-place-page")
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) { lettingSheet }
        .mbSheet(item: $dressing, title: { (_: PlotToDress) -> String in "Dress your plot" }, detent: .page) { (p: PlotToDress) in
            PlotLookPage(plot: p.plot).environment(store)
        }
        .task { await CityShared.shared.load(key) }
        .navigationDestination(item: $renovating) { (id: String) in HomeFlipPage(flipID: id, country: countryCode) }
        .closesOnRetap(of: .build) { renovating = nil }
    }

    private func isCityLand(_ place: CityPlaceRead) -> Bool {
        place.status == .free && place.place.floorM2 == 0 && place.offer == nil
    }

    private var cityLandShown: Bool {
        store.cityMapSummary(key)?.read?.place(placeID).map { isCityLand($0) } ?? false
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

    private func facts(_ place: CityPlaceRead, currency: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(CityPlaceWords.heading(place)).mbFace(17, 800, MB.ink, .title)
            Text("\(place.zoneName.isEmpty ? place.place.area.name() : place.zoneName). \(CityMapText.state(place)).").mbFace(13, 500, MB.inkSoft)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: MB.Space.s) {
                figure(place.place.floorM2 > 0 ? "\(place.place.floorM2) m\u{00B2}" : "\(place.place.landM2) m\u{00B2}", place.place.floorM2 > 0 ? "floor space" : "land")
                figure("\(place.customerCapacity)", "customers fit")
                figure("\(place.place.footfall)", "pass a day")
                figure(currency.compact(Double(place.landValue)), "land about")
                figure(currency.compact(Double(place.buildingValue)), "building about")
                figure(currency.compact(Double(place.monthlyLandTax)), "land tax a game month")
            }
            if !place.allowed.isEmpty { BuildNote(text: "Allowed here: \(place.allowed.joined(separator: ", ")).") }
            if place.place.starter && place.status != .taken {
                BuildNote(text: place.status == .mine ? "Starter place for new players. It can be sold \(LateTuning.bundled.newPlayer.starterResaleDays) days after you take it." : CityPlaceWords.reserved + ".")
            }
            if place.status == .free && place.hoardingFee > 0 {
                BuildNote(text: "City fee for holding much of this area: \(currency.amount(Double(place.hoardingFee))), included in the price.")
            }
            if place.place.floorM2 == 0 { BuildNote(text: CityPlaceWords.taxRules()) }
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
            Button("Protect the place") { store.push(.cityMeasures(placeID: place.id)) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("city-protect")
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
        if companies.isEmpty && place.place.floorM2 > 0 {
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
