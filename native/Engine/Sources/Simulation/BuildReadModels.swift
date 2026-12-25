import Finance
import Foundation
import GameCore
import Businesses
import Countries
import Property
import Production

public enum BuildWait: String, Sendable, Equatable {
    case permit, materials, crew, none
}

public enum BuildingUsage: Sendable, Equatable {
    case business(id: Int, name: String)
    case townTenants
    case empty
    case livedIn
    case rentedToPlayer
}

public struct BuildMaterialRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var needed: Int
    public var delivered: Int
    public var unitPrice: Double

    public var id: String { good.rawValue }
    public var ordered = 0
    public var missing: Int { max(needed - delivered, 0) }
    public var toBuy: Int { max(missing - ordered, 0) }
}

public struct BuildPlotRead: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var cityName: String
    public var district: String
    public var sizeM2: Double
    public var ground: GroundSize
    public var paid: Double
    public var value: Double
    public var intendedKind: BuildingKind
    public var projectID: Int?
    public var zoneName = ""
    public var allowed: [String] = []

    public var id: Int { ref.id }
}

public struct BuildProjectRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: BuildingKind
    public var isUpgrade: Bool
    public var title: String
    public var cityName: String
    public var district: String
    public var state: ConstructionState
    public var wait: BuildWait
    public var progress: Double
    public var weeksLeft: Int
    public var permitWeeksLeft: Int
    public var mode: ConstructionMode
    public var crewAssigned: Int
    public var crewNeeded: Int
    public var crewIDs: [Int]
    public var materials: [BuildMaterialRead]
    public var delayedWeeks: Int
    public var buildCost: Double
    public var managerFee: Double
    public var targetBuildingID: Int?
    public var plotID: Int
    public var floors: Int
    public var priceFixed: Bool
    public var countryCode: String
    public var marketPriceChange: Double?
    public var stages: [BuildStageRead]

    public var currentStage: BuildStageRead? { stages.first { $0.status == .now } }
    public var missingMaterialsCost: Double { materials.reduce(0) { $0 + Double($1.toBuy) * $1.unitPrice } }
}

public struct BuildStockRead: Equatable, Sendable, Identifiable {
    public var good: GoodID
    public var name: String
    public var quantity: Double
    public var unit: GoodUnit
    public var value: Double
    public var marketPrice: Double
    public var autoSells: Bool
    public var perishable: Bool

    public var id: String { good.rawValue }
}

public struct BuildLineRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var recipeID: String
    public var outputName: String
    public var inputNames: [String]
    public var machine: ProductionMachineKind
    public var machinePrice: Double
    public var machinesWorking: Int
    public var machinesTotal: Int
    public var workersAssigned: Int
    public var workersNeeded: Int
    public var lastBatches: Int
    public var limit: ProductionLimit
}

public struct BuildBuildingRead: Equatable, Sendable, Identifiable {
    public var ref: AssetRef
    public var kind: BuildingKind
    public var floors: Int
    public var luxury: Int
    public var condition: Double
    public var value: Double
    public var cityName: String
    public var district: String
    public var sizeM2: Double
    public var size: BuildingSize
    public var usage: BuildingUsage
    public var units: Int
    public var unitName: String
    public var rentPerUnit: Double
    public var fairRentPerUnit: Double
    public var occupancy: Double
    public var monthlyRent: Double
    public var insured: Bool
    public var monthlyPremium: Double
    public var weeklyUpkeep: Double
    public var rentable: Bool
    public var upgradeProjectID: Int?
    public var floorsMax: Int
    public var canAddRooms: Bool
    public var isStorage: Bool
    public var isProduction: Bool
    public var isCold: Bool
    public var coldStorageFee: Double
    public var stockCapacity: Double
    public var stockUsed: Double
    public var lines: [BuildLineRead]
    public var stock: [BuildStockRead]

    public var id: Int { ref.id }
}

public struct BuilderRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var monthlyWage: Double
    public var projectID: Int?
}

public struct BuildOverview: Equatable, Sendable {
    public var plots: [BuildPlotRead]
    public var projects: [BuildProjectRead]
    public var buildings: [BuildBuildingRead]
    public var builders: [BuilderRead]
    public var yardStock: [BuildStockRead]
    public var crewWeeklyPay: Double
    public var newBuilderMonthlyWage: Double

    public var isEmpty: Bool { plots.isEmpty && projects.isEmpty && buildings.isEmpty }
}

