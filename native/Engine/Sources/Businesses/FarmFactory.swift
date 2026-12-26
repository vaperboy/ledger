import Foundation
import GameCore
import Countries
import Finance
import Production

public struct ProductionLineRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var building: Int
    public var recipeID: String
    public var lastBatches: Int
    public var lastLimit: ProductionLimit
    public var workerCount: Int
    public var company: Int?
    public var carry: Double?

    public init(id: Int, building: Int, recipeID: String, lastBatches: Int = 0, lastLimit: ProductionLimit = .noMachines, workerCount: Int = 0, company: Int? = nil) {
        self.id = id
        self.building = building
        self.recipeID = recipeID
        self.lastBatches = lastBatches
        self.lastLimit = lastLimit
        self.workerCount = workerCount
        self.company = company
    }

    public var buildingRef: AssetRef { AssetRef(kind: .building, id: building) }
}

public enum ProductionMachineDetail {
    public static let kind = "pm"
    public static let condition = "pc"
    public static let building = "at"
    public static let line = "ln"
    public static let value = BuildingDetail.value
    public static let paid = "pp"
}

public enum ProductionWorkerDetail {
    public static let line = "ln"
}

public struct ProductionSite: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var businessID: Int?
    public var isFarm: Bool
    public var countryCode: String
    public var squareMetres: Double

    public var id: Int { ref.id }
}

public struct MadeSales: Equatable, Sendable {
    public init(units: Double = 0, revenue: Double = 0, cost: Double = 0) {
        self.units = units
        self.revenue = revenue
        self.cost = cost
    }

    public var units = 0.0
    public var revenue = 0.0
    public var cost = 0.0
}

public enum FarmFactory {
    public static let farmTradeID = "farm"
    public static let factoryTradeID = "factory"
    public static let madeKey = "made"
    static let farmKnob = "mix"
    static let factoryKnob = "line"
    static let productionRoles: Set<String> = ["farmh", "operator", "tech"]
    public static let ownerHoursForAWorker = 20.0
    public static let stockWeeks = 1.5

    static let farmRecipes: [String] = [
        "extract-grain", "extract-dairyfarm", "extract-logs", "extract-potatoes", "extract-fruit", "extract-rice", "extract-olives", "extract-citrus", "extract-coffee",
        "extract-soymaize", "extract-livestock", "extract-sheep", "extract-vegetables", "extract-greens", "extract-dates", "extract-tea", "extract-avocados", "extract-sugarcane",
    ]
    static let factoryRecipes: [[String]] = [["make-machine-parts"], ["assemble-car", "assemble-van"], ["assemble-truck"], ["make-boat"]]

    public static func handles(_ tradeID: String) -> Bool { tradeID == farmTradeID || tradeID == factoryTradeID }

    public static func recipeIDs(for co: Company) -> [String] {
        switch co.type {
        case farmTradeID:
            let option = co.value(CompanyKey.knobs)[farmKnob].int
            return [farmRecipes.indices.contains(option) ? farmRecipes[option] : farmRecipes[0]]
        case factoryTradeID:
            let option = co.value(CompanyKey.knobs)[factoryKnob].int
            return factoryRecipes.indices.contains(option) ? factoryRecipes[option] : factoryRecipes[0]
        default: return []
        }
    }

    public static func recipes(for co: Company) -> [ProductionRecipe] {
        recipeIDs(for: co).compactMap { GoodsUse.catalogue?.recipe($0) }
    }

    public static func made(_ co: Company) -> MadeSales {
        let m = co.value(madeKey)
        return MadeSales(units: m["u"].double, revenue: m["r"].double, cost: m["c"].double)
    }

    public static func noteSale(_ s: inout GameState, companyID: Int, units: Double, revenue: Double, cost: Double) {
        guard let i = s.companyIndex(companyID) else { return }
        let now = made(s.companies[i])
        s.companies[i].set(madeKey, .object(["u": .number(now.units + units), "r": .number(now.revenue + revenue), "c": .number(now.cost + cost)]))
    }

