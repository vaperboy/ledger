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

public struct NewItemPreview: Equatable, Sendable {
    public var refusal: String?
    public var marketPrice = 0.0
    public var price = 0.0
    public var unitCost = 0.0
    public var materialCost = 0.0
    public var prices: [Double] = []
    public var weeklyUnits: [Double] = []
    public var uses: [String] = []
    public var suppliers: [String] = []
    public var material: String? = nil
    public var supplier: String? = nil
}

public struct BusinessRequest: Equatable, Sendable, Identifiable {
    public var id: Int
    public var customer: String
    public var name: String
    public var weeklyUnits: Double?
    public var discountPercent: Double
    public var weeks: Int?
    public var monthly: Double?
    public var declineLabel: String?
    public var signLabel: String = "Sign"
    public var declineOption: Int? = nil
    public var talkOption: Int? = nil
}

public struct LostCause: Equatable, Sendable, Identifiable {
    public enum Kind: String, CaseIterable, Sendable {
        case queue, staff, soldOut, price, reviews, hours
        public var title: String {
            switch self {
            case .queue: return "Queue too long"
            case .staff: return "Not enough staff"
            case .soldOut: return "Sold out"
            case .price: return "Price too high"
            case .reviews: return "Poor reputation"
            case .hours: return "Closed when they came"
            }
        }
    }
    public var kind: Kind
    public var count: Int
    public var id: String { kind.rawValue }
    public init(kind: Kind, count: Int) {
        self.kind = kind
        self.count = count
    }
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
        let empty: Double = (facts?.stockLost ?? 0).rounded()
        return LostCustomers(soldOutToday: Int(saturating: empty), queueToday: Int(saturating: max(0, (facts?.leaving ?? 0).rounded() - empty)),
                             soldOutLastWeek: Int(saturating: lost.rounded()), soldOutDays: Int(saturating: last["so"].double),
                             queueLastWeek: Int(saturating: queue.rounded()))
    }

    func priceJudgement(companyID: Int) -> PriceTier? {
        let items = salesItems(companyID: companyID).filter { $0.marketPrice > 0 }
        guard !items.isEmpty else { return nil }
        let sold = items.reduce(0) { $0 + $1.recentUnits }
        let ratio = items.reduce(0) { $0 + $1.price / $1.marketPrice * (sold > 0 ? $1.recentUnits / sold : 1 / Double(items.count)) }
        return PriceTier.feeling(price: ratio, market: 1)
    }

    func lostCauses(companyID: Int) -> [LostCause] {
        guard let co = state.company(companyID), co.status == .open, co.hasLastWeek, let bd = data.catalog[co.type] else { return [] }
        let w = World(state: state, data: data)
        let lost = lostCustomers(companyID: companyID)
        var out: [LostCause] = []
        if lost.queueLastWeek > 0 {
            let staff = CapacityModel.compute(co, bd, w).bottleneck?.kind == .staff
            out.append(LostCause(kind: staff ? .staff : .queue, count: lost.queueLastWeek))
        }
        if lost.soldOutLastWeek > 0 { out.append(LostCause(kind: .soldOut, count: lost.soldOutLastWeek)) }
        let demand = co.lastWeek.demand
        guard demand > 0 else { return out }
        let parts = DemandModel.compute(co, bd, w)
        let hours = bd.knobs.filter { $0.id == "hrs" || $0.id == "shift" }.flatMap { Knobs.activeOptions(co, $0) }.compactMap { $0.effects["d"] }.reduce(1, *)
        let raw: [(kind: LostCause.Kind, factor: Double)] = [(kind: LostCause.Kind.price, factor: parts.part("price") ?? 1),
                                                          (kind: LostCause.Kind.reviews, factor: parts.part("reputation") ?? 1),
                                                          (kind: LostCause.Kind.hours, factor: hours)]
        let factors: [(kind: LostCause.Kind, factor: Double)] = raw.map { (r: (kind: LostCause.Kind, factor: Double)) -> (kind: LostCause.Kind, factor: Double) in
            (kind: r.kind, factor: max(0.2, min(1, r.factor)))
        }
        var product: Double = 1
        for f in factors { product *= f.factor }
        guard product < 0.9999 else { return out }
        let missing = demand * (1 / product - 1)
        let dear: Bool = priceJudgement(companyID: companyID).map { $0 == .premium } ?? true
        for (kind, factor) in factors where factor < 1 && (kind != .price || dear) {
            let count = Int(saturating: (missing * log(factor) / log(product)).rounded())
            if count > 0 { out.append(LostCause(kind: kind, count: count)) }
        }
        return out
    }

    func newItemPreview(companyID: Int, name: String, isService: Bool, retailID: String?, points: Int = 12) -> NewItemPreview? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return nil }
        var trial = self
        let added: SettingResult
        if let retailID {
            added = trial.addRetailItem(companyID: companyID, defID: retailID)
        } else {
            added = trial.addSalesItem(companyID: companyID, name: name, isService: isService)
        }
        if case .refused(let why) = added { return NewItemPreview(refusal: why) }
        guard let item = trial.salesItems(companyID: companyID).first(where: { $0.name.lowercased() == name.lowercased() }),
              let page = trial.itemPage(companyID: companyID, itemID: item.id) else { return nil }
        let range = trial.itemPriceRange(companyID: companyID)
        let lo = item.marketPrice * range.lowerBound, hi = item.marketPrice * range.upperBound
        let count = max(2, points)
        let prices = (0..<count).map { lo + (hi - lo) * Double($0) / Double(count - 1) }
        let units = prices.map { trial.itemForecast(companyID: companyID, itemID: item.id, price: $0, discountPercent: 0).units }
        let uses = ProductNeeds.need(trade: bd.id, itemName: name).equipment.compactMap { id in bd.allEquipment.first { $0.id == id }?.name }
        let main = trial.mainMaterial(companyID: companyID, itemID: item.id, itemName: name)
        return NewItemPreview(refusal: nil, marketPrice: item.marketPrice, price: item.price, unitCost: page.unitCost, materialCost: page.record?.cost ?? 0,
                              prices: prices, weeklyUnits: units, uses: uses, suppliers: trial.supplierNames(companyID: companyID), material: main?.name, supplier: main?.supplier)
    }

    func mainMaterial(companyID: Int, itemID: String, itemName: String) -> (name: String, supplier: String?)? {
        guard let co = state.company(companyID), let plan = GoodsFlow.plan(co), !plan.weights.isEmpty else { return nil }
        let weights = plan.weights.sorted { ($0.weight, $1.good.rawValue) > ($1.weight, $0.good.rawValue) }
        let inputs: [String] = FoodRecipes.recipe(trade: co.type, itemID: itemID, name: itemName)?.inputs
            .sorted { $0.share > $1.share }.map { $0.name } ?? []
        let named: GoodID? = (inputs + [itemName]).lazy.compactMap { (text: String) -> GoodID? in
            let words = text.lowercased()
            return weights.first { words.contains($0.good.rawValue.lowercased()) }?.good
        }.first
        let good: GoodID = named ?? weights[0].good
        let title: String = MarketCatalog(state: state, data: data).production.good(good)?.name ?? good.rawValue
        let contract = SupplierBook.contracts(state, companyID: companyID, good: good).first
        return (title, contract.map { $0.source == .ownProduction ? "Your own production" : $0.sellerName })
    }

    func supplierNames(companyID: Int) -> [String] {
        var names: [String] = []
        for row in supplierGoods(companyID: companyID) {
            let name = row.contracts.first.map { $0.isOwn ? "Your own production" : $0.sellerName }
            if let name, !names.contains(name) { names.append(name) }
        }
        return names
    }

    func businessRequests(companyID: Int) -> [BusinessRequest] {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return [] }
        let ticket = Pricing.ticket(co, bd, World(state: state, data: data))
        return openDecisions.compactMap { m -> BusinessRequest? in
            guard m.companyID == companyID else { return nil }
            let labels = m.options.map { localized($0["l"].string, companyID: companyID) }
            let talk = labels.count == 3 ? 1 : nil
            let decline = labels.count > 1 ? labels.count - 1 : nil
            let d = m.value("data")
            var request = BusinessRequest(id: m.id, customer: d["who"].string, name: m.title, weeklyUnits: nil, discountPercent: 0,
                                          weeks: nil, monthly: nil, declineLabel: decline.map { labels[$0] })
            request.signLabel = m.actionID == PrivateDeals.action ? (labels.first ?? "Sign") : "Sign"
            request.declineOption = decline
            request.talkOption = talk
            if m.actionID == VolumeContracts.action {
                let units = d["u"].double, discount = d["d"].double
                request.name = d["name"].string
                if d["once"].bool {
                    request.name += " \u{00B7} \(Int(saturating: units)) once"
                } else {
                    request.weeklyUnits = units
                    request.discountPercent = discount * 100
                    request.weeks = d["wk"].int
                    request.monthly = ticket * (1 - discount) * units * 52 / 12
                }
                return request
            }
            if m.actionID == PrivateDeals.action { return request }
            if m.actionID == "acct" {
                let a = d["a"]
                request.customer = a["name"].string
                request.discountPercent = a["disc"].double
                return request
            }
            return nil
        }
    }

    func accountMonthly(companyID: Int, accountID: Int) -> Double? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type],
              let a = co.value(CompanyKey.keyAccounts).array.first(where: { $0["id"].int == accountID }), a["lastU"].double > 0 else { return nil }
        let factor = a["lastPm"].isNull ? 1 - a["disc"].double / 100 : a["lastPm"].double
        return a["lastU"].double * Pricing.ticket(co, bd, World(state: state, data: data)) * factor * 52 / 12
    }

    func complaintItems(companyID: Int) -> [Complaints.Item] {
        Complaints.list(state, companyID: companyID, data: data).filter { $0.state == "open" }
    }

    func stockOutlook(companyID: Int, supplies: Bool) -> [StockOutlookRow] {
        guard let co = state.company(companyID) else { return [] }
        var rows: [StockOutlookRow] = []
        for item in salesItems(companyID: companyID) {
            guard let record = ItemModels.record(co, itemID: item.id), record.model.holdsStock else { continue }
            let pace = item.recentUnits / 7
            let held = max(0, record.stock)
            rows.append(StockOutlookRow(id: item.id, kind: .item, name: item.name, onHand: held, perDay: pace,
                                        daysLeft: pace > 0.001 && !ItemModels.isMadeFresh(record) ? Double(held) / pace : nil, onTheWay: record.onOrder))
        }
        if supplies {
            for good in supplierGoods(companyID: companyID) where good.weeklyUnits > 0 && !good.isService {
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