extension BuildRules {
    func cityName(country: String, city: String, data: GameData) -> String {
        data.countries[country]?.cities.first { $0.id == city }?.name ?? city
    }

    func goodName(_ good: GoodID) -> String { production.good(good)?.name ?? good.rawValue }

    func materialReads(_ project: ConstructionProject) -> [BuildMaterialRead] {
        project.plan.materials.keys.sorted { $0.rawValue < $1.rawValue }.map { good in
            BuildMaterialRead(good: good, name: goodName(good), needed: project.plan.materials[good] ?? 0, delivered: project.delivered[good] ?? 0, unitPrice: importPrice(good, in: project.plot.country))
        }
    }

    func materialPriceChange(_ project: ConstructionProject) -> Double? {
        guard project.plan.materialCost > 0 else { return nil }
        let local = property(in: project.plot.country)
        let today = project.plan.materials.reduce(0.0) { $0 + Double($1.value) * local.materialPrice($1.key) }
        return today / project.plan.materialCost - 1
    }

    func stageFloors(_ project: ConstructionProject, state s: GameState) -> Int {
        switch project.scope {
        case .newBuilding(let floors): return floors
        case .addFloors(let count): return count
        case .addRooms, .raiseLuxury: return 0
        }
    }

    func stageReads(_ project: ConstructionProject, floors: Int, week: Int) -> [BuildStageRead] {
        BuildStages.read(permitWeeksLeft: project.permitWeeksLeft, hasPermit: project.plan.permit != nil, progress: project.progress,
                         weeks: project.plan.weeks, floors: floors, week: week, tuning: property)
    }

    func projectRead(_ record: BuildProjectRecord, state s: GameState, data: GameData) -> BuildProjectRead {
        let project = record.project
        let crew = project.mode == .projectManager ? project.plan.crewNeeded : min(record.crewIDs.count, project.plan.crewNeeded)
        let remaining = Int(((1 - project.progress) * Double(max(project.plan.weeks, 1))).rounded(.up))
        let wait: BuildWait
        switch project.state {
        case .waitingForPermit: wait = .permit
        case .waitingForMaterials: wait = .materials
        case .planned, .building, .done: wait = crew < project.plan.crewNeeded ? .crew : .none
        }
        return BuildProjectRead(
            id: project.id, kind: project.kind, isUpgrade: !project.scope.isNewBuilding, title: BuildProjectNames.name(project),
            cityName: cityName(country: project.plot.country, city: project.plot.city, data: data), district: project.plot.district,
            state: project.state, wait: wait, progress: project.progress, weeksLeft: remaining + project.permitWeeksLeft, permitWeeksLeft: project.permitWeeksLeft,
            mode: project.mode, crewAssigned: crew, crewNeeded: project.plan.crewNeeded, crewIDs: record.crewIDs, materials: materialReads(project),
            delayedWeeks: project.delayedWeeks, buildCost: project.plan.buildCost, managerFee: project.projectManagerFee,
            targetBuildingID: project.targetBuildingID, plotID: project.plot.id, floors: stageFloors(project, state: s), priceFixed: project.isContracted,
            countryCode: project.plot.country,
            marketPriceChange: project.mode == .selfManaged ? materialPriceChange(project) : nil,
            stages: stageReads(project, floors: stageFloors(project, state: s), week: s.week)
        )
    }

    func usage(of building: Building, state s: GameState) -> BuildingUsage {
        switch building.use {
        case .usedByBusiness(let id): return .business(id: id, name: s.company(id)?.name ?? "A business")
        case .rentedToTown: return .townTenants
        case .rentedToPlayer: return .rentedToPlayer
        case .ownerLivesIn: return .livedIn
        case .empty: return .empty
        }
    }

    func stockReads(_ lots: [StockLot]) -> [BuildStockRead] {
        var totals: [GoodID: (quantity: Double, value: Double)] = [:]
        for lot in lots { totals[lot.good, default: (0, 0)].quantity += lot.quantity; totals[lot.good, default: (0, 0)].value += lot.value }
        return totals.keys.sorted { goodName($0) < goodName($1) }.compactMap { good in
            guard let info = production.good(good), let total = totals[good], total.quantity > 0.000001 else { return nil }
            return BuildStockRead(good: good, name: info.name, quantity: total.quantity, unit: info.unit, value: total.value, marketPrice: marketPrices[good] ?? info.basePrice, autoSells: autoSell.contains(good), perishable: info.isPerishable)
        }
    }