    public static func lines(_ s: GameState, companyID: Int) -> [ProductionLineRecord] {
        let sites = Set(s.productionSites(ofBusiness: companyID).map(\.ref.id))
        return s.productionLines.filter { sites.contains($0.building) }.sorted { $0.id < $1.id }
    }

    public static func workersNeeded(_ s: GameState, companyID: Int) -> Int {
        lines(s, companyID: companyID).reduce(0) { $0 + (GoodsUse.catalogue?.recipe($1.recipeID)?.workers ?? 0) }
    }

    public static func staffShortage(_ s: GameState, companyID: Int) -> (stopped: Int, missing: Int) {
        guard let co = s.company(companyID), handles(co.type), co.status == .open, let catalogue = GoodsUse.catalogue else { return (0, 0) }
        var stopped = 0
        var missing = 0
        for line in lines(s, companyID: companyID) {
            guard let recipe = catalogue.recipe(line.recipeID) else { continue }
            let have = s.lineWorkers(line, business: companyID, hoursPerWeek: catalogue.workerHoursPerWeek).count
            if have < recipe.workers {
                stopped += 1
                missing += recipe.workers - have
            }
        }
        return (stopped, missing)
    }

    public static func machineCapacity(_ s: GameState, line: ProductionLineRecord, recipe: ProductionRecipe) -> Int {
        guard let catalogue = GoodsUse.catalogue, recipe.hoursPerBatch > 0 else { return 0 }
        let working = s.machines(inLine: line.id).filter { $0.kind == recipe.machine && $0.isWorking }.count
        return Int(saturating: (Double(working) * catalogue.machineHoursPerWeek / recipe.hoursPerBatch).rounded(.down))
    }

    public static func weeklyInputs(_ s: GameState, _ co: Company) -> [(good: GoodID, quantity: Double)] {
        guard handles(co.type) else { return [] }
        var out: [GoodID: Double] = [:]
        for line in lines(s, companyID: co.id) {
            guard let recipe = GoodsUse.catalogue?.recipe(line.recipeID), !recipe.inputs.isEmpty else { continue }
            let batches = line.lastLimit == .demand || line.lastBatches > 0 ? line.lastBatches : machineCapacity(s, line: line, recipe: recipe)
            for input in recipe.inputs where batches > 0 { out[input.good, default: 0] += input.quantity * Double(batches) }
        }
        return out.map { (good: $0.key, quantity: $0.value) }.sorted { $0.good.rawValue < $1.good.rawValue }
    }

    public static func machinesForSize(_ size: Double) -> Int { max(1, Int(saturating: (size * 2).rounded())) }

    @discardableResult
    public static func addLine(_ s: inout GameState, companyID: Int, site: ProductionSite, recipeID: String) -> Int {
        let id = s.makeID()
        s.productionLines += [ProductionLineRecord(id: id, building: site.ref.id, recipeID: recipeID, company: companyID)]
        if let recipe = GoodsUse.catalogue?.recipe(recipeID) {
            for output in recipe.outputs { GoodsMarket.setAutoSell(&s, output.good, on: true) }
        }
        return id
    }

    public static func missingRecipes(_ s: GameState, _ co: Company) -> [ProductionRecipe] {
        let have = Set(lines(s, companyID: co.id).map(\.recipeID))
        return recipes(for: co).filter { !have.contains($0.id) }
    }

    public static func machinePrice(_ s: GameState, _ kind: ProductionMachineKind, countryCode: String) -> Double {
        guard let spec = GoodsUse.catalogue?.machineSpec(kind) else { return 0 }
        return ItemMarket.newPrice(s, model: "mach.\(kind.rawValue)", countryCode: countryCode, catalogue: spec.purchasePrice)
    }

