import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct PlotScreen: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @State private var starting = false

    var body: some View {
        let plot: BuildPlotRead? = store.engine?.buildPlot(plotID)
        MBScroll {
            if let plot {
                content(plot)
            } else {
                MBEmptyState.nothingYet(title: "This plot is no longer in your list. It may have been built on.")
            }
        }
        .mbScreen(title: plot.map { "Plot in \($0.district)" } ?? "Plot", subtitle: plot?.cityName ?? "")
        .mbSheet(isPresented: $starting, title: "Start a build", detent: .full) { StartBuildSheet(plotID: plotID) }
    }

    private func content(_ plot: BuildPlotRead) -> some View {
        VStack(spacing: MB.Space.l) {
            BuildSection(title: "The land") {
                BuildFigureLine(label: "Size", value: "\(Int(saturating: plot.sizeM2.rounded())) m\u{00B2}")
                BuildFigureLine(label: "Bought for", value: store.compact(plot.paid))
                BuildFigureLine(label: "Worth now", value: store.compact(plot.value), tint: plot.value >= plot.paid ? MB.gain : MB.loss)
                BuildFigureLine(label: "Meant for", value: plot.intendedKind.title.lowercased())
            }
            if let projectID = plot.projectID {
                Button("Open the build") { store.push(.buildProject(projectID)) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("plot-open-project")
            } else {
                Text("Nothing stands here yet. Pick what to build, how big, and whether you manage the work or hire a project manager.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Build on this plot") { starting = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("plot-build")
            }
        }
    }
}

struct StartBuildSheet: View {
    let plotID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var kind: BuildingKind?
    @State private var floors = 1.0
    @State private var luxury = 1
    @State private var mode: ConstructionMode = .selfManaged

    var body: some View {
        let engine: GameEngine? = store.engine
        let ref: AssetRef = AssetRef(kind: .plot, id: plotID)
        let kinds: [BuildKindRead] = engine?.buildKinds(forPlot: ref) ?? []
        let chosen: BuildingKind = kind ?? engine?.buildPlot(plotID)?.intendedKind ?? .house
        let info: BuildKindRead? = kinds.first { (k: BuildKindRead) -> Bool in k.kind == chosen }
        let lowest: Int = info?.floorsMin ?? 1
        let highest: Int = max(info?.floorsMax ?? 1, lowest)
        let floorCount: Int = min(max(Int(floors.rounded()), lowest), highest)
        let quote: BuildQuote? = engine?.buildQuote(plot: ref, kind: chosen, floors: floorCount, luxury: luxury, mode: mode)
        let why: BuildRefusal? = engine?.startBuildRefusal(plot: ref, kind: chosen, floors: floorCount, luxury: luxury, mode: mode)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Building").mbText(.overline, color: MB.inkFaint)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(kinds) { (k: BuildKindRead) in
                        MBChip(title: k.kind.title, icon: k.kind.icon, isSelected: k.kind == chosen) { kind = k.kind }
                            .opacity(k.fitsPlot && k.allowedOnPlot ? 1 : 0.5)
                    }
                }
            }
            if highest > lowest {
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Floors").mbText(.name)
                        Text("\(lowest) to \(highest) allowed").mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer()
                    MBStepper(value: $floors, range: Double(lowest)...Double(highest), label: "Floors")
                }
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Finish").mbText(.overline, color: MB.inkFaint)
                MBSegmented(selection: $luxury, items: [1, 2, 3], title: { (l: Int) -> String in l == 1 ? "Basic" : (l == 2 ? "Comfort" : "Luxury") },
                            style: .range, label: "Finish", identifier: { (l: Int) -> String in "build-luxury-\(l)" })
                Text("A higher finish costs more and takes longer, and earns more rent and value.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Who runs the work").mbText(.overline, color: MB.inkFaint)
                MBSegmented(selection: $mode, items: [ConstructionMode.selfManaged, ConstructionMode.projectManager],
                            title: { (m: ConstructionMode) -> String in m == .selfManaged ? "I run it" : "Project manager" },
                            style: .range, label: "Who runs the work", identifier: { (m: ConstructionMode) -> String in "build-mode-\(m.rawValue)" })
            }
            if let quote { quoteCard(quote) }
        }
        .mbSheetFooter {
            BuildHoldFooter(title: "Start \u{00B7} \(store.compact(quote?.upfront ?? 0))", doneTitle: "Started", whyNot: why?.message) {
                start(chosen, floorCount)
            }
        }
    }

    private func quoteCard(_ quote: BuildQuote) -> some View {
        let feePercent: Int = quote.buildCost > 0 ? Int(saturating: (quote.managerFee / quote.buildCost * 100).rounded()) : 0
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            BuildFigureLine(label: "Materials", value: store.compact(quote.materialCost))
            BuildFigureLine(label: "Builders", value: store.compact(quote.crewCost))
            if quote.permitFee > 0 { BuildFigureLine(label: "Permit", value: store.compact(quote.permitFee)) }
            if mode == .projectManager {
                BuildFigureLine(label: "Project manager fee (\(Figures.percentPoints(Double(feePercent), decimals: 0)))", value: store.compact(quote.managerFee), tint: MB.caution)
            }
            BuildFigureLine(label: "Paid now", value: store.compact(quote.upfront), tint: MB.inkBright)
            BuildFigureLine(label: "Time", value: quote.permitWeeks > 0 ? "\(quote.permitWeeks) weeks permit, \(quote.weeks) weeks building" : "\(quote.weeks) weeks")
            Text(mode == .projectManager
                 ? "The manager buys all materials and brings the crew. The fee of \(Figures.percentPoints(Double(feePercent), decimals: 0)) of the build cost is paid at the start, and the crew and materials are paid as the work goes on."
                 : "You buy the materials and hire \(quote.crewNeeded) builders. Missing materials or builders slow the work down. Materials and crew are paid as you go.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("build-quote")
    }

    private func start(_ chosen: BuildingKind, _ floorCount: Int) {
        let ref: AssetRef = AssetRef(kind: .plot, id: plotID)
        let chosenLuxury: Int = luxury
        let chosenMode: ConstructionMode = mode
        store.buildAction("The build has started.", { (e: inout GameEngine) -> Result<Int, BuildRefusal> in
            e.startBuild(plot: ref, kind: chosen, floors: floorCount, luxury: chosenLuxury, mode: chosenMode)
        }, then: { (projectID: Int) in
            popupClose?()
            store.replaceTop(with: .buildProject(projectID))
        })
    }
}
