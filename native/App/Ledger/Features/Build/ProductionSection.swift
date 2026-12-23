import SwiftUI
import GameCore
import Property
import Production
import Simulation

struct ProductionSection: View {
    var building: BuildBuildingRead
    var open: (BuildingSheet) -> Void
    @Environment(GameStore.self) private var store

    private var hasBusiness: Bool {
        if case .business = building.usage { return true }
        return false
    }

    var body: some View {
        BuildSection(title: "Production") {
            if building.lines.isEmpty {
                Text("No production line yet. A line turns inputs into goods using a machine and workers.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(building.lines) { (line: BuildLineRead) in
                Button {
                    MBHaptics.play(.tick)
                    store.push(.factory(line.id))
                } label: {
                    HStack(spacing: MB.Space.m) {
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(line.outputName).mbText(.name, color: MB.ink)
                            Text(line.limit.title).mbText(.caption, color: line.limit.isStuck ? MB.caution : MB.inkSoft)
                        }
                        Spacer(minLength: MB.Space.s)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(line.lastBatches) batches").mbText(.rowFigure, color: MB.inkBright)
                            Text("\(line.machinesWorking) \(line.machine.title.lowercased()), \(line.workersAssigned)/\(line.workersNeeded) workers").mbText(.micro, color: MB.inkSoft)
                        }
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.inkFaint)
                    }
                    .frame(minHeight: MB.Space.row)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MBPressStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("building-line-\(line.id)")
            }
            if !hasBusiness {
                Text(BuildRefusal.needsBusiness.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not")
            }
            Button("Start a production line") { open(.recipe) }
                .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                .disabled(!hasBusiness)
                .accessibilityIdentifier("building-start-line")
        }
    }
}

struct RecipeSheet: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var chosen: String?

    var body: some View {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        let recipes: [RecipeRead] = store.engine?.productionRecipes(building: ref) ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Pick what the line makes. Each step needs its own machine and workers. Output goes into this building's stock.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(recipes) { (r: RecipeRead) in
                MBChoiceRow(
                    title: r.outputName,
                    subtitle: (r.inputNames.isEmpty ? "Grown here" : "From " + r.inputNames.joined(separator: ", ")) + " \u{00B7} \(r.machine.title.lowercased()), \(r.workers) workers" + quoteText(r.quote),
                    trailing: store.compact(r.machinePrice), selected: r.id == chosen
                ) { chosen = r.id }
                .accessibilityIdentifier("recipe-\(r.id)")
            }
        }
        .mbSheetFooter {
            Button("Start this line") { start() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .disabled(chosen == nil)
                .accessibilityIdentifier("recipe-start")
        }
    }

    private func quoteText(_ quote: ProductionQuoteRead) -> String {
        var parts = [(quote.losesMoney ? "loses " : "earns ") + store.compact(abs(quote.weeklyProfit)) + " a week"]
        if quote.weeklyImportedInputs > 0 {
            parts.append((quote.losesMoneyOnImports ? "loses " : "earns ") + store.compact(abs(quote.weeklyProfitOnImports)) + " with imported inputs")
        }
        if quote.makesMoreThanTheCountryBuys { parts.append("more than the country buys") }
        return " \u{00B7} " + parts.joined(separator: " \u{00B7} ")
    }

    private func start() {
        guard let recipeID = chosen else { return }
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("The production line is set up. Add a machine and workers.", { (e: inout GameEngine) -> Result<Int, BuildRefusal> in
            e.startProductionLine(building: ref, recipeID: recipeID)
        }, then: { (_: Int) in popupClose?() })
    }
}
