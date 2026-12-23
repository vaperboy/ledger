import SwiftUI
import GameCore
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

    static func make(_ e: GameEngine, plot: AssetRef) -> PlotPayments {
        var s = PlotPayments()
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

    private var ref: AssetRef { AssetRef(kind: .plot, id: plotID) }

    var body: some View {
        let plot: BuildPlotRead? = store.engine?.buildPlot(plotID)
        MBScroll {
            if let plot {
                content(plot)
            } else {
                BuildHeader(title: "Plot")
                MBEmptyState.nothingYet(title: "This plot is no longer in your list. It may have been built on.")
            }
        }
        .buildPage()
        .mbSheet(isPresented: $selling, title: "Sell the plot", detent: .full) {
            TradeListingEditor(target: .property(ref), listed: {}).environment(store)
        }
    }

    @ViewBuilder private func content(_ plot: BuildPlotRead) -> some View {
        let letting: PlotLetRead? = store.engine?.plotLetting(ref)
        PlotSurvey(tenant: letting?.use.tenant ?? .bare, ground: plot.ground, headline: BuildText.size(plot.sizeM2), caption: "Yours")
            .padding(.horizontal, -MB.Space.page)
            .overlay(alignment: .topLeading) { BuildFloatingBack() }
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text("Your plot in \(plot.district)").mbFace(26, 800, MB.ink, .title).accessibilityAddTraits(.isHeader)
            BuildNote(text: "Worth \(store.buildMoney(plot.value)) today, bought for \(store.buildMoney(plot.paid))")
            if let letting {
                Text("Let as \(letting.use.buildTitle.lowercased()), +\(store.buildMoney(letting.monthlyRent)) a month").mbFace(15, 700, MB.gain)
            }
        }
        payments
        FrozenNotice(asset: plot.ref)
        if let projectID = plot.projectID {
            Button("Open the build") { store.push(.buildProject(projectID)) }
                .buttonStyle(BuildButtonStyle())
                .accessibilityIdentifier("plot-open-project")
        } else {
            ways(plot, letting: letting)
        }
    }

    @ViewBuilder private var payments: some View {
        let target: AssetRef = ref
        let s: PlotPayments = store.summary("build.plotPayments.\(plotID)") { (e: GameEngine) -> PlotPayments in PlotPayments.make(e, plot: target) } ?? PlotPayments()
        if let id = s.contractID {
            Button {
                MBHaptics.play(.tick)
                store.push(.contract(id))
            } label: {
                VStack(spacing: MB.Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                        Text("\(Figures.percent(s.share, decimals: 0)) paid, \(s.daysLeft) days left").mbFace(14, 600)
                        Spacer(minLength: MB.Space.s)
                        Text("\(store.buildMoney(s.daily)) a day").mbFace(14, 700).lineLimit(1).minimumScaleFactor(0.6)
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

    private func ways(_ plot: BuildPlotRead, letting: PlotLetRead?) -> some View {
        let frozen: Bool = store.engine?.frozenReason(plot.ref) != nil
        let best: PlotUseRead? = store.engine?.plotUses(ref).first { $0.blocked == nil }
        let rent: String = letting.map { (l: PlotLetRead) -> String in store.compact(l.monthlyRent) + "/mo" }
            ?? best.map { (u: PlotUseRead) -> String in store.compact(u.fairRent) + "/mo" } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("What will you do with it?").mbFace(16, 700).accessibilityAddTraits(.isHeader)
            BuildWayRow(icon: .wrench, title: "Build on it", detail: letting == nil ? plot.intendedKind.title : "End the letting first", value: "Design", main: true, identifier: "plot-build") {
                store.push(.designBuilding(plotID))
            }
            .disabled(frozen || letting != nil)
            BuildWayRow(icon: .exchange, title: letting == nil ? "Rent it out" : "See the letting", detail: "As parking, storage or grazing", value: rent, identifier: "plot-rent") {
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
