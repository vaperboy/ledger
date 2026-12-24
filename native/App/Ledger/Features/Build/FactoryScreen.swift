import Countries
import SwiftUI
import GameCore
import Property
import Production
import Simulation

private enum FactorySheet: String, Identifiable {
    case list, line

    var id: String { rawValue }
    var title: String { self == .list ? "Put it up for sale" : "Start a production line" }
}

struct FactoryScreen: View {
    let lineID: Int
    @Environment(GameStore.self) private var store
    @State private var sheet: FactorySheet?

    var body: some View {
        let factory: FactoryLineRead? = store.engine?.factoryLine(lineID)
        let building: BuildBuildingRead? = factory.flatMap { store.engine?.buildBuilding($0.buildingID) }
        VStack(spacing: 0) {
            BuildHeader(title: building.map { "\($0.kind.title) in \($0.district)" } ?? "Factory")
            MBScroll {
                if let factory {
                    statusCard(factory)
                    stockCard(factory)
                    salesCard(factory)
                    machineCard(factory.line)
                    workersCard(factory.line)
                    Button("Production plan") { store.push(.productionPlan(factory.line.recipeID)) }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("factory-plan")
                    Button("Add a second line") { sheet = .line }
                        .buttonStyle(BuildButtonStyle(kind: .outline))
                        .accessibilityIdentifier("factory-add-line")
                } else {
                    MBEmptyState.nothingYet(title: "This line is gone.")
                }
            }
        }
        .buildPage(print: true)
        .mbSheet(item: $sheet, title: { (s: FactorySheet) -> String in s.title }, detent: .full) { (s: FactorySheet) in
            if let factory {
                switch s {
                case .list: TradeListingEditor(target: .good(factory.good.rawValue + "." + factory.countryCode), listed: {}).environment(store)
                case .line: RecipeSheet(buildingID: factory.buildingID)
                }
            }
        }
    }

    private func statusCard(_ factory: FactoryLineRead) -> some View {
        BuildSection(title: factory.line.outputName) {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(factory.line.limit.title).mbFace(15, 600, factory.line.limit.isStuck ? MB.caution : MB.gain).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(factory.weeklyOutput.buildQuantity) a week").mbFace(22, 800, MB.ink, .figure)
                    Text(factory.unit.title).mbFace(13, 500, MB.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)
            MBHairline()
            MBFigureGrid(items: figures(factory))
            BuildLine(label: "Last week", value: "\(factory.line.lastBatches) batches", ruled: false)
            ForEach(factory.inputs) { (input: FactoryInputRead) in
                if let weeks = input.weeksLeft {
                    BuildNote(text: "\(input.name) lasts \(Int(saturating: weeks.rounded(.down))) weeks.", color: weeks < 1 ? MB.caution : MB.inkSoft)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("factory-status")
    }

    private func figures(_ factory: FactoryLineRead) -> [MBFigureItem] {
        var items: [MBFigureItem] = factory.inputs.map { (input: FactoryInputRead) -> MBFigureItem in
            MBFigureItem(label: "\(input.name) in stock", value: "\(input.stock.buildQuantity) \(input.unit.title)")
        }
        items.append(MBFigureItem(label: "Workers", value: "\(factory.line.workersAssigned) of \(factory.line.workersNeeded)"))
        if let condition = factory.machineCondition {
            items.append(MBFigureItem(label: "Condition", value: Figures.percent(condition, decimals: 0)))
        }
        return items
    }

    private func stockCard(_ factory: FactoryLineRead) -> some View {
        BuildSection(title: "Stock") {
            Text("\(factory.stock.buildQuantity) \(factory.unit.title) of \(factory.line.outputName.lowercased()) in stock").mbFace(17, 700)
            BuildLine(label: "Worth today", value: store.compact(factory.stockValue))
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Sell automatically").mbFace(15, 700)
                    BuildNote(text: factory.autoSells ? "At the market price, \(store.unitPrice(factory.price)) today. Selling a lot lowers it." : "Off. It stays in stock until you sell it.")
                }
                MBSwitch(isOn: Binding(get: { factory.autoSells }, set: { (on: Bool) in setAutoSell(factory.good, on) }), label: "Sell automatically")
                    .accessibilityIdentifier("factory-auto-sell")
            }
            SellWhereChoice(good: factory.good, country: nil)
            Button("List at my price") { sheet = .list }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(factory.sellable < 1)
                .accessibilityIdentifier("factory-list")
        }
    }

    private func salesCard(_ factory: FactoryLineRead) -> some View {
        BuildSection(title: "Sold this week") {
            if factory.soldAutomatically.units <= 0 && factory.soldByHand.units <= 0 {
                BuildNote(text: "Nothing sold yet this week.")
            }
            if factory.soldByHand.units > 0 { BuildLine(label: "You sold", value: "\(factory.soldByHand.units.buildQuantity) for \(store.compact(factory.soldByHand.revenue))") }
            if factory.soldAutomatically.units > 0 { BuildLine(label: "Market, automatic", value: "\(factory.soldAutomatically.units.buildQuantity) for \(store.compact(factory.soldAutomatically.revenue))") }
            BuildLine(label: "Profit on sales", value: store.compact(factory.weekProfit), tint: factory.weekProfit >= 0 ? MB.gain : MB.caution, ruled: false)
        }
    }

    private func machineCard(_ line: BuildLineRead) -> some View {
        let cash: Double = store.engine?.state.cash ?? 0
        return BuildSection(title: "Machines") {
            BuildLine(label: line.machine.title, value: "\(line.machinesWorking) working of \(line.machinesTotal)", ruled: false)
            MBConfirmButton(title: "Buy a \(line.machine.title.lowercased()) \u{00B7} \(store.compact(line.machinePrice))", doneTitle: "Bought") { buyMachine(line) }
                .disabled(cash < line.machinePrice)
            if cash < line.machinePrice { BuildNote(text: BuildRefusal.notEnoughCash.message, color: MB.caution).accessibilityIdentifier("build-why-not") }
        }
    }

    private func workersCard(_ line: BuildLineRead) -> some View {
        let workers: [ProductionWorkerRead] = store.engine?.productionWorkers(line: line.id) ?? []
        return BuildSection(title: "Workers \u{00B7} \(line.workersAssigned) of \(line.workersNeeded)") {
            if workers.isEmpty { BuildNote(text: "The business has no staff. Hire workers on the business page, then assign them here.") }
            ForEach(workers) { (w: ProductionWorkerRead) in
                let here: Bool = w.lineID == lineID
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(w.name).mbFace(15, 700)
                        Text(here ? "On this line" : (w.lineID == nil ? "Free" : "On another line")).mbFace(13, 500, MB.inkSoft)
                    }
                    Spacer()
                    MBSwitch(isOn: Binding(get: { here }, set: { (on: Bool) in assign(w.id, on) }), label: "Assign \(w.name)")
                }
                .frame(minHeight: MB.Space.touch)
                .accessibilityIdentifier("line-worker-\(w.id)")
            }
        }
    }

    private func setAutoSell(_ good: GoodID, _ on: Bool) {
        if store.act({ (e: inout GameEngine) -> Bool in
            e.setAutoSell(good, on: on)
            return true
        }) == true {
            MBHaptics.play(.select)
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
