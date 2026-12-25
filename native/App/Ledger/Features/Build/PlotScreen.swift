import SwiftUI
import GameCore
import Businesses
import Countries
import Property
import Simulation

extension PlotUse {
    var buildTitle: String {
        switch self {
        case .parking: return "Parking"
        case .storageYard: return "Storage yard"
        case .grazing: return "Grazing"
        }
    }

    var tenant: PlotTenant {
        switch self {
        case .parking: return .parking
        case .storageYard: return .storage
        case .grazing: return .grazing
        }
    }
}

struct PlotPayments: ScreenSummary {
    var contractID: Int?
    var share: Double = 0
    var daysLeft: Int = 0
    var daily: Double = 0
    var buildDetail: String = ""

    static func make(_ e: GameEngine, plot: AssetRef) -> PlotPayments {
        var s = PlotPayments()
        if let land = e.buildPlot(plot.id),
           let choice = PlotTrial.choices(e, plot: plot).first(where: { $0.kind == land.intendedKind }) {
            s.buildDetail = "\(choice.kind.title), \(BuildText.floorRange(choice.floorsLow, max(choice.floorsHigh, choice.floorsLow)))"
        }
        let ids = Set(e.state.openContracts(on: plot).map(\.id))
        if let status = e.contractStatuses.first(where: { ids.contains($0.id) && $0.financing == .sellerContract }) {
            s.contractID = status.id
            s.share = status.percentPaid / 100
            s.daysLeft = status.daysLeft
            s.daily = status.dailyPayment
        }
        return s
    }
}

