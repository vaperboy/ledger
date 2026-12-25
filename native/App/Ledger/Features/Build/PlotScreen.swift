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
    @State private var more = false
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
        .mbPageLook(MBAppLook.city)
        .accessibilityIdentifier("plot-page")
        .task(id: spot?.placeID ?? "") { if let spot { await CityShared.shared.load(spot.key) } }
        .mbSheet(isPresented: $selling, title: "Sell the plot", detent: .page) {
            TradeListingEditor(target: .property(ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $dressing, title: "Dress your plot", detent: .page) {
            PlotLookPage(plot: ref).environment(store)
        }
        .navigationDestination(isPresented: $more) { PlotMorePage(plotID: plotID) }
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
                          sentence: facts.sentence(letting: letting, paying: paying, asking: asking, building: plot.projectID != nil))
        }
        PlaceFacts(facts: facts.row(plot: plot, letting: letting, paying: paying, store: store))
        main(plot, letting: letting, paying: paying, asking: asking, frozen: frozen)
        if plot.projectID == nil && paying.contractID == nil {
            tiles(plot, facts: facts, letting: letting, frozen: frozen)
        }
        if let row = store.publishedListing(ref) { PublishedPlaceCard(row: row) }
        PlaceLinkRow(icon: .info, title: "More about this plot", detail: "Good and bad points, price, protection", identifier: "plot-more") { more = true }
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
            VStack(spacing: MB.Space.s) {
                Button("Build here") { store.push(.designBuilding(plotID)) }
                    .buttonStyle(BuildButtonStyle())
                    .disabled(frozen)
                    .accessibilityIdentifier("plot-build")
                BuildNote(text: "Pay for it yourself, or collect the money from others.")
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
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
        if paying.contractID != nil { return "You are paying for this plot" }
        if building { return "You are building here" }
        if let letting { return letting.state == .offered ? "Offered for rent" : "\(letting.tenantName ?? "Someone") rents it" }
        if asking != nil { return "Your plot is for sale" }
        return "Your plot earns nothing yet"
    }

    func sentence(letting: PlotLetRead?, paying: PlotPayments, asking: Int?, building: Bool) -> String {
        if paying.contractID != nil { return "\(Figures.percent(paying.share, decimals: 0)) paid, \(Figures.counted(paying.daysLeft, "day", "days")) left." }
        if building { return "The building site is on your land." }
        if let letting { return "Let as \(letting.use.buildTitle.lowercased())." }
        if asking != nil { return "It stays yours until somebody buys it." }
        return "The land tax grows each month it stays empty."
    }

    func row(plot: BuildPlotRead, letting: PlotLetRead?, paying: PlotPayments, store: GameStore) -> [PlaceFact] {
        if paying.contractID != nil {
            return [PlaceFact(value: Figures.percent(paying.share, decimals: 0), label: "paid"),
                    PlaceFact(value: "\(paying.daysLeft)", label: "days left"),
                    PlaceFact(value: store.buildMoney(paying.daily), label: "a day")]
        }
        var out: [PlaceFact] = [PlaceFact(value: BuildText.size(plot.sizeM2), label: "of land")]
        if let letting {
            out.append(PlaceFact(value: store.buildMoney(letting.monthlyRent), label: "rent a month"))
        } else if let city {
            let passing: String = PlotWords.passing(footfall: city.place.footfall, reasons: reasons(store))
            out.append(PlaceFact(value: city.place.footfall.formatted(), label: "people pass a day", note: passing))
        }
        if let asking = city?.holder?.askPrice {
            out.append(PlaceFact(value: store.buildMoney(Double(asking)), label: "asking price"))
        } else if let city {
            out.append(PlaceFact(value: store.buildMoney(Double(city.monthlyLandTax)), label: "land tax a month",
                                 note: letting == nil && plot.projectID == nil ? "Rising" : "", tint: MB.loss))
        }
        return out
    }

    private func reasons(_ store: GameStore) -> [CityReason] {
        guard let city, let read = store.cityMapSummary(CityKey(countryCode: city.countryCode, cityID: city.cityID))?.read else { return [] }
        return store.cityWhy(read, placeID: city.id)
    }
}