    public static func lineCost(_ s: GameState, _ co: Company) -> Double {
        missingRecipes(s, co).reduce(0) { $0 + machinePrice(s, $1.machine, countryCode: co.countryCode.isEmpty ? s.homeCountryCode : co.countryCode) * Double(machinesForSize(co.size)) }
    }

    @discardableResult
    public static func setUpLines(_ s: inout GameState, companyID: Int) -> Bool {
        guard let co = s.company(companyID), handles(co.type), let site = s.productionSites(ofBusiness: companyID).first else { return false }
        let code = co.countryCode.isEmpty ? s.homeCountryCode : co.countryCode
        for recipe in missingRecipes(s, co) {
            let price = machinePrice(s, recipe.machine, countryCode: code)
            let count = machinesForSize(co.size)
            guard s.cash >= price * Double(count) else { return false }
            let line = addLine(&s, companyID: companyID, site: site, recipeID: recipe.id)
            for _ in 0..<count {
                Payments.playerPays(&s, price, label: "Production machine")
                s.addMachine(kind: recipe.machine, lineID: line, buildingID: site.ref.id, value: price)
            }
        }
        return missingRecipes(s, co).isEmpty
    }

    public static func convert(_ s: inout GameState) {
        for co in s.companies where handles(co.type) && (co.status == .open || co.status == .closed) {
            guard let site = s.productionSites(ofBusiness: co.id).first, lines(s, companyID: co.id).isEmpty, let catalogue = GoodsUse.catalogue else { continue }
            let wanted = recipes(for: co)
            let workers = s.staff(ofBusiness: co.id).filter { productionRoles.contains($0.role) }.count + (co.ownerHours >= ownerHoursForAWorker ? 1 : 0)
            for recipe in wanted {
                let perMachine = max(1, Int(saturating: (catalogue.machineHoursPerWeek / catalogue.workerHoursPerWeek).rounded()) * recipe.workers)
                let staffed = Int(saturating: (Double(workers) / Double(perMachine * wanted.count)).rounded(.up))
                let count = max(machinesForSize(co.size), staffed)
                let line = addLine(&s, companyID: co.id, site: site, recipeID: recipe.id)
                for _ in 0..<count { s.addMachine(kind: recipe.machine, lineID: line, buildingID: site.ref.id, value: 0) }
            }
        }
    }
}

extension GameState {
    public var productionLines: [ProductionLineRecord] {
        get { (rest[StateKey.productionLines] ?? .null).decoded(as: [ProductionLineRecord].self) ?? [] }
        set { rest[StateKey.productionLines] = newValue.isEmpty ? nil : JSONValue(encoding: newValue) }
    }

    public func productionLine(_ id: Int) -> ProductionLineRecord? {
        productionLines.first { $0.id == id }
    }

    public func productionSite(_ ref: AssetRef) -> ProductionSite? {
        guard ref.kind == .building, let record = holdings.record(ref) else { return nil }
        let detail = record.detail
        if let businessID = record.usedBy, let co = company(businessID), FarmFactory.handles(co.type), detail[BuildingDetail.placeKind] != nil {
            let square = detail[BuildingDetail.squareMetres]?.double ?? 0
            return ProductionSite(ref: ref, businessID: businessID, isFarm: co.type == FarmFactory.farmTradeID, countryCode: co.countryCode.isEmpty ? homeCountryCode : co.countryCode, squareMetres: square)
        }
        let builtKind = detail["bk"]?.string ?? ""
        guard record.owner == playerOwner, builtKind == "factory" || builtKind == "farm" else { return nil }
        let plot = detail["bp"] ?? .null
        let country = plot["country"].string
        return ProductionSite(ref: ref, businessID: record.usedBy, isFarm: builtKind == "farm", countryCode: country.isEmpty ? homeCountryCode : country, squareMetres: plot["sizeM2"].double)
    }