    func lineReads(_ ref: AssetRef, countryCode: String, state s: GameState) -> [BuildLineRead] {
        s.productionLines.filter { $0.building == ref.id }.compactMap { record in
            guard let recipe = production.recipe(record.recipeID) else { return nil }
            let machines = s.machines(inLine: record.id)
            let outputName = recipe.outputs.first.map { goodName($0.good) } ?? record.recipeID
            return BuildLineRead(
                id: record.id, recipeID: record.recipeID, outputName: outputName, inputNames: recipe.inputs.map { goodName($0.good) }, machine: recipe.machine,
                machinePrice: production.machineSpec(recipe.machine).map { machinePrice($0, in: countryCode, state: s) } ?? 0, machinesWorking: machines.filter { $0.kind == recipe.machine && $0.isWorking }.count,
                machinesTotal: machines.count, workersAssigned: s.businessUsing(ref).map { s.lineWorkers(record, business: $0, hoursPerWeek: production.workerHoursPerWeek).count } ?? 0,
                workersNeeded: recipe.workers, lastBatches: record.lastBatches, limit: record.lastLimit
            )
        }.sorted { $0.id < $1.id }
    }

    func buildingRead(_ building: Building, state s: GameState, data: GameData) -> BuildBuildingRead {
        let spec = property.spec(for: building.kind)
        let index = districtIndex(of: building, state: s)
        let level = cityRentLevel(country: building.plot.country, city: building.plot.city, data: data)
        let storage = GameState.storageKinds.contains(building.kind)
        var rent = 0.0
        var occupancy = 0.0
        if case .rentedToTown(let tenancy) = building.use { rent = tenancy.rentPerUnitMonthly; occupancy = tenancy.occupancy }
        let units = TownTenants.units(building, tuning: property)
        let value = s.buildingValue(building.assetRef)
        let warehouse = storage ? s.warehouse(of: building, tuning: property) : nil
        return BuildBuildingRead(
            ref: building.assetRef, kind: building.kind, floors: building.floors, luxury: building.luxury, condition: building.condition, value: value,
            cityName: cityName(country: building.plot.country, city: building.plot.city, data: data), district: building.plot.district, sizeM2: building.plot.sizeM2,
            size: BuildingSize.make(building.plot, kind: building.kind, floors: building.floors, tuning: property),
            usage: usage(of: building, state: s), units: units, unitName: building.capacityUnit(tuning: property).rawValue,
            rentPerUnit: rent, fairRentPerUnit: spec.rentable ? TownTenants.fairRentPerUnit(building, districtIndex: index, cityRentLevel: level, tuning: property) : 0,
            occupancy: occupancy, monthlyRent: rent * Double(units) * occupancy, insured: building.insured,
            monthlyPremium: value * property.insurance.monthlyPremiumShare * s.areaPremiumShare(building.assetRef),
            weeklyUpkeep: BuildingCondition.fullUpkeepWeekly(kind: building.kind, floors: building.floors, luxury: building.luxury, share: building.plot.share(building.kind, tuning: property), tuning: property),
            rentable: spec.rentable, upgradeProjectID: s.buildProject(upgrading: building.id)?.id, floorsMax: max(building.floors, s.floorRange(building.kind, plot: building.plot, of: building.assetRef, tuning: property).upperBound),
            canAddRooms: [.hotel, .apartments].contains(building.kind), isStorage: storage,
            isProduction: [.factory, .farm].contains(building.kind), isCold: s.isCold(building.assetRef),
            coldStorageFee: building.buildCost * Self.coldStorageShareOfBuildCost,
            stockCapacity: warehouse?.capacity ?? 0, stockUsed: warehouse?.usedSpace(production) ?? 0,
            lines: lineReads(building.assetRef, countryCode: building.plot.country, state: s), stock: warehouse.map { stockReads($0.lots) } ?? []
        )
    }

