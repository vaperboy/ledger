import Foundation
import GameCore
import Countries
import Businesses
import PlayerMarket
import Production
import Property

public enum GoodsLevel: String, Sendable {
    case scarce, balanced, plenty
}

public struct GoodsRowRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var countryCode: String
    public var name: String
    public var unit: GoodUnit
    public var price: Double
    public var monthChange: Double?
    public var forSale: Int
    public var wanted: Double
    public var made: Double
    public var level: GoodsLevel
    public var id: String { good.rawValue }
}

public struct GoodsSellerRead: Equatable, Sendable, Identifiable {
    public var listingID: Int?
    public var name: String
    public var available: Int?
    public var unitPrice: Double
    public var days: Int
    public var id: Int { listingID ?? -1 }
    public var isImport: Bool { listingID == nil }
}

public struct GoodsPageRead: Equatable, Sendable {
    public var row: GoodsRowRead
    public var history: [Double]
    public var sellers: [GoodsSellerRead]
    public var recipeID: String?
}

public struct BuildNeedRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var unit: GoodUnit
    public var quantity: Int
    public var unitPrice: Double
    public var id: String { good.rawValue }
}

public enum PlanAction: Equatable, Sendable {
    case buyPlot(BuildingKind)
    case build(plotID: Int, kind: BuildingKind)
    case waitForBuild(projectID: Int)
    case openBuilding(Int)
    case startLine(buildingID: Int, recipeID: String)
    case workLine(buildingID: Int, lineID: Int)
}

public enum PlanStepKind: String, Sendable {
    case plot, building, machine, workers
}

public struct PlanStepRead: Equatable, Sendable, Identifiable {
    public var recipeID: String
    public var kind: PlanStepKind
    public var building: BuildingKind
    public var machine: ProductionMachineKind
    public var workers: Int
    public var cost: Double
    public var weekly: Bool
    public var done: Bool
    public var id: String { recipeID + "." + kind.rawValue }
}

public struct PlanStageRead: Equatable, Sendable, Identifiable {
    public var recipeID: String
    public var good: GoodID
    public var name: String
    public var unit: GoodUnit
    public var building: BuildingKind
    public var weeklyOutput: Double
    public var inputs: [String]
    public var steps: [PlanStepRead]
    public var id: String { recipeID }
    public var done: Bool { steps.allSatisfy(\.done) }
}

public struct PlanBoughtRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var unit: GoodUnit
    public var quantity: Double
    public var cost: Double
    public var id: String { good.rawValue }
}

public struct ProductionPlanRead: Equatable, Sendable {
    public var recipeID: String
    public var good: GoodID
    public var name: String
    public var unit: GoodUnit
    public var canMakeInputs: Bool
    public var weeklyOutput: Double
    public var weeklyRevenue: Double
    public var weeklyRunningCosts: Double
    public var bought: [PlanBoughtRead]
    public var stages: [PlanStageRead]
    public var next: PlanAction?

    public var weeklyProfit: Double { weeklyRevenue - weeklyRunningCosts - bought.reduce(0) { $0 + $1.cost } }
    public var setupCost: Double { stages.flatMap(\.steps).filter { !$0.weekly }.reduce(0) { $0 + $1.cost } }
    public var paybackWeeks: Int? { weeklyProfit > 0 ? Int(saturating: (setupCost / weeklyProfit).rounded(.up)) : nil }
}

public struct FactoryInputRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var unit: GoodUnit
    public var stock: Double
    public var weeklyNeed: Double
    public var id: String { good.rawValue }
    public var weeksLeft: Double? { weeklyNeed > 0 ? stock / weeklyNeed : nil }
}

public struct FactorySaleRead: Equatable, Sendable {
    public var units: Double
    public var revenue: Double
}

public struct FactoryLineRead: Equatable, Sendable {
    public var line: BuildLineRead
    public var buildingID: Int
    public var countryCode: String
    public var good: GoodID
    public var unit: GoodUnit
    public var weeklyOutput: Double
    public var inputs: [FactoryInputRead]
    public var machineCondition: Double?
    public var stock: Double
    public var sellable: Double
    public var price: Double
    public var autoSells: Bool
    public var soldAutomatically: FactorySaleRead
    public var soldByHand: FactorySaleRead
    public var weekProfit: Double
    public var stockValue: Double { stock * price }
}