struct PlotScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @State private var selling = false
    @State private var dressing = false
    @State private var stopping = false

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        let plot: BuildPlotRead? = store.buildPlotNow(plotID)
        let spot: (key: CityKey, placeID: String)? = plot.flatMap { store.cityKey(of: $0.ref) }
        MBScroll {
            if let plot {
                content(PlotFacts(store: store, plot: plot, spot: spot), plot: plot, spot: spot)
            } else {
                BuildHeader(title: "Plot")
                MBEmptyState.nothingYet(title: "This plot is no longer in your list. It may have been built on.")
            }
        }
        .buildPage()
        .mbDayNightLook()
        .accessibilityIdentifier("plot-page")
        .task(id: spot?.placeID ?? "") { if let spot { await CityShared.shared.load(spot.key) } }
        .mbSheet(isPresented: $selling, title: "Sell it", detent: .page) {
            TradeListingEditor(target: .property(ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $dressing, title: "Dress your plot", detent: .page) {
            PlotLookPage(plot: ref).environment(store)
        }
    }

    @ViewBuilder private func content(_ facts: PlotFacts, plot: BuildPlotRead, spot: (key: CityKey, placeID: String)?) -> some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(ref)
        let target: AssetRef = ref
        let paying: PlotPayments = store.summary("build.plotPayments.\(plotID)") { (e: GameEngine) -> PlotPayments in PlotPayments.make(e, plot: target) } ?? PlotPayments()
        let frozen: Bool = store.engine?.frozenReason(plot.ref) != nil
        let asking: Int? = facts.city?.holder?.askPrice
        hero(facts, plot: plot, spot: spot, letting: letting)
        if frozen {
            PlaceHeadline(title: facts.headline(letting: letting, paying: paying, asking: asking, building: plot.projectID != nil))
            FrozenNotice(asset: plot.ref)
        } else {
            PlaceHeadline(title: facts.headline(letting: letting, paying: paying, asking: asking, building: plot.projectID != nil),
                          sentence: facts.sentence(letting: letting, paying: paying, asking: asking, building: plot.projectID != nil, store: store))
        }
        PlaceFacts(facts: facts.row(plot: plot, letting: letting, paying: paying, store: store))
            .padding(.vertical, MB.Space.s)
            .overlay(alignment: .top) { MBHairline() }
            .overlay(alignment: .bottom) { MBHairline() }
        main(plot, letting: letting, paying: paying, asking: asking, frozen: frozen)
        if plot.projectID == nil && paying.contractID == nil {
            tiles(plot, facts: facts, letting: letting, frozen: frozen)
        }
        if let row = store.publishedListing(ref) { PublishedPlaceCard(row: row) }
        if let city = facts.city, let read = store.cityMapSummary(CityKey(countryCode: city.countryCode, cityID: city.cityID))?.read {
            PlaceLandSection(place: city, read: read, protect: false)
        }
        NavigationLink { PlotMoreScreen(plotID: plotID).mbDayNightLook() } label: {
            PlotMoreRow(icon: nil, title: "More", detail: "Rent it out, sell it, dress it, protect it")
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("plot-ways")
    }

    @ViewBuilder private func hero(_ facts: PlotFacts, plot: BuildPlotRead, spot: (key: CityKey, placeID: String)?, letting: PlotLetRead?) -> some View {
        PlaceHero(title: facts.address, subtitle: facts.where_) {
            if let spot, letting == nil {
                let pieces: [PremisesLookItem] = store.engine?.plotDressing(placeID: spot.placeID, area: store.engine?.cityPlace(of: ref)?.area ?? .suburbs) ?? []
                PlotBanner(placeID: spot.placeID, squareMetres: plot.sizeM2, pieces: pieces, narrow: store.engine.map { PlotArt.narrow($0, plot: ref) } ?? false,
                           logoCompany: store.engine?.state.companies.first { $0.status == .open }, height: 290)
                    .overlay {
                        if plot.projectID != nil, let city = facts.city {
                            CityPlacePicture(read: city, height: 180).accessibilityIdentifier("city-build-site")
                        } else {
                            PlotPin()
                        }
                    }
            } else {
                PlotSurvey(tenant: letting?.use.tenant ?? .bare, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: "Yours")
            }
        }
    }

    @ViewBuilder private func main(_ plot: BuildPlotRead, letting: PlotLetRead?, paying: PlotPayments, asking: Int?, frozen: Bool) -> some View {
        if let id = paying.contractID {
            Button("Open the contract") { store.push(.contract(id)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("contract-row-\(id)")
        } else if let projectID = plot.projectID {
            Button("Open the build") { store.push(.buildProject(projectID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-open-project")
        } else if letting != nil {
            Button("See the letting") { store.push(.rentPlot(plotID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-rent")
        } else if asking != nil {
            Button("Stop selling") { stopSelling() }
                .buttonStyle(BuildButtonStyle())
                .disabled(stopping)
                .accessibilityIdentifier("city-stop-selling")
        } else {
            Button("Build here") { store.push(.designBuilding(plotID)) }
                .buttonStyle(BuildButtonStyle())
                .disabled(frozen)
                .accessibilityIdentifier("plot-build")
        }
    }

    private func tiles(_ plot: BuildPlotRead, facts: PlotFacts, letting: PlotLetRead?, frozen: Bool) -> some View {
        let best: PlotUseRead? = store.engine?.plotUses(ref).first { $0.blocked == nil }
        let rent: String = best.map { (u: PlotUseRead) -> String in "\(store.buildMoney(u.fairRent)) a month" } ?? Self.rentDetail(farm: plot.intendedKind == .farm)
        return PlaceTiles {
            if letting == nil {
                PlaceTile(icon: .exchange, title: "Rent it out", detail: rent, identifier: "plot-rent") { store.push(.rentPlot(plotID)) }
                    .disabled(frozen)
            }
            PlaceTile(icon: .tag, title: "Sell it", detail: store.buildMoney(plot.value), identifier: "plot-sell") { selling = true }
                .disabled(frozen || letting != nil)
            PlaceTile(icon: .edit, title: "Dress it", detail: "looks only", identifier: "plot-dress") { dressing = true }
        }
    }

    private func stopSelling() {
        guard !stopping else { return }
        stopping = true
        let target: AssetRef = ref
        Task { @MainActor in
            defer { stopping = false }
            if let why = await store.cityAsk(target, price: nil) { store.show(why, tone: "warn") }
        }
    }

    static func rentDetail(farm: Bool) -> String {
        let names: [String] = PlotUse.allCases.filter { $0.needsFarmLand == farm }.map { (use: PlotUse) -> String in
            switch use {
            case .parking: return "parking"
            case .storageYard: return "storage"
            case .grazing: return "grazing"
            }
        }
        return "As " + names.joined(separator: " or ")
    }
}

struct PlotPin: View {
    @Environment(\.mbPalette) private var palette

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            MBIconView(.flag, size: MB.Icon.s, color: palette.ground)
            Text("Your plot").mbFace(14, 700, palette.ground)
        }
        .padding(.horizontal, MB.Space.m)
        .padding(.vertical, MB.Space.s)
        .background(Capsule().fill(MB.ink))
        .accessibilityElement(children: .combine)
    }
}

@MainActor
struct PlotFacts {
    var address: String
    var where_: String
    var city: CityPlaceRead?

    init(store: GameStore, plot: BuildPlotRead, spot: (key: CityKey, placeID: String)?) {
        let place: CityPlace? = store.engine?.cityPlace(of: plot.ref)
        address = place?.address ?? plot.district
        where_ = ["Yours", [place?.area.name() ?? "", plot.cityName].filter { !$0.isEmpty }.joined(separator: ", ")]
            .filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        city = spot.flatMap { (s: (key: CityKey, placeID: String)) -> CityPlaceRead? in store.cityMapSummary(s.key)?.read?.place(s.placeID) }
    }

    func headline(letting: PlotLetRead?, paying: PlotPayments, asking: Int?, building: Bool) -> String {
        if paying.contractID != nil { return "You are paying for this plot." }
        if building { return "Your plot is being built on." }
        if let letting { return letting.state == .offered ? "Your plot is offered for rent." : "Your plot is let." }
        if asking != nil { return "Your plot is for sale." }
        return "Your plot is empty."
    }

    func sentence(letting: PlotLetRead?, paying: PlotPayments, asking: Int?, building: Bool, store: GameStore) -> String {
        if paying.contractID != nil { return "\(Figures.percent(paying.share, decimals: 0)) paid, \(Figures.counted(paying.daysLeft, "day", "days")) left." }
        if building { return "It earns nothing until the building is ready." }
        if let letting { return "Let as \(letting.use.buildTitle.lowercased()). It earns \(store.buildMoney(letting.monthlyRent)) a month." }
        if asking != nil { return "It stays yours until somebody buys it." }
        guard let city, city.monthlyLandTax > 0 else { return "It earns nothing yet." }
        return "It earns nothing yet. Land tax is \(store.buildMoney(Double(city.monthlyLandTax))) a month."
    }

    func row(plot: BuildPlotRead, letting: PlotLetRead?, paying: PlotPayments, store: GameStore) -> [PlaceFact] {
        if paying.contractID != nil {
            return [PlaceFact(value: Figures.percent(paying.share, decimals: 0), label: "paid"),
                    PlaceFact(value: "\(paying.daysLeft)", label: "days left"),
                    PlaceFact(value: store.buildMoney(paying.daily), label: "a day")]
        }
        var out: [PlaceFact] = [PlaceFact(value: BuildText.size(plot.sizeM2), label: "land, \(plot.district.lowercased())"),
                                PlaceFact(value: store.buildMoney(plot.value), label: worth(plot: plot, store: store))]
        if let asking = city?.holder?.askPrice {
            out.append(PlaceFact(value: store.buildMoney(Double(asking)), label: "asking price"))
        } else if let city {
            let passing: String = PlotWords.passing(footfall: city.place.footfall, reasons: reasons(store))
            out.append(PlaceFact(value: city.place.footfall.formatted(), label: "people walk past a day",
                                 note: passing == "Quiet" ? "few" : passing.isEmpty ? "" : "good", tint: passing == "Quiet" ? MB.loss : MB.gain))
        }
        return out
    }

    func worth(plot: BuildPlotRead, store: GameStore) -> String {
        guard let paid = store.engine?.plotPaid(plot.ref) else { return "worth today" }
        if Int(plot.value.rounded()) == Int(paid.rounded()) { return "worth today, same as you paid" }
        return "worth today, you paid \(store.buildMoney(paid))"
    }

    private func reasons(_ store: GameStore) -> [CityReason] {
        guard let city, let read = store.cityMapSummary(CityKey(countryCode: city.countryCode, cityID: city.cityID))?.read else { return [] }
        return store.cityWhy(read, placeID: city.id)
    }
}

struct PlotMoreRow: View {
    var icon: MBIcon?
    var title: String
    var detail: String

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
            HStack(spacing: MB.Space.m) {
                if let icon { MBIconView(icon, size: MB.Icon.m, color: MB.brass).frame(width: 28) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).mbFace(16, 800, MB.ink)
                    Text(detail).mbFace(13, 500, MB.inkSoft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(.chevron, size: MB.Icon.s, color: MB.inkSoft)
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

struct PlotMoreScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @State private var selling = false
    @State private var dressing = false
    @State private var taxShown = false

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: "More about this plot")
            MBScroll(lazy: false) {
                if let plot = store.buildPlotNow(plotID) {
                    content(plot)
                } else {
                    MBEmptyState.nothingYet(title: "This plot is no longer in your list.")
                }
            }
        }
        .buildPage()
        .mbSheet(isPresented: $selling, title: "Sell it", detent: .page) {
            TradeListingEditor(target: .property(ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $dressing, title: "Dress your plot", detent: .page) {
            PlotLookPage(plot: ref).environment(store)
        }
    }

    @ViewBuilder private func content(_ plot: BuildPlotRead) -> some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(ref)
        let spot: (key: CityKey, placeID: String)? = store.cityKey(of: plot.ref)
        let frozen: Bool = store.engine?.frozenReason(plot.ref) != nil
        let best: PlotUseRead? = store.engine?.plotUses(ref).first { $0.blocked == nil }
        let rent: String = letting.map { (l: PlotLetRead) -> String in ", \(store.buildMoney(l.monthlyRent)) a month" }
            ?? best.map { (u: PlotUseRead) -> String in ", about \(store.buildMoney(u.fairRent)) a month" } ?? ""
        Text("You can also earn on it as it is.").mbFace(22, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        VStack(spacing: 0) {
            action(.exchange, letting == nil ? "Rent it out" : "See the letting", PlotScreen.rentDetail(farm: plot.intendedKind == .farm) + rent, "plot-rent", off: plot.projectID != nil || (frozen && letting == nil)) {
                store.push(.rentPlot(plotID))
            }
            action(.tag, "Sell it", "Worth \(store.buildMoney(plot.value)) today", "plot-sell", off: frozen || letting != nil || plot.projectID != nil) { selling = true }
            if store.engine?.plotLookRead(plot: ref) != nil {
                action(.sun, "Dress it", "Fence, trees, sign and lights", "plot-dress", off: false) { dressing = true }
            }
            if let spot {
                action(.document, "Protect it", "Insurance, alarm and cameras", "plot-protect", off: false) {
                    store.push(.cityMeasures(placeID: spot.placeID))
                }
                if plot.projectID == nil {
                    action(.team, "Build together", "A friend builds, a friend lends", "plot-together", off: false) {
                        store.push(.sharedBuild(.ventureStart(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID)))
                    }
                }
            }
        }
        if let spot {
            FundingPlaceSection(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID, emptyPlot: plot.projectID == nil, mine: true)
            if let read = store.cityMapSummary(spot.key)?.read {
                let reasons: [CityReason] = store.cityWhy(read, placeID: spot.placeID)
                if !reasons.isEmpty {
                    Text("Good and bad").mbFace(15, 800, MB.brass).accessibilityAddTraits(.isHeader)
                    CityReasonList(reasons: reasons)
                }
            }
            Button {
                MBHaptics.play(.tick)
                taxShown.toggle()
            } label: {
                PlotMoreRow(icon: .bank, title: "Land tax", detail: "It grows while the plot is empty.")
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("plot-tax")
            if taxShown { BuildNote(text: CityPlaceWords.taxRules()) }
            NavigationLink { CityPlaceScreen(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID, full: true) } label: {
                PlotMoreRow(icon: .building, title: "Everything about this place", detail: "Survey, area, neighbours and offers")
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("plot-everything")
        }
    }

    private func action(_ icon: MBIcon, _ title: String, _ detail: String, _ identifier: String, off: Bool, run: @escaping () -> Void) -> some View {
        Button {
            MBHaptics.play(.tick)
            run()
        } label: {
            PlotMoreRow(icon: icon, title: title, detail: detail)
                .opacity(off ? 0.45 : 1)
        }
        .buttonStyle(MBPressStyle())
        .disabled(off)
        .accessibilityIdentifier(identifier)
    }
}