    func siteRead(_ site: ProductionSite, state s: GameState, data: GameData) -> BuildBuildingRead? {
        guard let warehouse = s.warehouse(at: site.ref, tuning: property), let business = site.businessID, let co = s.company(business) else { return nil }
        let kind: BuildingKind = site.isFarm ? .farm : .factory
        let premises = s.premises(ofBusiness: business)
        let plot = Plot(id: site.ref.id, country: site.countryCode, city: co.cityID, district: premises.tierName.isEmpty ? cityName(country: site.countryCode, city: co.cityID, data: data) : premises.tierName,
                        sizeM2: site.squareMetres, price: 0)
        return BuildBuildingRead(
            ref: site.ref, kind: kind, floors: 1, luxury: 1, condition: 100, value: 0, cityName: cityName(country: site.countryCode, city: co.cityID, data: data), district: plot.district,
            sizeM2: site.squareMetres, size: BuildingSize.make(plot, kind: kind, floors: 1, tuning: property), usage: .business(id: business, name: co.name), units: 0, unitName: "",
            rentPerUnit: 0, fairRentPerUnit: 0, occupancy: 0, monthlyRent: 0, insured: false, monthlyPremium: 0, weeklyUpkeep: 0, rentable: false, upgradeProjectID: nil, floorsMax: 1,
            canAddRooms: false, isStorage: true, isProduction: true, isCold: s.isCold(site.ref), coldStorageFee: 0, stockCapacity: warehouse.capacity, stockUsed: warehouse.usedSpace(production),
            lines: lineReads(site.ref, countryCode: site.countryCode, state: s), stock: stockReads(warehouse.lots)
        )
    }

    func projectReads(_ records: [BuildProjectRecord], state s: GameState, data: GameData) -> [BuildProjectRead] {
        var onOrder: [String: Int] = [:]
        return records.map { record in
            var read = projectRead(record, state: s, data: data)
            guard read.mode != .projectManager else { return read }
            for index in read.materials.indices where read.materials[index].missing > 0 {
                let good = read.materials[index].good
                let key = good.rawValue + "|" + read.countryCode
                let left = onOrder[key] ?? s.unitsOnOrder(of: good, countryCode: read.countryCode)
                read.materials[index].ordered = min(left, read.materials[index].missing)
                onOrder[key] = left - read.materials[index].ordered
            }
            return read
        }
    }

    func overview(state s: GameState, data: GameData) -> BuildOverview {
        let records = s.buildProjects.sorted { $0.id < $1.id }
        let plots = s.plotsOwned().map { plot in
            let area = s.plotZoneSpot(plot, of: plot.assetRef, kind: nil).area
            return BuildPlotRead(
                ref: plot.assetRef, cityName: cityName(country: plot.country, city: plot.city, data: data), district: plot.district, sizeM2: plot.sizeM2, ground: GroundSize.plot(plot), paid: plot.price,
                value: s.holdings.record(plot.assetRef)?.detail[PlotDetail.value]?.double ?? plot.price,
                intendedKind: s.intendedKind(ofPlot: plot.assetRef) ?? .house,
                projectID: s.buildProject(onPlot: plot)?.id,
                zoneName: CityZones.name(area, country: plot.country, city: plot.city),
                allowed: CityZones.allowed(area, country: plot.country, city: plot.city)
            )
        }
        let builders = s.builderCrew().map { member in
            BuilderRead(id: member.id, name: member.str("name", "Worker"), monthlyWage: member.monthlyWage, projectID: records.first { $0.crewIDs.contains(member.id) }?.id)
        }
        return BuildOverview(
            plots: plots,
            projects: projectReads(records, state: s, data: data),
            buildings: s.buildingsOwned().map { buildingRead($0, state: s, data: data) },
            builders: builders,
            yardStock: stockReads(s.yardWarehouse().lots),
            crewWeeklyPay: s.builderWeeklyPay,
            newBuilderMonthlyWage: property.crewWeeklyWage * 52 / 12
        )
    }
}

public extension GameEngine {
    func buildOverview() -> BuildOverview {
        BuildRules(state: state, data: data).overview(state: state, data: data)
    }

    func buildBuilding(_ id: Int) -> BuildBuildingRead? {
        let rules = BuildRules(state: state, data: data)
        if let owned = state.buildingsOwned().first(where: { $0.id == id }) { return rules.buildingRead(owned, state: state, data: data) }
        return state.productionSite(AssetRef(kind: .building, id: id)).flatMap { rules.siteRead($0, state: state, data: data) }
    }

    func buildProject(_ id: Int) -> BuildProjectRead? {
        buildOverview().projects.first { $0.id == id }
    }

    func buildPlot(_ id: Int) -> BuildPlotRead? {
        buildOverview().plots.first { $0.id == id }
    }
}

public extension GameEngine {
    mutating func runBuildWeeks(_ weeks: Int) {
        update { s, d, _ in
            let start = s.week
            for _ in 0..<max(weeks, 0) {
                s.week += 1
                BuildWeek.run(&s, data: d)
            }
            s.week = start
        }
    }
}
