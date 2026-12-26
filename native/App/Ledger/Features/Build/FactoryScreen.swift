import Countries
import SwiftUI
import GameCore
import Property
import Production
import Simulation
import Businesses

private enum FactorySheet: String, Identifiable {
    case list, line

    var id: String { rawValue }
    var title: String { self == .list ? "Put it up for sale" : "Start a production line" }
}

private struct SupplyLine: Identifiable {
    let id: Int
}

struct FactoryScreen: View {
    let lineID: Int
    @Environment(GameStore.self) private var store
    @State private var sheet: FactorySheet?
    @State private var chosen: Int?
    @State private var offering: SupplyLine?

    var body: some View {
        let shownID: Int = chosen ?? lineID
        let factory: FactoryLineRead? = store.engine?.factoryLine(shownID) ?? store.engine?.factoryLine(lineID)
        let building: BuildBuildingRead? = factory.flatMap { store.engine?.buildBuilding($0.buildingID) ?? site(of: $0.buildingID) }
        let company: Company? = owner(building)
        let farm: Bool = building?.kind == .farm
        MBScroll {
            if let factory {
                page(factory, building: building, company: company, farm: farm)
            } else {
                MBEmptyState.nothingYet(title: "This line is gone.")
            }
        }
        .fullScreenCover(item: $offering) { (line: SupplyLine) in
            SupplyContractPage(lineID: line.id) { offering = nil }
                .environment(store)
        }
        .mbScreen(title: farm ? "Fields" : "Production", subtitle: company?.name ?? building?.district ?? "")
        .modifier(MakingColours(companyID: company?.id))
        .mbSheet(item: $sheet, title: { (s: FactorySheet) -> String in s.title }, detent: .page) { (s: FactorySheet) in
            if let factory {
                switch s {
                case .list: TradeListingEditor(target: .good(factory.good.rawValue + "." + factory.countryCode), listed: {}).environment(store)
                case .line: RecipeSheet(buildingID: factory.buildingID)
                }
            }
        }
    }

    private func site(of buildingID: Int) -> BuildBuildingRead? {
        guard let e = store.engine else { return nil }
        for co in e.state.liveCompanies where FarmFactory.handles(co.type) {
            if let found = e.productionSites(companyID: co.id).first(where: { (b: BuildBuildingRead) -> Bool in b.ref.id == buildingID }) { return found }
        }
        return nil
    }

    private func owner(_ building: BuildBuildingRead?) -> Company? {
        guard case .business(let id, _)? = building?.usage else { return nil }
        return store.engine?.state.company(id)
    }

    private func siblings(_ factory: FactoryLineRead, building: BuildBuildingRead?, company: Company?) -> [BuildLineRead] {
        if let company, FarmFactory.handles(company.type) {
            let all: [BuildLineRead] = (store.engine?.productionSites(companyID: company.id) ?? []).flatMap { (b: BuildBuildingRead) -> [BuildLineRead] in b.lines }
            if !all.isEmpty { return all }
        }
        return building?.lines ?? [factory.line]
    }

