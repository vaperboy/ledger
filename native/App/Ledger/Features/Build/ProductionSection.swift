import Countries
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
                if let flow = store.memo("flow.\(line.id)", { (e: GameEngine) -> ProductionFlow? in e.productionFlow(line: line.id) }) ?? nil {
                    FactoryFlow(flow: flow, worth: store.compact(flow.outputPerWeek * flow.marketPrice))
                }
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

struct CompanyProductionCard: View {
    let companyID: Int
    @Environment(GameStore.self) private var store
    @State private var starting: ProductionSiteSheet?

    var body: some View {
        let sites: [BuildBuildingRead] = store.memo("production.\(companyID)") { $0.productionSites(companyID: companyID) } ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ForEach(sites) { (site: BuildBuildingRead) in
                ProductionSection(building: site, open: { (_: BuildingSheet) in starting = ProductionSiteSheet(id: site.id) })
            }
        }
        .mbSheet(item: $starting, title: { (_: ProductionSiteSheet) -> String in "Start a production line" }, detent: .page) { (s: ProductionSiteSheet) in
            RecipeSheet(buildingID: s.id)
        }
    }
}

struct ProductionSiteSheet: Identifiable {
    let id: Int
}

private struct FactoryFlow: View {
    var flow: ProductionFlow
    var worth: String

    private func title(_ kind: ProductionStep.Kind) -> String {
        switch kind {
        case .inputs: return flow.inputNames.first ?? "Inputs"
        case .workers: return "Workers"
        case .machines: return "Machines"
        case .storage: return "Storage"
        }
    }

    private func figure(_ step: ProductionStep) -> String {
        switch step.kind {
        case .inputs: return step.have.buildQuantity
        case .workers: return "\(Int(saturating: step.have))/\(Int(saturating: step.need))"
        case .machines: return "\(Int(saturating: step.have))"
        case .storage: return Figures.percent(step.need > 0 ? min(1, max(0, 1 - step.have / step.need)) : 0, decimals: 0) + " full"
        }
    }

    private var headline: String {
        switch flow.slowest {
        case .inputs?: return "\(title(.inputs)) holds everything back"
        case .workers?: return "Workers hold everything back"
        case .machines?: return "The machine holds everything back"
        case .storage?: return "Storage holds everything back"
        case nil: return "Nothing to make yet"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(headline).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: MB.Space.xxs) {
                ForEach(flow.steps) { (step: ProductionStep) in
                    node(figure(step), title(step.kind), slow: step.kind == flow.slowest)
                    MBIconView(.arrowRight, size: MB.Icon.s, color: MB.inkFaint).padding(.top, MB.Space.xs)
                }
                node(flow.outputPerWeek.buildQuantity, flow.outputName, slow: false)
            }
            Text("\(flow.outputPerWeek.buildQuantity) \(flow.outputUnit.title) a week, worth \(worth) at today's price \u{00B7} \(flow.outputStock.buildQuantity) in stock")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let weeks = flow.inputWeeks {
                Text("\(title(.inputs)) lasts \(Figures.counted(Int(saturating: weeks.rounded(.down)), "week", "weeks"))")
                    .mbText(.caption, color: weeks < 1 ? MB.caution : MB.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("factory-flow")
    }

    private func node(_ figure: String, _ label: String, slow: Bool) -> some View {
        VStack(spacing: MB.Space.xxs) {
            Text(figure).mbText(.rowFigure, color: slow ? MB.caution : MB.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).mbText(.micro, color: slow ? MB.caution : MB.inkSoft).lineLimit(1).minimumScaleFactor(0.7)
            Capsule().fill(slow ? MB.caution : MB.hair).frame(height: 3)
        }
        .frame(maxWidth: .infinity)
        .accessibilityValue(slow ? "Slowest step" : "")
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
                    subtitle: subtitle(r),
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

    private func subtitle(_ r: RecipeRead) -> String {
        let source: String = r.inputNames.isEmpty ? "Grown here" : "From " + r.inputNames.joined(separator: ", ")
        let needs: String = " \u{00B7} \(r.machine.title.lowercased()), \(r.workers) workers"
        return source + needs + quoteText(r.quote)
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

struct CompanyGoodSalesSection: View {
    let companyID: Int
    @Environment(GameStore.self) private var store

    var body: some View {
        let goods: [CompanyGoodSales] = store.engine?.companyGoodSales(companyID: companyID) ?? []
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if goods.isEmpty {
                BuildNote(text: "No production line yet, so there is nothing to sell.")
            }
            ForEach(goods) { (item: CompanyGoodSales) in
                card(item)
            }
            Button("Open Marketplace") { MBHaptics.play(.tick); store.openApp(.marketplace) }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("company-goods-marketplace")
        }
    }

    private func card(_ item: CompanyGoodSales) -> some View {
        BuildSection(title: item.row.name) {
            MaterialRow(row: item.row)
            BuildLine(label: "Average price", value: store.unitPrice(item.average))
            BuildLine(label: "Sold this week", value: soldText(item))
            BuildLine(label: "In stock", value: "\(item.stock.buildQuantity) \(item.row.unit.title)", ruled: false)
            HStack(spacing: MB.Space.m) {
                Text("Sell automatically").mbFace(15, 700)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { item.autoSells }, set: { (on: Bool) in setAutoSell(item.row.good, on) }), label: "Sell automatically")
                    .accessibilityIdentifier("company-goods-auto-sell-" + item.row.good.rawValue)
            }
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Lowest price").mbFace(15, 700)
                    BuildNote(text: item.lowestPrice > 0 ? "Not sold below \(store.unitPrice(item.lowestPrice))." : "Sold at any price.")
                }
                Spacer(minLength: MB.Space.s)
                MBStepper(value: Binding(get: { item.lowestPrice / homeRate }, set: { (v: Double) in setLowest(item.row.good, v * homeRate) }),
                          range: 0...max(item.lowestPrice, item.average * 3) / homeRate, step: item.priceStep / homeRate, decimals: 2, label: "Lowest price to sell at")
                    .accessibilityIdentifier("company-goods-lowest-" + item.row.good.rawValue)
            }
        }
    }

    private var homeRate: Double { max(0.000001, store.engine?.homeCurrency.rate ?? 1) }

    private func soldText(_ item: CompanyGoodSales) -> String {
        if item.soldUnits <= 0 { return "Nothing yet" }
        return "\(item.soldUnits.buildQuantity) for \(store.compact(item.soldRevenue))"
    }

    private func setAutoSell(_ good: GoodID, _ on: Bool) {
        if store.act({ (e: inout GameEngine) -> Bool in
            e.setAutoSell(good, on: on)
            return true
        }) == true {
            MBHaptics.play(.select)
        }
    }

    private func setLowest(_ good: GoodID, _ price: Double) {
        _ = store.act({ (e: inout GameEngine) -> Bool in
            e.setAutoSellFloor(good, price: price)
            return true
        })
    }
}