public struct CompanyGoodSales: Equatable, Sendable, Identifiable {
    public var row: GoodsRowRead
    public var average: Double
    public var soldUnits: Double
    public var soldRevenue: Double
    public var stock: Double
    public var autoSells: Bool
    public var lowestPrice: Double
    public var priceStep: Double
    public var id: GoodID { row.good }
}

extension GameState {
    func goodsForSale(countryCode: String) -> [Listing] {
        let today = marketToday
        let mirrored = Set(serverGoodsMirror.localIDs.values)
        return marketWorld.market.listings.filter {
            $0.kind == .goods && $0.countryCode == countryCode && mirrored.contains($0.id) && $0.isLive(on: today) && $0.unitPrice > 0 && $0.quantity > 0
        }.sorted { ($0.unitPrice, $0.id) < ($1.unitPrice, $1.id) }
    }
}

public extension GameEngine {
    func goodsRow(_ good: GoodID, countryCode: String? = nil) -> GoodsRowRead? {
        let code = countryCode ?? state.homeCountryCode
        return goodsRow(good, code: code, catalog: MarketCatalog(state: state, data: data), listings: state.goodsForSale(countryCode: code))
    }

    func goodsRows(countryCode: String? = nil) -> [GoodsRowRead] {
        let code = countryCode ?? state.homeCountryCode
        let catalog = MarketCatalog(state: state, data: data)
        let listings = state.goodsForSale(countryCode: code)
        return catalog.production.goods.compactMap { goodsRow($0.id, code: code, catalog: catalog, listings: listings) }.sorted { $0.name < $1.name }
    }

    private func goodsRow(_ good: GoodID, code: String, catalog: MarketCatalog, listings: [Listing]) -> GoodsRowRead? {
        guard let info = catalog.production.good(good), GoodsMarket.priceClass(of: good) != nil, let list = catalog.listPrice(good, countryCode: code) else { return nil }
        let price = CentRounding.cents(GoodsMarket.price(state, good, countryCode: code, listPrice: list))
        let flows = GoodsMarket.flows(state, good, countryCode: code, countries: data.countries)
        let series = GoodsMarket.priceHistory(state, good, countryCode: code, listPrice: list)
        let month = series.count > GoodsMarket.weeksPerMonth ? series[series.count - 1 - GoodsMarket.weeksPerMonth] : nil
        let ratio = list > 0 ? price / list : 1
        return GoodsRowRead(good: good, countryCode: code, name: info.name, unit: info.unit, price: price,
                            monthChange: month.flatMap { $0 > 0 ? price / $0 - 1 : nil },
                            forSale: listings.filter { $0.good == good }.reduce(0) { $0 + $1.quantity }, wanted: flows.demand, made: flows.supply,
                            level: ratio > 1 + GoodsMarket.balancedBand ? .scarce : ratio < 1 - GoodsMarket.balancedBand ? .plenty : .balanced)
    }

    func goodWeeklyChange(_ good: GoodID, companyID: Int) -> Double? {
        guard let co = state.company(companyID), GoodsMarket.priceClass(of: good) != nil,
              let list = MarketCatalog(state: state, data: data).listPrice(good, countryCode: co.countryCode) else { return nil }
        let series = GoodsMarket.priceHistory(state, good, countryCode: co.countryCode, listPrice: list)
        guard series.count > 1, series[series.count - 2] > 0 else { return nil }
        return series[series.count - 1] / series[series.count - 2] - 1
    }