    @ViewBuilder private func page(_ factory: FactoryLineRead, building: BuildBuildingRead?, company: Company?, farm: Bool) -> some View {
        let lines: [BuildLineRead] = siblings(factory, building: building, company: company)
        let flow: ProductionFlow? = store.engine?.productionFlow(line: factory.line.id)
        let outlook: LineOutlook? = store.engine?.lineOutlook(line: factory.line.id)
        TradeHead(height: 250) {
            CompanyTradeScene(tradeID: farm ? FarmFactory.farmTradeID : FarmFactory.factoryTradeID, fallback: art(company: company, building: building, farm: farm), height: 250)
        }
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text(headline(factory, flow: flow, outlook: outlook))
                .mbText(.pageTitle, color: MB.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if farm {
                ForEach(lines) { (line: BuildLineRead) in field(line, shown: factory.line.id) }
            } else {
                ForEach(bars(factory, flow: flow)) { (bar: MakingBar) in meter(bar) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("factory-status")
        if farm {
            ahead(factory, company: company)
            farmButtons(factory)
            facts(factory, outlook: outlook)
        } else {
            makes(factory, lines: lines)
            facts(factory, outlook: outlook)
            factoryButtons(factory)
        }
        behind(factory, company: company, farm: farm)
    }

    private func behind(_ factory: FactoryLineRead, company: Company?, farm: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MBHairline()
            CityDisclosureRow(title: "Stock and sales", identifier: "factory-stock") { stock(factory) }
            if hasContracts(factory, company: company, farm: farm) {
                MBHairline()
                CityDisclosureRow(title: "Contracts", identifier: "factory-contracts") { contracts(factory, company: company, farm: farm) }
            }
            if let company, store.engine?.companyAreaPower(company.id) != nil {
                MBHairline()
                CityDisclosureRow(title: "Power", identifier: "factory-power-row") { power(company) }
            }
            MBHairline()
            CityDisclosureRow(title: farm ? "Machines and fields" : "Machines and lines", identifier: "factory-machines") {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    machines(factory)
                    if farm { resting(factory) }
                    lineActions(factory, farm: farm)
                }
            }
            MBHairline()
            CityDisclosureRow(title: "Workers \u{00B7} \(factory.line.workersAssigned) of \(factory.line.workersNeeded)", identifier: "factory-workers") { workers(factory.line) }
        }
    }

    private func stock(_ factory: FactoryLineRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            BuildLine(label: "Last week", value: "\(factory.line.lastBatches) batches", ruled: false)
            ForEach(factory.inputs) { (input: FactoryInputRead) in
                BuildLine(label: "\(input.name) in stock", value: "\(input.stock.buildQuantity) \(input.unit.title)", ruled: false)
                if let weeks = input.weeksLeft {
                    BuildNote(text: "\(input.name) lasts \(Int(saturating: weeks.rounded(.down))) weeks.", color: weeks < 1 ? MB.caution : MB.inkSoft)
                }
            }
            selling(factory)
            Button("List at my price") { sheet = .list }
                .buttonStyle(BuildButtonStyle())
                .disabled(factory.sellable < 1)
                .accessibilityIdentifier("factory-list")
        }
    }

    private func hasContracts(_ factory: FactoryLineRead, company: Company?, farm: Bool) -> Bool {
        if store.engine?.supplyContractOffer(line: factory.line.id) != nil { return true }
        if farm { return false }
        if store.engine?.forwardOffer(line: factory.line.id) != nil { return true }
        return company.map { (c: Company) -> Bool in store.engine?.forwardOrders(companyID: c.id).contains { $0.good == factory.good } ?? false } ?? false
    }

