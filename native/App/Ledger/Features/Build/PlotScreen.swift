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
            FrozenNotice(asset: plot.ref)
            ContractRowsCard(source: .asset(plot.ref))
            if let projectID = plot.projectID {
                Button("Open the build") { store.push(.buildProject(projectID)) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("plot-open-project")
            } else {
                Text("Nothing stands here yet. Pick what to build, how big, and whether you run the work or hire a contractor.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Build on this plot") { starting = true }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .disabled(store.engine?.frozenReason(plot.ref) != nil)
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

    var body: some View {
        let engine: GameEngine? = store.engine
        let ref: AssetRef = AssetRef(kind: .plot, id: plotID)
        let kinds: [BuildKindRead] = engine?.buildKinds(forPlot: ref) ?? []
        let chosen: BuildingKind = kind ?? engine?.buildPlot(plotID)?.intendedKind ?? .house
        let info: BuildKindRead? = kinds.first { (k: BuildKindRead) -> Bool in k.kind == chosen }
        let lowest: Int = info?.floorsMin ?? 1
        let highest: Int = max(info?.floorsMax ?? 1, lowest)
        let floorCount: Int = min(max(Int(floors.rounded()), lowest), highest)
        let why: String? = engine.flatMap { (e: GameEngine) -> String? in ContractWords.worksRefusal(e, plot: ref, kind: chosen, floors: floorCount, luxury: luxury) }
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
        }
        .mbSheetFooter {
            VStack(spacing: MB.Space.s) {
                if let why {
                    Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.center)
                }
                Button("Continue") {
                    popupClose?()
                    store.push(.contractDeal(.construction(plot: plotID, kind: chosen, floors: floorCount, luxury: luxury)))
                }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(why != nil)
                .accessibilityIdentifier("build-continue")
            }
        }
    }
}