    func companyGoodSales(companyID: Int) -> [CompanyGoodSales] {
        guard let co = state.company(companyID), FarmFactory.handles(co.type) else { return [] }
        let code = co.countryCode.isEmpty ? state.homeCountryCode : co.countryCode
        let catalog = MarketCatalog(state: state, data: data)
        let listings = state.goodsForSale(countryCode: code)
        var goods: [GoodID] = []
        for line in FarmFactory.lines(state, companyID: companyID) {
            for output in catalog.production.recipe(line.recipeID)?.outputs ?? [] where !goods.contains(output.good) { goods.append(output.good) }
        }
        return goods.compactMap { good in
            guard let row = goodsRow(good, code: code, catalog: catalog, listings: listings), let list = catalog.listPrice(good, countryCode: code) else { return nil }
            let prices = GoodsMarket.priceHistory(state, good, countryCode: code, listPrice: list)
            let sales = GoodsMarket.weekSales(state, good, countryCode: code)
            return CompanyGoodSales(row: row, average: CentRounding.cents(prices.reduce(0, +) / Double(max(1, prices.count))),
                                    soldUnits: sales.autoUnits + sales.handUnits, soldRevenue: sales.autoRevenue + sales.handRevenue,
                                    stock: state.stockHeld(of: good), autoSells: GoodsMarket.autoSellGoods(state).contains(good),
                                    lowestPrice: GoodsMarket.autoSellFloor(state, good), priceStep: max(0.01, CentRounding.cents(list / 20)))
        }
    }

    func goodsPage(_ good: GoodID, countryCode: String? = nil) -> GoodsPageRead? {
        let code = countryCode ?? state.homeCountryCode
        let catalog = MarketCatalog(state: state, data: data)
        let listings = state.goodsForSale(countryCode: code)
        guard let row = goodsRow(good, code: code, catalog: catalog, listings: listings), let list = catalog.listPrice(good, countryCode: code) else { return nil }
        var sellers = listings.filter { $0.good == good }.map {
            GoodsSellerRead(listingID: $0.id, name: state.supplierSellerName($0.seller, good: good, catalog: catalog), available: $0.quantity, unitPrice: $0.unitPrice, days: DeliveryPlanner.domesticDays)
        }
        if let quote = importQuote(good, quantity: 1, countryCode: code) {
            sellers.append(GoodsSellerRead(listingID: nil, name: "Government import", available: nil, unitPrice: quote.unitPrice, days: quote.days))
        }
        let history = GoodsMarket.priceHistory(state, good, countryCode: code, listPrice: list)
        let recipe = catalog.production.recipes.first { !$0.isExternal && $0.outputs.first?.good == good }
        return GoodsPageRead(row: row, history: Array(history.dropLast()) + [row.price], sellers: sellers, recipeID: recipe?.id)
    }

    func buildNeeds(countryCode: String? = nil) -> [BuildNeedRead] {
        let code = countryCode ?? state.homeCountryCode
        var missing: [GoodID: Int] = [:]
        for project in buildOverview().projects where project.mode != .projectManager && project.countryCode == code {
            for material in project.materials where material.toBuy > 0 { missing[material.good, default: 0] += material.toBuy }
        }
        return missing.keys.sorted { $0.rawValue < $1.rawValue }.compactMap { good in
            guard let info = GoodsMarket.good(good), let quantity = missing[good], let quote = importQuote(good, quantity: quantity, countryCode: code) else { return nil }
            return BuildNeedRead(good: good, name: info.name, unit: info.unit, quantity: quantity, unitPrice: quote.unitPrice)
        }
    }

    @discardableResult
    mutating func importBuildNeeds(countryCode: String? = nil) -> Result<Double, BuildRefusal> {
        let code = countryCode ?? state.homeCountryCode
        let needs = buildNeeds(countryCode: code)
        guard !needs.isEmpty else { return .failure(.unknownGood) }
        guard state.cash >= needs.reduce(0, { $0 + Double($1.quantity) * $1.unitPrice }) else { return .failure(.notEnoughCash) }
        var total = 0.0
        for need in needs {
            if case .success(let quote) = importGoods(need.good, quantity: need.quantity, countryCode: code) { total += quote.total }
        }
        return total > 0 ? .success(total) : .failure(.notEnoughCash)
    }