    private func contracts(_ factory: FactoryLineRead, company: Company?, farm: Bool) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if !farm {
                ahead(factory, company: company)
                forwardButton(factory)
            }
            if store.engine?.supplyContractOffer(line: factory.line.id) != nil {
                Button("Offer a contract") { offering = SupplyLine(id: factory.line.id) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("factory-offer-contract")
            }
        }
    }

    private func lineActions(_ factory: FactoryLineRead, farm: Bool) -> some View {
        VStack(spacing: MB.Space.s) {
            if !farm {
                Button("Production plan") { store.push(.productionPlan(factory.line.recipeID)) }
                    .buttonStyle(BuildButtonStyle(kind: .outline))
                    .accessibilityIdentifier("factory-plan")
            }
            Button("Add a second line") { sheet = .line }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .accessibilityIdentifier("factory-add-line")
        }
    }

    private func factoryButtons(_ factory: FactoryLineRead) -> some View {
        let line: BuildLineRead = factory.line
        let cash: Double = store.engine?.state.cash ?? 0
        let on: Bool = store.engine?.nightShift(line: line.id) ?? false
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            TradeButtons {
                Button(on ? "End the night shift" : "Add a night shift") { setNight(line.id, !on) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .large))
                    .accessibilityIdentifier("factory-night")
                MBConfirmButton(title: "Buy a \(line.machine.title.lowercased()) \u{00B7} \(store.compact(line.machinePrice))", doneTitle: "Bought") { buyMachine(line) }
                    .disabled(cash < line.machinePrice)
            }
            if cash < line.machinePrice { BuildNote(text: BuildRefusal.notEnoughCash.message, color: MB.caution).accessibilityIdentifier("build-why-not") }
        }
    }

    private func farmButtons(_ factory: FactoryLineRead) -> some View {
        TradeButtons {
            Button("Plan \(nextSeason)") { store.push(.productionPlan(factory.line.recipeID)) }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("factory-plan")
            forwardButton(factory)
        }
    }

    private var nextSeason: String {
        let now = ProductionSeason(week: store.engine?.state.week ?? 0)
        return ProductionSeason.allCases[(now.index + 1) % ProductionSeason.allCases.count].rawValue
    }

    @ViewBuilder private func forwardButton(_ factory: FactoryLineRead) -> some View {
        if store.engine?.forwardOffer(line: factory.line.id) != nil {
            MBConfirmButton(title: "Sell ahead", doneTitle: "Agreed") { sellAhead(factory.line.id) }
                .accessibilityIdentifier("forward-agree")
        }
    }

    private func art(company: Company?, building: BuildBuildingRead?, farm: Bool) -> MBArtKey {
        TradeArt.hero(tradeID: farm ? FarmFactory.farmTradeID : FarmFactory.factoryTradeID, premisesKind: "industrial",
                      squareMetres: building?.sizeM2 ?? 600, companyID: company?.id ?? 0)
    }

    private func facts(of factory: FactoryLineRead, flow: ProductionFlow?) -> MakingFacts {
        let input: FactoryInputRead? = factory.inputs.first
        let storage: ProductionStep? = flow?.steps.first { $0.kind == .storage }
        let demand: Bool = factory.line.limit == .demand
        return MakingFacts(demand: demand, slowest: demand ? nil : flow?.slowest, working: factory.line.machinesWorking,
                           workers: factory.line.workersAssigned, inputStock: input?.stock ?? 0, freeSpace: storage?.have ?? 1,
                           output: factory.line.outputName, input: input?.name ?? "Inputs", machine: factory.line.machine.title)
    }

    private func headline(_ factory: FactoryLineRead, flow: ProductionFlow?, outlook: LineOutlook?) -> String {
        if let outlook, outlook.seasonYield <= 0 { return MakingWords.resting(factory.line.outputName, outlook.season) }
        return MakingWords.headline(facts(of: factory, flow: flow), limit: factory.line.limit)
    }

    private func bars(_ factory: FactoryLineRead, flow: ProductionFlow?) -> [MakingBar] {
        guard let flow else { return [] }
        let now: MakingFacts = facts(of: factory, flow: flow)
        let input: FactoryInputRead? = factory.inputs.first
        return flow.steps.map { (step: ProductionStep) -> MakingBar in
            MakingWords.bar(kind: step.kind, batches: step.batches, have: step.have, need: step.need, flowBatches: flow.batches,
                            slowest: step.kind == now.slowest, input: now.input, inputUnit: input?.unit.title ?? "", inputWeeks: flow.inputWeeks,
                            machine: now.machine, output: "\(flow.outputPerWeek.buildQuantity) \(flow.outputUnit.title) a week")
        }
    }

    private func meter(_ bar: MakingBar) -> some View {
        let tint: Color = bar.tone == .full ? MB.loss : (bar.tone == .fine ? MB.gain : MB.brass)
        return MBMeterRow(title: bar.title, value: bar.value, fraction: bar.fraction, tint: tint)
            .accessibilityElement(children: .combine)
            .accessibilityValue(bar.tone == .full ? "Slowest step" : "")
    }

    private func field(_ line: BuildLineRead, shown: Int) -> some View {
        let flow: ProductionFlow? = store.engine?.productionFlow(line: line.id)
        let outlook: LineOutlook? = store.engine?.lineOutlook(line: line.id)
        let best: Double = outlook?.bestYield ?? 1
        let now: Double = outlook?.seasonYield ?? 1
        let isShown: Bool = line.id == shown
        let read: FieldRead? = store.engine?.field(line: line.id)
        let rest: Int? = read?.restingWeeksLeft
        let value: String = rest.map { (w: Int) -> String in MakingWords.resting(weeksLeft: w) }
            ?? MakingWords.fieldValue(seasonYield: now, perWeek: flow?.outputPerWeek ?? 0, unit: flow?.outputUnit.title ?? "", limit: line.limit)
        let season: String = outlook.map { (o: LineOutlook) -> String in MakingWords.fieldNote(season: o.season, yield: o.seasonYield, best: o.bestSeason, bestYield: o.bestYield) } ?? ""
        let ground: String = read.map { (f: FieldRead) -> String in MakingWords.fieldLine(days: f.harvestInDays, weather: f.weatherKind, soil: f.soil) } ?? ""
        return Button {
            MBHaptics.play(.select)
            chosen = line.id
        } label: {
            MBMeterRow(title: MakingWords.fieldTitle(name: read?.name, crop: line.outputName), value: value,
                       detail: rest == nil ? "\(season). \(ground)" : ground,
                       fraction: rest == nil && best > 0 ? now / best : 0, tint: line.limit.isStuck && rest == nil ? MB.caution : MB.brass)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityAddTraits(isShown ? .isSelected : [])
        .accessibilityIdentifier("farm-field-\(line.id)")
    }

    @ViewBuilder private func makes(_ factory: FactoryLineRead, lines: [BuildLineRead]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Makes").mbText(.name, color: MB.ink)
            Spacer(minLength: MB.Space.s)
            Text(factory.line.outputName).mbText(.caption, color: MB.inkSoft)
        }
        .accessibilityElement(children: .combine)
        if lines.count > 1 {
            MBSegmented(selection: Binding<Int>(get: { factory.line.id }, set: { (id: Int) in chosen = id }), items: lines.map(\.id),
                        title: { (id: Int) -> String in lines.first { $0.id == id }?.outputName ?? "" }, label: "Line shown")
        }
    }

    private func facts(_ factory: FactoryLineRead, outlook: LineOutlook?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBFigureGrid(items: [
                MBFigureItem(label: "\(factory.unit.title) a week", value: factory.weeklyOutput.buildQuantity),
                MBFigureItem(label: "Costs each", value: outlook?.costEach.map { (c: Double) -> String in store.unitPrice(c) } ?? "None"),
                MBFigureItem(label: "Market price", value: store.unitPrice(factory.price)),
            ])
        }
        .mbCard()
    }

    @ViewBuilder private func power(_ company: Company) -> some View {
        if let read = store.engine?.companyAreaPower(company.id) {
            VStack(alignment: .leading, spacing: 0) {
                CityAreaRow(icon: .factory, tint: read.savedPercent > 0 ? MB.gain : MB.ink, title: "Power",
                            detail: read.savedPercent > 0 ? "Lower with \(sources(read))" : "Solar, filters and a park nearby lower it",
                            value: read.savedPercent > 0 ? CityAreaText.signed(-read.savedPercent) : "Full")
                if read.homeDropPercent > 0 {
                    CityAreaRow(icon: .close, tint: MB.loss, title: "Homes next door", detail: "Worth less for the noise and smoke",
                                value: CityAreaText.signed(-read.homeDropPercent))
                }
            }
            .mbCard()
            .accessibilityIdentifier("factory-power")
        }
    }

    private func sources(_ read: CompanyAreaPowerRead) -> String {
        [read.solar ? "solar" : nil, read.filters ? "filters" : nil, read.park ? "a park nearby" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private func selling(_ factory: FactoryLineRead) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "Sell automatically",
                  subtitle: factory.autoSells ? "At the market price, \(store.unitPrice(factory.price)) today. Selling a lot lowers it." : "Off. It stays in stock until you sell it.",
                  leading: { MBIconView(.truck, size: MB.Icon.m, color: MB.brass) },
                  trailing: {
                      MBSwitch(isOn: Binding(get: { factory.autoSells }, set: { (on: Bool) in setAutoSell(factory.good, on) }), label: "Sell automatically")
                          .accessibilityIdentifier("factory-auto-sell")
                  })
            SellWhereChoice(good: factory.good, country: nil)
            MBHairline()
            MBRow(title: "\(factory.stock.buildQuantity) \(factory.unit.title) of \(factory.line.outputName.lowercased()) in stock",
                  subtitle: "Worth today",
                  leading: { MBIconView(.factory, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text(store.compact(factory.stockValue)).mbText(.rowFigure, color: MB.ink) })
            MBHairline()
            if factory.soldAutomatically.units <= 0 && factory.soldByHand.units <= 0 {
                BuildNote(text: "Nothing sold yet this week.")
            }
            if factory.soldByHand.units > 0 { BuildLine(label: "You sold", value: "\(factory.soldByHand.units.buildQuantity) for \(store.compact(factory.soldByHand.revenue))") }
            if factory.soldAutomatically.units > 0 { BuildLine(label: "Market, automatic", value: "\(factory.soldAutomatically.units.buildQuantity) for \(store.compact(factory.soldAutomatically.revenue))") }
            BuildLine(label: "Profit on sales this week", value: store.compact(factory.weekProfit), tint: factory.weekProfit >= 0 ? MB.gain : MB.caution, ruled: false)
        }
    }

    @ViewBuilder private func resting(_ factory: FactoryLineRead) -> some View {
        let id: Int = factory.line.id
        if let field = store.engine?.field(line: id) {
            let rests: Bool = field.restingWeeksLeft != nil
            Button(rests ? "Work \(field.name.lowercased()) again" : "Rest \(field.name.lowercased()) for a season") {
                if store.act({ (e: inout GameEngine) -> Bool in
                    e.setFieldResting(line: id, resting: !rests)
                    return true
                }) == true {
                    MBHaptics.play(.select)
                }
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("farm-rest")
        }
    }

    @ViewBuilder private func ahead(_ factory: FactoryLineRead, company: Company?) -> some View {
        let orders: [ForwardSales.Order] = company.flatMap { (c: Company) -> [ForwardSales.Order]? in store.engine?.forwardOrders(companyID: c.id) }?
            .filter { $0.good == factory.good } ?? []
        let week: Int = store.engine?.state.week ?? 0
        ForEach(orders) { (o: ForwardSales.Order) in
            MBRow(title: "\(o.buyer) buys \(o.units.buildQuantity) \(factory.unit.title)",
                  subtitle: "\(MakingWords.due(weeks: o.dueWeek - week)), \(store.unitPrice(o.price)) each",
                  leading: { MBIconView(.group, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text(store.compact(o.units * o.price)).mbText(.rowFigure, color: MB.ink) })
            .accessibilityIdentifier("forward-order")
        }
        if let offer = store.engine?.forwardOffer(line: factory.line.id) {
            MBRow(title: "\(offer.buyer) wants \(offer.units.buildQuantity) \(factory.unit.title)",
                  subtitle: "\(MakingWords.due(weeks: offer.dueWeek - week)), \(store.unitPrice(offer.price)) each",
                  leading: { MBIconView(.group, size: MB.Icon.m, color: MB.brass) },
                  trailing: { Text(store.compact(offer.units * offer.price)).mbText(.rowFigure, color: MB.ink) })
        }
    }

    private func machines(_ factory: FactoryLineRead) -> some View {
        let line: BuildLineRead = factory.line
        let cash: Double = store.engine?.state.cash ?? 0
        let farm: Bool = store.engine?.field(line: line.id) != nil
        let condition: String = factory.machineCondition.map { (c: Double) -> String in ", condition \(Figures.percent(c, decimals: 0))" } ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: line.machine.title, subtitle: "\(line.machinesWorking) working of \(line.machinesTotal)\(condition)",
                  leading: { MBIconView(.wrench, size: MB.Icon.m, color: MB.brass) }, trailing: { EmptyView() })
            if farm {
                MBConfirmButton(title: "Buy a \(line.machine.title.lowercased()) \u{00B7} \(store.compact(line.machinePrice))", doneTitle: "Bought") { buyMachine(line) }
                    .disabled(cash < line.machinePrice)
                if cash < line.machinePrice { BuildNote(text: BuildRefusal.notEnoughCash.message, color: MB.caution).accessibilityIdentifier("build-why-not") }
            }
        }
    }

    private func workers(_ line: BuildLineRead) -> some View {
        let workers: [ProductionWorkerRead] = store.engine?.productionWorkers(line: line.id) ?? []
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            if workers.isEmpty { BuildNote(text: "The business has no staff. Hire workers on the business page, then assign them here.") }
            ForEach(workers) { (w: ProductionWorkerRead) in
                let here: Bool = w.lineID == line.id
                HStack {
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(w.name).mbText(.bodyStrong, color: MB.ink)
                        Text(here ? "On this line" : (w.lineID == nil ? "Free" : "On another line")).mbText(.caption, color: MB.inkSoft)
                    }
                    Spacer()
                    MBSwitch(isOn: Binding(get: { here }, set: { (on: Bool) in assign(w.id, line: line.id, on) }), label: "Assign \(w.name)")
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

    private func sellAhead(_ id: Int) {
        if store.act({ (e: inout GameEngine) -> Bool in e.agreeForwardSale(line: id) }) == true {
            MBHaptics.play(.outcomeGood)
        }
    }

    private func setNight(_ id: Int, _ on: Bool) {
        if store.act({ (e: inout GameEngine) -> Bool in
            e.setNightShift(line: id, on: on)
            return true
        }) == true {
            MBHaptics.play(.select)
        }
    }

    private func buyMachine(_ line: BuildLineRead) {
        let kind: ProductionMachineKind = line.machine
        let id: Int = line.id
        store.buildAction("Machine bought.", { (e: inout GameEngine) -> Result<[AssetRef], BuildRefusal> in
            e.buyProductionMachine(line: id, kind: kind)
        })
    }

    private func assign(_ personID: Int, line id: Int, _ on: Bool) {
        store.buildAction(on ? "Worker assigned." : "Worker released.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignProductionWorker(line: id, personID: personID, assigned: on)
        })
    }
}

private struct MakingColours: ViewModifier {
    let companyID: Int?

    @ViewBuilder func body(content: Content) -> some View {
        if let companyID {
            content.modifier(CompanyColours(companyID: companyID))
        } else {
            content
        }
    }
}