    public func productionSites(ofBusiness businessID: Int) -> [ProductionSite] {
        let main = premisesRecord(ofBusiness: businessID)?.ref
        return holdings.used(by: businessID, kind: .building).compactMap { productionSite($0.ref) }
            .sorted { ($0.ref == main ? 0 : 1, $0.ref.id) < ($1.ref == main ? 0 : 1, $1.ref.id) }
    }

    public func machineRecords(inLine lineID: Int) -> [HoldingRecord] {
        holdings.held(by: playerOwner, kind: .equipment).filter { $0.detail[ProductionMachineDetail.line]?.int == lineID && $0.detail[ProductionMachineDetail.kind] != nil }.sorted { $0.ref.id < $1.ref.id }
    }

    public func machineCount(inLine lineID: Int) -> Int { machineRecords(inLine: lineID).count }

    public func machines(inLine lineID: Int) -> [ProductionMachine] {
        machineRecords(inLine: lineID).compactMap { record in
            ProductionMachineKind(rawValue: record.detail[ProductionMachineDetail.kind]?.string ?? "").map {
                ProductionMachine(id: record.ref.id, kind: $0, condition: record.detail[ProductionMachineDetail.condition]?.double ?? 1)
            }
        }
    }

    public func machineCondition(_ id: Int) -> Double? {
        holdings.record(AssetRef(kind: .equipment, id: id))?.detail[ProductionMachineDetail.condition]?.double
    }

    @discardableResult
    public mutating func addMachine(kind: ProductionMachineKind, lineID: Int, buildingID: Int, value: Double) -> AssetRef {
        let ref = AssetRef(kind: .equipment, id: makeID())
        let detail: [String: JSONValue] = [ProductionMachineDetail.kind: .string(kind.rawValue), ProductionMachineDetail.condition: .number(1), ProductionMachineDetail.building: .number(Double(buildingID)),
                                           ProductionMachineDetail.line: .number(Double(lineID)), ProductionMachineDetail.value: .number(value), ProductionMachineDetail.paid: .number(value)]
        try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, detail: detail))
        return ref
    }

    public func workers(inLine lineID: Int, business: Int, wagePerHourBasis hours: Double) -> [ProductionWorker] {
        staff(ofBusiness: business).filter { $0.int(ProductionWorkerDetail.line) == lineID }.sorted { $0.id < $1.id }.map {
            ProductionWorker(id: $0.id, hourlyWage: $0.monthlyWage * 12 / 52 / max(hours, 1))
        }
    }

    public func lineWorkers(_ line: ProductionLineRecord, business: Int, hoursPerWeek: Double) -> [ProductionWorker] {
        let staff = staff(ofBusiness: business).sorted { $0.id < $1.id }
        guard let co = company(business), FarmFactory.handles(co.type) else {
            return workers(inLine: line.id, business: business, wagePerHourBasis: hoursPerWeek)
        }
        let lines = FarmFactory.lines(self, companyID: business)
        let known = Set(productionLines.map(\.id))
        var pool = staff.filter { FarmFactory.productionRoles.contains($0.role) && !known.contains($0.int(ProductionWorkerDetail.line)) }.map(\.id)
        if co.ownerHours >= FarmFactory.ownerHoursForAWorker { pool.insert(0, at: 0) }
        var given: [Int: [Int]] = [:]
        for l in lines {
            given[l.id] = staff.filter { $0.int(ProductionWorkerDetail.line) == l.id }.map(\.id)
        }
        for first in [true, false] {
            for l in lines {
                guard let recipe = GoodsUse.catalogue?.recipe(l.recipeID) else { continue }
                let target = first ? recipe.workers : recipe.workers * (NightShift.isOn(self, lineID: l.id) ? 3 : 2) * max(1, machineCount(inLine: l.id))
                while (given[l.id]?.count ?? 0) < target, !pool.isEmpty { given[l.id, default: []].append(pool.removeFirst()) }
            }
        }
        return (given[line.id] ?? []).map { ProductionWorker(id: $0, hourlyWage: 0) }
    }
}