    func factoryLine(_ lineID: Int) -> FactoryLineRead? {
        let rules = BuildRules(state: state, data: data)
        guard let record = state.productionLine(lineID), let recipe = rules.production.recipe(record.recipeID), let output = recipe.outputs.first,
              let info = rules.production.good(output.good), let code = state.storageCountry(record.buildingRef),
              let line = rules.lineReads(record.buildingRef, countryCode: code, state: state).first(where: { $0.id == lineID }) else { return nil }
        let quote = rules.productionQuote(recipe, state, countryCode: code, countries: data.countries)
        let batches = output.quantity > 0 ? quote.weeklyOutput / output.quantity : 0
        let inputs = recipe.inputs.compactMap { input -> FactoryInputRead? in
            rules.production.good(input.good).map {
                FactoryInputRead(good: input.good, name: $0.name, unit: $0.unit, stock: state.stock(of: input.good, in: record.buildingRef), weeklyNeed: input.quantity * batches)
            }
        }
        let list = MarketCatalog(state: state, data: data).listPrice(output.good, countryCode: code) ?? info.basePrice
        let machines = state.machines(inLine: lineID)
        let sales = GoodsMarket.weekSales(state, output.good, countryCode: code)
        return FactoryLineRead(
            line: line, buildingID: record.building, countryCode: code, good: output.good, unit: info.unit, weeklyOutput: quote.weeklyOutput, inputs: inputs,
            machineCondition: machines.isEmpty ? nil : machines.reduce(0) { $0 + $1.condition } / Double(machines.count),
            stock: state.stock(of: output.good, in: record.buildingRef), sellable: state.sellableUnits(of: output.good, countryCode: code, building: record.buildingRef),
            price: CentRounding.cents(GoodsMarket.price(state, output.good, countryCode: code, listPrice: list)),
            autoSells: GoodsMarket.autoSellGoods(state).contains(output.good),
            soldAutomatically: FactorySaleRead(units: sales.autoUnits, revenue: sales.autoRevenue),
            soldByHand: FactorySaleRead(units: sales.handUnits, revenue: sales.handRevenue),
            weekProfit: sales.autoRevenue + sales.handRevenue - sales.cost
        )
    }

    func productionPlan(recipeID: String, makingInputs: Bool) -> ProductionPlanRead? {
        let rules = BuildRules(state: state, data: data)
        guard let recipe = rules.production.recipe(recipeID), let output = recipe.outputs.first, let info = rules.production.good(output.good) else { return nil }
        let code = state.homeCountryCode
        let quote = rules.productionQuote(recipe, state, countryCode: code, countries: data.countries)
        let batches = output.quantity > 0 ? quote.weeklyOutput / output.quantity : 0
        let price = { (good: GoodID) -> Double in self.goodsRow(good)?.price ?? rules.production.good(good)?.basePrice ?? 0 }
        let sources = recipe.inputs.compactMap { input in rules.production.recipes.first { $0.isExtraction && !$0.isExternal && $0.outputs.first?.good == input.good } }
        var revenue = quote.weeklyRevenue
        var running = quote.weeklyWages + quote.weeklyWear
        var bought: [PlanBoughtRead] = []
        var stages: [PlanStageRead] = []
        for input in recipe.inputs {
            let need = input.quantity * batches
            guard let name = rules.production.good(input.good) else { continue }
            let source = makingInputs ? sources.first { $0.outputs.first?.good == input.good } : nil
            guard let source else {
                bought.append(PlanBoughtRead(good: input.good, name: name.name, unit: name.unit, quantity: need, cost: CentRounding.cents(need * price(input.good))))
                continue
            }
            let own = rules.productionQuote(source, state, countryCode: code, countries: data.countries)
            guard own.weeklyOutput > 0 else { continue }
            let lines = max(1, (need / own.weeklyOutput).rounded(.up))
            running += lines * (own.weeklyWages + own.weeklyWear)
            revenue += max(0, lines * own.weeklyOutput - need) * price(input.good)
            stages.append(planStage(source, rules: rules, weeklyOutput: own.weeklyOutput, wages: own.weeklyWages))
        }
        stages.append(planStage(recipe, rules: rules, weeklyOutput: quote.weeklyOutput, wages: quote.weeklyWages))
        return ProductionPlanRead(recipeID: recipeID, good: output.good, name: info.name, unit: info.unit, canMakeInputs: !sources.isEmpty,
                                  weeklyOutput: quote.weeklyOutput, weeklyRevenue: CentRounding.cents(revenue), weeklyRunningCosts: CentRounding.cents(running),
                                  bought: bought, stages: stages, next: nextPlanAction(stages, rules: rules))
    }

