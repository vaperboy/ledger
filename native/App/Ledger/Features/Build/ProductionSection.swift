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
                    open(.line(line.id))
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

struct LineSheet: View {
    let buildingID: Int
    let lineID: Int
    @Environment(GameStore.self) private var store

    var body: some View {
        let engine: GameEngine? = store.engine
        let line: BuildLineRead? = engine?.buildBuilding(buildingID)?.lines.first { (l: BuildLineRead) -> Bool in l.id == lineID }
        let workers: [ProductionWorkerRead] = engine?.productionWorkers(line: lineID) ?? []
        if let line {
            let cash: Double = engine?.state.cash ?? 0
            VStack(alignment: .leading, spacing: MB.Space.l) {
                BuildSection(title: line.outputName) {
                    BuildFigureLine(label: "Made from", value: line.inputNames.isEmpty ? "Grown here" : line.inputNames.joined(separator: ", "))
                    BuildFigureLine(label: "Last week", value: "\(line.lastBatches) batches")
                    BuildFigureLine(label: "Status", value: line.limit.title, tint: line.limit.isStuck ? MB.caution : MB.gain)
                }
                BuildSection(title: "Machines") {
                    BuildFigureLine(label: line.machine.title, value: "\(line.machinesWorking) working of \(line.machinesTotal)")
                    Text("A machine runs 80 hours a week and wears out after about 1,500 batches.").mbText(.micro, color: MB.inkFaint)
                    MBConfirmButton(title: "Buy a \(line.machine.title.lowercased()) \u{00B7} \(store.compact(line.machinePrice))", doneTitle: "Bought") { buyMachine(line) }
                        .disabled(cash < line.machinePrice)
                    if cash < line.machinePrice { Text(BuildRefusal.notEnoughCash.message).mbText(.caption, color: MB.caution).accessibilityIdentifier("build-why-not") }
                }
                BuildSection(title: "Workers \u{00B7} \(line.workersAssigned) of \(line.workersNeeded)") {
                    if workers.isEmpty { Text("The business has no staff. Hire workers on the business page, then assign them here.").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
                    ForEach(workers) { (w: ProductionWorkerRead) in
                        let here: Bool = w.lineID == lineID
                        HStack {
                            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                                Text(w.name).mbText(.name)
                                Text(here ? "On this line" : (w.lineID == nil ? "Free" : "On another line")).mbText(.caption, color: MB.inkSoft)
                            }
                            Spacer()
                            MBSwitch(isOn: Binding(get: { here }, set: { (on: Bool) in assign(w.id, on) }), label: "Assign \(w.name)")
                        }
                        .accessibilityIdentifier("line-worker-\(w.id)")
                    }
                }
            }
        } else {
            MBEmptyState.nothingYet(title: "This line is gone.")
        }
    }

    private func buyMachine(_ line: BuildLineRead) {
        let kind: ProductionMachineKind = line.machine
        let id: Int = lineID
        store.buildAction("Machine bought.", { (e: inout GameEngine) -> Result<[AssetRef], BuildRefusal> in
            e.buyProductionMachine(line: id, kind: kind)
        })
    }

    private func assign(_ personID: Int, _ on: Bool) {
        let id: Int = lineID
        store.buildAction(on ? "Worker assigned." : "Worker released.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignProductionWorker(line: id, personID: personID, assigned: on)
        })
    }
}
