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

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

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

    var body: some View {
        let plot: BuildPlotRead? = store.buildPlotNow(plotID)
        let address: String = store.engine?.cityPlace(of: ref)?.address ?? plot?.district ?? "Plot"
        VStack(spacing: 0) {
            BuildHeader(title: address)
            MBScroll {
                if let plot {
                    content(plot)
                } else {
                    MBEmptyState.nothingYet(title: "This plot is no longer in your list. It may have been built on.")
                }
            }
        }
        .buildPage()
    }

    @ViewBuilder private func content(_ plot: BuildPlotRead) -> some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(ref)
        let spot: (key: CityKey, placeID: String)? = store.cityKey(of: plot.ref)
        let pieces: [PremisesLookItem] = spot.map { (s: (key: CityKey, placeID: String)) -> [PremisesLookItem] in
            store.engine?.plotDressing(placeID: s.placeID, area: store.engine?.cityPlace(of: ref)?.area ?? .suburbs) ?? []
        } ?? []
        let row: MarketListingRow? = store.publishedListing(ref)
        if let spot, letting == nil {
            PlotBanner(placeID: spot.placeID, squareMetres: plot.sizeM2, pieces: pieces, narrow: store.engine.map { PlotArt.narrow($0, plot: ref) } ?? false,
                       logoCompany: store.engine?.state.companies.first { $0.status == .open })
        } else {
            PlotSurvey(tenant: letting?.use.tenant ?? .bare, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: "Yours")
                .padding(.horizontal, -MB.Space.page)
        }
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(headline(plot, letting: letting, listed: row != nil)).mbFace(24, 800, MB.ink, .title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            BuildNote(text: sentence(plot, letting: letting, listed: row != nil, spot: spot))
        }
        facts(plot)
        let target: AssetRef = ref
        payments(store.summary("build.plotPayments.\(plotID)") { (e: GameEngine) -> PlotPayments in PlotPayments.make(e, plot: target) } ?? PlotPayments())
        FrozenNotice(asset: plot.ref)
        if let projectID = plot.projectID {
            Button("Open the build") { store.push(.buildProject(projectID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-open-project")
        } else if let row {
            PublishedPlaceCard(row: row)
        } else if letting != nil {
            Button("See the letting") { store.push(.rentPlot(plotID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-rent")
        } else {
            Button("Build here") { store.push(.designBuilding(plotID)) }
                .buttonStyle(BuildButtonStyle())
                .disabled(store.engine?.frozenReason(plot.ref) != nil)
                .accessibilityIdentifier("plot-build")
        }
        NavigationLink { PlotMoreScreen(plotID: plotID) } label: {
            PlotMoreRow(icon: nil, title: "More", detail: "Rent it out, sell it, dress it, protect it")
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("plot-ways")
    }

    private func headline(_ plot: BuildPlotRead, letting: PlotLetRead?, listed: Bool) -> String {
        if plot.projectID != nil { return "Your plot is being built on." }
        if letting != nil { return "Your plot is let." }
        if listed { return "Your plot is for sale." }
        return "Your plot is empty."
    }

    private func sentence(_ plot: BuildPlotRead, letting: PlotLetRead?, listed: Bool, spot: (key: CityKey, placeID: String)?) -> String {
        if let letting { return "Let as \(letting.use.buildTitle.lowercased()). It earns \(store.buildMoney(letting.monthlyRent)) a month." }
        if plot.projectID != nil { return "It earns nothing until the building is ready." }
        let tax: Int? = spot.flatMap { (s: (key: CityKey, placeID: String)) -> Int? in store.cityMapSummary(s.key)?.read?.place(s.placeID)?.monthlyLandTax }
        guard let tax, tax > 0 else { return "It earns nothing yet." }
        return "It earns nothing yet. Land tax is \(store.buildMoney(Double(tax))) a month."
    }

    private func facts(_ plot: BuildPlotRead) -> some View {
        let same: Bool = Int(plot.value.rounded()) == Int(plot.paid.rounded())
        let worth: String = same ? "worth today, same as you paid" : "worth today, you paid \(store.buildMoney(plot.paid))"
        let walkers: Int? = store.engine?.cityPlace(of: ref)?.footfall
        return VStack(spacing: 0) {
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: MB.Space.l) { figures(plot, worth: worth, walkers: walkers) }
                VStack(alignment: .leading, spacing: MB.Space.s) { figures(plot, worth: worth, walkers: walkers) }
            }
            .padding(.vertical, MB.Space.m)
            Rectangle().fill(MB.hair).frame(height: MB.Stroke.hair)
        }
    }

    @ViewBuilder private func figures(_ plot: BuildPlotRead, worth: String, walkers: Int?) -> some View {
        figure(BuildText.size(plot.sizeM2), "land, \(plot.district)")
        figure(store.buildMoney(plot.value), worth)
        if let walkers { figure(walkers.formatted(), "people walk past a day") }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).mbFace(18, 800, MB.ink, .figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbFace(12, 500, MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
                action(.document, "Protect it", "Insurance, alarm, locks and cameras", "plot-protect", off: false) {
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