    private func planStage(_ recipe: ProductionRecipe, rules: BuildRules, weeklyOutput: Double, wages: Double) -> PlanStageRead {
        let kind: BuildingKind = recipe.isExtraction ? .farm : .factory
        let line = state.productionLines.first { $0.recipeID == recipe.id && state.building($0.buildingRef) != nil }
        let building = line.flatMap { state.building($0.buildingRef) } ?? state.buildingsOwned().first { $0.kind == kind && state.businessUsing($0.assetRef) != nil }
        let owned = building ?? state.buildingsOwned().first { $0.kind == kind }
        let plotOwned = owned != nil || state.plotsOwned().contains { state.intendedKind(ofPlot: $0.assetRef) == kind }
        let spec = rules.property.spec(for: kind)
        let plan = ConstructionPlanner.plan(kind: kind, scope: .newBuilding(floors: spec.floorsMin), luxury: 1, country: state.homeCountryCode, tuning: rules.property)
        let plot = plotOffers(cityID: homeBuildCityID, kind: kind).map(\.price).min() ?? 0
        let machines = line.map { state.machines(inLine: $0.id).filter(\.isWorking).count } ?? 0
        let staffed = line.flatMap { l in building.flatMap { state.businessUsing($0.assetRef) }.map { state.lineWorkers(l, business: $0, hoursPerWeek: rules.production.workerHoursPerWeek).count } } ?? 0
        let step = { (stepKind: PlanStepKind, cost: Double, weekly: Bool, done: Bool) -> PlanStepRead in
            PlanStepRead(recipeID: recipe.id, kind: stepKind, building: kind, machine: recipe.machine, workers: recipe.workers, cost: cost, weekly: weekly, done: done)
        }
        let output = recipe.outputs.first
        return PlanStageRead(
            recipeID: recipe.id, good: output?.good ?? GoodID(rawValue: recipe.id), name: output.flatMap { rules.production.good($0.good)?.name } ?? recipe.id,
            unit: output.flatMap { rules.production.good($0.good)?.unit } ?? .piece, building: kind, weeklyOutput: weeklyOutput,
            inputs: recipe.inputs.compactMap { rules.production.good($0.good)?.name },
            steps: [step(.plot, plot, false, plotOwned),
                    step(.building, plan.buildCost + (plan.permit?.fee ?? 0), false, owned != nil),
                    step(.machine, rules.production.machineSpec(recipe.machine).map { rules.machinePrice($0, in: state.homeCountryCode, state: state) } ?? 0, false, machines > 0),
                    step(.workers, wages, true, staffed >= recipe.workers)])
    }

    private func nextPlanAction(_ stages: [PlanStageRead], rules: BuildRules) -> PlanAction? {
        for stage in stages {
            guard let step = stage.steps.first(where: { !$0.done }) else { continue }
            let kind = stage.building
            let line = state.productionLines.first { $0.recipeID == stage.recipeID && state.building($0.buildingRef) != nil }
            switch step.kind {
            case .plot:
                return .buyPlot(kind)
            case .building:
                if let project = buildOverview().projects.first(where: { $0.kind == kind && !$0.isUpgrade }) { return .waitForBuild(projectID: project.id) }
                return state.plotsOwned().first { state.intendedKind(ofPlot: $0.assetRef) == kind }.map { .build(plotID: $0.id, kind: kind) } ?? .buyPlot(kind)
            case .machine, .workers:
                if let line { return .workLine(buildingID: line.building, lineID: line.id) }
                guard let building = state.buildingsOwned().first(where: { $0.kind == kind && state.businessUsing($0.assetRef) != nil })
                        ?? state.buildingsOwned().first(where: { $0.kind == kind }) else { return nil }
                return state.businessUsing(building.assetRef) != nil ? .startLine(buildingID: building.id, recipeID: stage.recipeID) : .openBuilding(building.id)
            }
        }
        return nil
    }
}
