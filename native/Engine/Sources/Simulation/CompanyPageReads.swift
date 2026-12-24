import Foundation
import GameCore
import Countries
import Businesses
import Production

public struct LostCustomers: Equatable, Sendable {
    public var soldOutToday: Int
    public var queueToday: Int
    public var soldOutLastWeek: Int
    public var soldOutDays: Int
    public var queueLastWeek: Int
}

public struct StockOutlookRow: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable { case item, supply }
    public var id: String
    public var kind: Kind
    public var name: String
    public var onHand: Int
    public var perDay: Double
    public var daysLeft: Double?
    public var onTheWay: Int
}

public struct ProductionStep: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case inputs, workers, machines, storage }
    public var kind: Kind
    public var batches: Int?
    public var have: Double
    public var need: Double
    public var id: String { kind.rawValue }
}

public struct ProductionFlow: Equatable, Sendable {
    public var steps: [ProductionStep]
    public var slowest: ProductionStep.Kind?
    public var batches: Int
    public var outputName: String
    public var outputPerWeek: Double
    public var outputStock: Double
    public var outputUnit: GoodUnit
    public var marketPrice: Double
    public var inputNames: [String]
    public var inputWeeks: Double?
}

public extension GameEngine {
    func lostCustomers(companyID: Int) -> LostCustomers {
        guard let co = state.company(companyID), co.status == .open else {
            return LostCustomers(soldOutToday: 0, queueToday: 0, soldOutLastWeek: 0, soldOutDays: 0, queueLastWeek: 0)
        }
        let facts = state.transient.dayFacts[companyID]
        let last = co.value(CompanyKey.lastDayLog)
        let lost = last["lost"].double
        var queue = 0.0
        if co.hasLastWeek, salesLimit(co).kind == .capacity { queue = max(0, co.lastWeek.demand - co.lastWeek.units - lost) }
        return LostCustomers(soldOutToday: Int(saturating: (facts?.stockLost ?? 0).rounded()), queueToday: Int(saturating: (facts?.leaving ?? 0).rounded()),
                             soldOutLastWeek: Int(saturating: lost.rounded()), soldOutDays: Int(saturating: last["so"].double),
                             queueLastWeek: Int(saturating: queue.rounded()))
    }

    func complaintItems(companyID: Int) -> [Complaints.Item] {
        Complaints.list(state, companyID: companyID, data: data).filter { $0.state == "open" }
    }

    func stockOutlook(companyID: Int, supplies: Bool) -> [StockOutlookRow] {
        guard let co = state.company(companyID) else { return [] }
        var rows: [StockOutlookRow] = []
        for item in salesItems(companyID: companyID) {
            guard let record = ItemModels.record(co, itemID: item.id), record.model.holdsStock else { continue }
            let pace = item.weeklyUnits / 7
            let held = max(0, record.stock)
            rows.append(StockOutlookRow(id: item.id, kind: .item, name: item.name, onHand: held, perDay: item.recentUnits / 7,
                                        daysLeft: pace > 0.001 ? Double(held) / pace : nil, onTheWay: record.onOrder))
        }
        if supplies {
            for good in supplierGoods(companyID: companyID) where good.weeklyUnits > 0 {
                let pace = Double(good.weeklyUnits) / 7
                rows.append(StockOutlookRow(id: "supply." + good.good.rawValue, kind: .supply, name: good.name, onHand: good.onHand, perDay: pace,
                                            daysLeft: Double(good.onHand) / pace, onTheWay: good.inTransit))
            }
        }
        return rows.sorted { a, b in
            let x = a.daysLeft ?? .greatestFiniteMagnitude, y = b.daysLeft ?? .greatestFiniteMagnitude
            return x != y ? x < y : a.id < b.id
        }
    }

    func productionFlow(line lineID: Int) -> ProductionFlow? {
        let rules = BuildRules(state: state, data: data)
        guard let record = state.productionLine(lineID), let recipe = rules.production.recipe(record.recipeID),
              let warehouse = state.warehouse(at: record.buildingRef, tuning: rules.property), let output = recipe.outputs.first else { return nil }
        let workers = state.businessUsing(record.buildingRef).map {
            state.lineWorkers(record, business: $0, hoursPerWeek: rules.production.workerHoursPerWeek)
        } ?? []
        let line = ProductionLine(id: record.id, building: record.buildingRef, machines: state.machines(inLine: record.id), workers: workers, recipeID: record.recipeID)
        let season = ProductionSeason(week: state.week)
        let capacity = ProductionCapacity.assess(line: line, recipe: recipe, warehouse: warehouse, catalogue: rules.production, season: season,
                                                 machineHoursFactor: NightShift.isOn(state, lineID: lineID) ? NightShift.machineHoursFactor : 1)
        let machines = line.workingMachines(of: recipe.machine).count
        func bounded(_ v: Int) -> Int? { v == Int.max ? nil : v }
        var steps: [ProductionStep] = []
        if let first = recipe.inputs.first {
            steps.append(ProductionStep(kind: .inputs, batches: bounded(capacity.byInputs), have: warehouse.quantity(of: first.good), need: first.quantity))
        }
        steps.append(ProductionStep(kind: .workers, batches: bounded(capacity.byWorkers), have: Double(workers.count), need: Double(recipe.workers)))
        steps.append(ProductionStep(kind: .machines, batches: capacity.byMachines, have: Double(machines), need: Double(max(1, line.machines.count))))
        steps.append(ProductionStep(kind: .storage, batches: bounded(capacity.byStorage), have: warehouse.freeSpace(rules.production), need: warehouse.capacity))
        let slowest: ProductionStep.Kind?
        switch capacity.limit {
        case .noMachines, .machines: slowest = .machines
        case .noWorkers, .workers: slowest = .workers
        case .noInputs, .inputs: slowest = .inputs
        case .noStorage, .storage: slowest = .storage
        case .noRecipe, .demand: slowest = nil
        }
        let info = rules.production.good(output.good)
        let field: Double = recipe.isExtraction ? FieldRules.soil(state, lineID: lineID).quality * FieldRules.weather(state, countryCode: state.storageCountry(record.buildingRef) ?? state.homeCountryCode, data: data).factor : 1
        let perBatch = output.quantity * recipe.yieldFactor(in: season) * field
        let inputWeeks: Double? = capacity.batches > 0 && !recipe.inputs.isEmpty && capacity.byInputs != Int.max ? Double(capacity.byInputs) / Double(capacity.batches) : nil
        return ProductionFlow(steps: steps, slowest: slowest, batches: capacity.batches, outputName: info?.name ?? output.good.rawValue,
                              outputPerWeek: perBatch * Double(capacity.batches), outputStock: warehouse.quantity(of: output.good), outputUnit: info?.unit ?? .piece,
                              marketPrice: rules.marketPrices[output.good] ?? info?.basePrice ?? 0,
                              inputNames: recipe.inputs.map { rules.production.good($0.good)?.name ?? $0.good.rawValue }, inputWeeks: inputWeeks)
    }
}
