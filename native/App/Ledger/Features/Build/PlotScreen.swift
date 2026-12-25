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
    @State private var showsWays = false

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        let plot: BuildPlotRead? = store.buildPlotNow(plotID)
        MBScroll {
            if let plot {
                content(plot)
            } else {
                BuildHeader(title: "Plot")
                MBEmptyState.nothingYet(title: "This plot is no longer in your list. It may have been built on.")
            }
        }
        .buildPage()
        .mbSheet(isPresented: $selling, title: "Sell the plot", detent: .page) {
            TradeListingEditor(target: .property(ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $dressing, title: "Dress your plot", detent: .page) {
            PlotLookPage(plot: ref).environment(store)
        }
    }

    @ViewBuilder private func content(_ plot: BuildPlotRead) -> some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(ref)
        let spot: (key: CityKey, placeID: String)? = store.cityKey(of: plot.ref)
        let pieces: [PremisesLookItem] = spot.map { (s: (key: CityKey, placeID: String)) -> [PremisesLookItem] in
            store.engine?.plotDressing(placeID: s.placeID, area: store.engine?.cityPlace(of: ref)?.area ?? .suburbs) ?? []
        } ?? []
        if let spot, letting == nil {
            PlotBanner(placeID: spot.placeID, squareMetres: plot.sizeM2, pieces: pieces, narrow: store.engine.map { PlotArt.narrow($0, plot: ref) } ?? false,
                       logoCompany: store.engine?.state.companies.first { $0.status == .open })
                .overlay(alignment: .topLeading) { BuildFloatingBack() }
        } else {
            PlotSurvey(tenant: letting?.use.tenant ?? .bare, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: "Yours")
                .padding(.horizontal, -MB.Space.page)
                .overlay(alignment: .topLeading) { BuildFloatingBack() }
        }
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Your plot, \(store.engine?.cityPlace(of: ref)?.address ?? plot.district)").mbFace(22, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
            BuildNote(text: "\(BuildText.size(plot.sizeM2)) of land. \(letting == nil ? "Looks only, it earns nothing." : "")")
            if let letting {
                Text("Let as \(letting.use.buildTitle.lowercased()), +\(store.buildMoney(letting.monthlyRent)) a month").mbFace(13, 700, MB.gain)
            }
        }
        if plot.projectID == nil && spot != nil { BuildNote(text: CityPlaceWords.taxRules()) }
        PlotFigures(figures: PlotWords.dressing(pieces))
        HStack(spacing: MB.Space.s) {
            Button("Sell or build") {
                MBHaptics.play(.tick)
                showsWays.toggle()
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .large))
            .accessibilityIdentifier("plot-ways")
            Button("Dress plot") { dressing = true }
                .buttonStyle(MBPrimaryButtonStyle())
                .accessibilityIdentifier("plot-dress")
        }
        let target: AssetRef = ref
        let s: PlotPayments = store.summary("build.plotPayments.\(plotID)") { (e: GameEngine) -> PlotPayments in PlotPayments.make(e, plot: target) } ?? PlotPayments()
        payments(s)
        FrozenNotice(asset: plot.ref)
        if let spot {
            FundingPlaceSection(countryCode: spot.key.countryCode, cityID: spot.key.cityID, placeID: spot.placeID, emptyPlot: plot.projectID == nil, mine: true)
        }
        if let projectID = plot.projectID {
            Button("Open the build") { store.push(.buildProject(projectID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-open-project")
        } else if let row = store.publishedListing(ref) {
            PublishedPlaceCard(row: row)
        } else if showsWays {
            ways(plot, letting: letting, buildDetail: s.buildDetail)
        }
    }

    @ViewBuilder private func payments(_ s: PlotPayments) -> some View {
        if let id = s.contractID {
            Button {
                MBHaptics.play(.tick)
                store.push(.contract(id))
            } label: {
                VStack(spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text("\(Figures.percent(s.share, decimals: 0)) paid, \(s.daysLeft) days left").mbFace(12, 600)
                        Spacer(minLength: MB.Space.s)
                        Text("\(store.buildMoney(s.daily)) a day").mbFace(12, 700).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    MBProgressBar(fraction: s.share, tint: MB.brass, height: 8)
                }
                .frame(minHeight: MB.Space.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("contract-row-\(id)")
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

    private func ways(_ plot: BuildPlotRead, letting: PlotLetRead?, buildDetail: String) -> some View {
        let frozen: Bool = store.engine?.frozenReason(plot.ref) != nil
        let best: PlotUseRead? = store.engine?.plotUses(ref).first { $0.blocked == nil }
        let rent: String = letting.map { (l: PlotLetRead) -> String in store.compact(l.monthlyRent) + "/mo" }
            ?? best.map { (u: PlotUseRead) -> String in store.compact(u.fairRent) + "/mo" } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("What will you do with it?").mbFace(14, 700).accessibilityAddTraits(.isHeader)
            BuildNote(text: "Worth \(store.buildMoney(plot.value)) today, the price you paid was \(store.buildMoney(plot.paid))")
            BuildWayRow(icon: .wrench, title: "Build on it", detail: letting != nil ? "End the letting first" : (buildDetail.isEmpty ? plot.intendedKind.title : buildDetail), value: "Design", main: true, identifier: "plot-build") {
                store.push(.designBuilding(plotID))
            }
            .disabled(frozen || letting != nil)
            BuildWayRow(icon: .exchange, title: letting == nil ? "Rent it out" : "See the letting", detail: Self.rentDetail(farm: plot.intendedKind == .farm), value: rent, identifier: "plot-rent") {
                store.push(.rentPlot(plotID))
            }
            .disabled(frozen && letting == nil)
            BuildWayRow(icon: .tag, title: "Sell it", detail: "To players in Marketplace", value: store.compact(plot.value), identifier: "plot-sell") {
                selling = true
            }
            .disabled(frozen || letting != nil)
        }
    }
}
