import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct BuildRootSummary: ScreenSummary {
    var overview: BuildOverview

    static func make(_ e: GameEngine) -> BuildRootSummary {
        BuildRootSummary(overview: e.buildOverview())
    }
}

struct BuildTabView: View {
    let tab: AppTab
    @Environment(GameStore.self) private var store

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: tab) }, set: { store.setPath($0, for: tab) })) {
            BuildRootScreen()
                .id(store.rootToken(tab))
                .toolbar(.hidden, for: .navigationBar)
                .mbTabLive()
                .companyRouteDestinations()
        }
        .accessibilityIdentifier("build-tab")
    }
}

enum BuildRootSheet: String, Identifiable {
    case buyPlot, crew

    var id: String { rawValue }
    var title: String { self == .buyPlot ? "Buy a plot" : "Builder crew" }
}

struct BuildRootScreen: View {
    @Environment(GameStore.self) private var store
    @State private var sheet: BuildRootSheet?

    var body: some View {
        let summary: BuildRootSummary? = store.summary("build.root", BuildRootSummary.make)
        MBScroll {
            if let overview = summary?.overview {
                if overview.isEmpty {
                    BuildEmptyState(buy: { sheet = .buyPlot })
                } else {
                    BuildPortfolio(overview: overview, buy: { sheet = .buyPlot }, crew: { sheet = .crew })
                }
            }
        }
        .mbScreen(title: "Build", showsBack: false)
        .mbSheet(item: $sheet, title: { (s: BuildRootSheet) -> String in s.title }, detent: .full) { (s: BuildRootSheet) in
            if s == .buyPlot { BuyPlotSheet() } else { BuilderCrewSheet() }
        }
    }
}

struct BuildEmptyState: View {
    var buy: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.l) {
            MBEmptyState(drawing: .emptyYard, title: "You own no property yet.")
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("What is a plot?").mbText(.cardTitle)
                Text("A plot is land in a district of a city. Centre costs the most, the outskirts the least. Buy one, then build a house, a shop or a factory on it. Finished buildings can host your businesses or be rented out to the town.")
                    .mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Buy a plot", action: buy)
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .accessibilityIdentifier("build-buy-plot")
        }
        .frame(maxWidth: .infinity)
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("build-empty")
    }
}

struct BuildPortfolio: View {
    var overview: BuildOverview
    var buy: () -> Void
    var crew: () -> Void
    @Environment(GameStore.self) private var store

    private var openPlots: [BuildPlotRead] { overview.plots.filter { $0.projectID == nil } }
    private var production: [BuildBuildingRead] { overview.buildings.filter { $0.isProduction } }
    private var warehouses: [BuildBuildingRead] { overview.buildings.filter { $0.kind == .warehouse } }
    private var others: [BuildBuildingRead] { overview.buildings.filter { !$0.isProduction && $0.kind != .warehouse } }

    var body: some View {
        VStack(spacing: MB.Space.l) {
            HStack(spacing: MB.Space.s) {
                Button("Buy a plot", action: buy)
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("build-buy-plot")
                Button(overview.builders.isEmpty ? "Builder crew" : "Crew \u{00B7} \(overview.builders.count)", action: crew)
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("build-crew")
            }
            if !overview.projects.isEmpty {
                BuildSection(title: "Under construction") {
                    BuildPanel {
                        ForEach(Array(overview.projects.enumerated()), id: \.element.id) { (index: Int, project: BuildProjectRead) in
                            if index > 0 { BuildRowDivider() }
                            BuildProjectRow(project: project)
                        }
                    }
                }
            }
            buildingSection("Factories and farms", production)
            buildingSection("Warehouses", warehouses)
            buildingSection("Buildings", others)
            if !openPlots.isEmpty {
                BuildSection(title: "Plots") {
                    BuildPanel {
                        ForEach(Array(openPlots.enumerated()), id: \.element.id) { (index: Int, plot: BuildPlotRead) in
                            if index > 0 { BuildRowDivider() }
                            BuildPlotRow(plot: plot)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private func buildingSection(_ title: String, _ list: [BuildBuildingRead]) -> some View {
        if !list.isEmpty {
            BuildSection(title: title) {
                BuildPanel {
                    ForEach(Array(list.enumerated()), id: \.element.id) { (index: Int, building: BuildBuildingRead) in
                        if index > 0 { BuildRowDivider() }
                        BuildBuildingRow(building: building)
                    }
                }
            }
        }
    }
}

struct BuildPlotRow: View {
    var plot: BuildPlotRead
    @Environment(GameStore.self) private var store

    var body: some View {
        BuildPropertyRow(
            icon: .pin, title: "Plot in \(plot.district)", subtitle: "\(plot.cityName) \u{00B7} \(Int(saturating: plot.sizeM2.rounded())) m\u{00B2} \u{00B7} bought for \(plot.intendedKind.title.lowercased())",
            figure: store.compact(plot.value), note: "value", progress: nil, warning: false, identifier: "build-plot-\(plot.id)", route: .plot(plot.id)
        )
    }
}

struct BuildProjectRow: View {
    var project: BuildProjectRead

    var body: some View {
        BuildPropertyRow(
            icon: project.kind.icon, title: project.isUpgrade ? "\(project.kind.title) upgrade" : "New \(project.kind.title.lowercased())",
            subtitle: "\(project.statusText) \u{00B7} \(project.weeksText)", figure: "\(Figures.percent(project.progress, decimals: 0))", note: project.district,
            progress: project.progress, warning: project.wait != .none, identifier: "build-project-\(project.id)", route: .buildProject(project.id)
        )
    }
}

struct BuildBuildingRow: View {
    var building: BuildBuildingRead
    @Environment(GameStore.self) private var store

    private var subtitle: String {
        var parts: [String] = [building.usage.title, building.conditionText]
        if building.usage == .townTenants { parts.append("\(Figures.percent(building.occupancy, decimals: 0)) full") }
        if building.isProduction { parts.append(building.lines.isEmpty ? "no production line" : "\(building.lines.count) \(building.lines.count == 1 ? "line" : "lines")") }
        if building.insured { parts.append("insured") }
        return parts.joined(separator: " \u{00B7} ")
    }

    var body: some View {
        BuildPropertyRow(
            icon: building.kind.icon, title: "\(building.kind.title) in \(building.district)", subtitle: subtitle, figure: store.compact(building.value),
            note: building.monthlyRent > 0 ? "+\(store.compact(building.monthlyRent))/mo" : "value", progress: nil, warning: building.condition < 25,
            identifier: "build-building-\(building.id)", route: .building(building.id)
        )
    }
}

extension BuildBuildingRead {
    var conditionText: String {
        let percent: Int = Int(saturating: condition.rounded())
        switch condition {
        case 80...: return "good \(Figures.percentPoints(Double(percent), decimals: 0))"
        case 50..<80: return "fair \(Figures.percentPoints(Double(percent), decimals: 0))"
        case 25..<50: return "poor \(Figures.percentPoints(Double(percent), decimals: 0))"
        default: return "run down \(Figures.percentPoints(Double(percent), decimals: 0))"
        }
    }
}
