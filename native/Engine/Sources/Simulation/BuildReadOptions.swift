import Finance
import Foundation
import GameCore
import PlayerMarket
import Businesses
import Countries
import Property
import Production

public struct BuildQuote: Equatable, Sendable {
    public var weeks: Int
    public var materialCost: Double
    public var crewCost: Double
    public var buildCost: Double
    public var permitFee: Double
    public var permitWeeks: Int
    public var managerFee: Double
    public var upfront: Double
    public var crewNeeded: Int
    public var materials: [BuildMaterialRead]
}

public struct BuildKindRead: Equatable, Sendable, Identifiable {
    public var kind: BuildingKind
    public var plotSizeM2: Double
    public var floorsMin: Int
    public var floorsMax: Int
    public var fitsPlot: Bool
    public var allowedOnPlot: Bool
    public var zoneRefusal: String? = nil

    public var id: String { kind.rawValue }
}

public struct BuildCityRead: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
}

public struct PlotOfferRead: Equatable, Sendable, Identifiable {
    public var district: String
    public var valueIndex: Double
    public var sizeM2: Double
    public var price: Double
    public var fitsLand = true
    public var zoneName = ""
    public var zoneRefusal: String? = nil

    public var id: String { district }
}

public struct RecipeRead: Equatable, Sendable, Identifiable {
    public var id: String
    public var chain: String
    public var step: Int
    public var outputName: String
    public var inputNames: [String]
    public var machine: ProductionMachineKind
    public var machinePrice: Double
    public var workers: Int
    public var isExtraction: Bool
    public var quote: ProductionQuoteRead
}

public struct ProductionQuoteRead: Equatable, Sendable {
    public var weeklyOutput: Double
    public var weeklyRevenue: Double
    public var weeklyInputs: Double
    public var weeklyImportedInputs: Double
    public var weeklyWages: Double
    public var weeklyWear: Double
    public var countryDemand: Double

    public var weeklyProfit: Double { weeklyRevenue - weeklyInputs - weeklyWages - weeklyWear }
    public var weeklyProfitOnImports: Double { weeklyRevenue - weeklyImportedInputs - weeklyWages - weeklyWear }
    public var losesMoney: Bool { weeklyProfit < 0 }
    public var losesMoneyOnImports: Bool { weeklyProfitOnImports < 0 }
    public var makesMoreThanTheCountryBuys: Bool { weeklyOutput > countryDemand }
}

public struct BuildBusinessChoice: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
}

public struct RentForecastRead: Equatable, Sendable {
    public var occupancy: Double
    public var monthlyIncome: Double
}

public struct ProductionWorkerRead: Equatable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var lineID: Int?
}

extension BuildRules {
    func quote(_ project: ConstructionProject) -> BuildQuote {
        let upfront = BuildEffects.upfrontCost(ConstructionRules.start(project).1)
        let materials: [BuildMaterialRead] = materialReads(project)
        let material: Double = project.mode == .selfManaged ? materials.reduce(0) { $0 + Double($1.needed) * $1.unitPrice } : project.plan.materialCost
        return BuildQuote(
            weeks: project.plan.weeks, materialCost: material, crewCost: project.plan.crewCost, buildCost: project.plan.buildCost,
            permitFee: project.plan.permit?.fee ?? 0, permitWeeks: project.plan.permitWeeks, managerFee: project.projectManagerFee, upfront: upfront,
            crewNeeded: project.plan.crewNeeded, materials: materials
        )
    }

    func productionQuote(_ recipe: ProductionRecipe, _ state: GameState, countryCode: String, countries: CountryBook) -> ProductionQuoteRead {
        let machineBatches = (production.machineHoursPerWeek / recipe.hoursPerBatch).rounded(.down)
        let workerBatches = (production.workerHoursPerWeek / recipe.hoursPerBatch).rounded(.down)
        let batches = max(0, min(machineBatches, workerBatches))
        func list(_ good: GoodID) -> Double { (production.good(good)?.basePrice ?? 0) * state.economy.inflationIndex }
        func market(_ good: GoodID) -> Double { GoodsMarket.price(state, good, countryCode: countryCode, listPrice: list(good)) }
        let yield = ProductionSeason.allCases.reduce(0) { $0 + recipe.yieldFactor(in: $1) } / Double(ProductionSeason.allCases.count)
        let output = recipe.outputs.first
        let units = (output?.quantity ?? 0) * yield * batches
        let wearPerBatch = production.machineSpec(recipe.machine)?.wearCostPerBatch ?? 0
        return ProductionQuoteRead(
            weeklyOutput: units,
            weeklyRevenue: CentRounding.cents(recipe.outputs.reduce(0) { $0 + $1.quantity * market($1.good) } * yield * batches),
            weeklyInputs: CentRounding.cents(recipe.inputs.reduce(0) { $0 + $1.quantity * market($1.good) } * batches),
            weeklyImportedInputs: CentRounding.cents(recipe.inputs.reduce(0) { $0 + $1.quantity * GoodsMarket.importPrice(state, $1.good, countryCode: countryCode, listPrice: list($1.good)) } * batches),
            weeklyWages: CentRounding.cents(Double(recipe.workers) * production.workerHoursPerWeek * production.wagePerHour * state.economy.inflationIndex),
            weeklyWear: CentRounding.cents(wearPerBatch * batches),
            countryDemand: output.map { GoodsMarket.flows(state, $0.good, countryCode: countryCode, countries: countries).demand } ?? 0
        )
    }

    func recipeRead(_ recipe: ProductionRecipe, _ state: GameState, countryCode: String, countries: CountryBook) -> RecipeRead {
        RecipeRead(
            id: recipe.id, chain: recipe.chain, step: recipe.step, outputName: recipe.outputs.first.map { goodName($0.good) } ?? recipe.id,
            inputNames: recipe.inputs.map { goodName($0.good) }, machine: recipe.machine, machinePrice: production.machineSpec(recipe.machine).map { machinePrice($0, in: countryCode, state: state) } ?? 0,
            workers: recipe.workers, isExtraction: recipe.isExtraction,
            quote: productionQuote(recipe, state, countryCode: countryCode, countries: countries)
        )
    }
}

public extension GameEngine {
    func buildKinds(forPlot ref: AssetRef) -> [BuildKindRead] {
        let rules = BuildRules(state: state, data: data)
        guard let plot = state.plot(ref) else { return [] }
        let intended = state.intendedKind(ofPlot: ref) ?? .house
        let zoned = plot.zoned == true
        return BuildingKind.allCases.map { kind in
            let spec = rules.property.spec(for: kind)
            let range = state.floorRange(kind, plot: plot, of: ref, tuning: rules.property)
            return BuildKindRead(
                kind: kind, plotSizeM2: spec.plotSizeM2, floorsMin: range.lowerBound, floorsMax: range.upperBound, fitsPlot: zoned || plot.fits(kind, tuning: rules.property),
                allowedOnPlot: zoned || spec.landPriceFactor <= rules.property.spec(for: intended).landPriceFactor,
                zoneRefusal: zoned ? rules.fitRefusal(state, kind: kind, plot: plot, of: ref) : nil
            )
        }
    }

    func buildQuote(plot ref: AssetRef, kind: BuildingKind, floors: Int, luxury: Int, mode: ConstructionMode) -> BuildQuote? {
        let rules = BuildRules(state: state, data: data)
        guard let plot = state.plot(ref) else { return nil }
        let range = state.floorRange(kind, plot: plot, of: ref, tuning: rules.property(in: plot.country))
        let clamped = min(max(floors, range.lowerBound), range.upperBound)
        var site = plot
        if plot.zoned == true && !plot.fits(kind, tuning: rules.property) { site.compact = true }
        let project = ConstructionProject(id: 0, owner: state.playerOwner, plot: site, kind: kind, scope: .newBuilding(floors: clamped), luxury: luxury, mode: mode, tuning: rules.property(in: plot.country))
        var quote = rules.quote(project)
        quote.permitWeeks = state.permitWeeks(quote.permitWeeks, city: plot.city, country: plot.country)
        return quote
    }

    func upgradeQuote(building ref: AssetRef, scope: ConstructionScope, luxury: Int?, mode: ConstructionMode) -> BuildQuote? {
        let rules = BuildRules(state: state, data: data)
        guard let building = state.building(ref) else { return nil }
        let target = luxury ?? building.luxury
        return ConstructionCompletion.upgradeProject(id: 0, for: building, scope: scope, luxury: target, mode: mode, tuning: rules.property(in: building.plot.country)).map { rules.quote($0) }
    }

    func buildCities() -> [BuildCityRead] {
        let code = state.homeCountryCode
        let cities = data.countries[code]?.cities ?? []
        return cities.filter { !$0.isExtra || $0.id == state.player.cityID }.map { BuildCityRead(id: $0.id, name: $0.name) }
    }

    var homeBuildCityID: String { state.player.cityID }

    func plotOffers(cityID: String, kind: BuildingKind) -> [PlotOfferRead] {
        let rules = BuildRules(state: state, data: data)
        let code = state.homeCountryCode
        guard let city = data.countries[code]?.cities.first(where: { $0.id == cityID }) else { return [] }
        let spec = rules.property.spec(for: kind)
        let landLeft = landRead()?.leftM2 ?? 0
        let size = max(state.wantedPlotSize(kind) ?? spec.plotSizeM2, spec.plotSizeM2)
        return BuildDistrictTemplates.all.map { template in
            let index = state.district(country: code, city: cityID, name: template.name)?.valueIndex ?? template.baseline
            let perM2 = PlotPricing.pricePerM2(cityPriceLevel: city.rent, districtIndex: index, landPriceFactor: spec.landPriceFactor, tuning: rules.property)
            return PlotOfferRead(district: template.name, valueIndex: index, sizeM2: size, price: (perM2 * size).rounded(), fitsLand: size <= landLeft)
        }
    }

    func rentForecast(building ref: AssetRef, rentPerUnit: Double) -> RentForecastRead? {
        let rules = BuildRules(state: state, data: data)
        guard let building = state.building(ref), rules.property.spec(for: building.kind).rentable else { return nil }
        let index = rules.districtIndex(of: building, state: state)
        let level = rules.cityRentLevel(country: building.plot.country, city: building.plot.city, data: data)
        let occupancy = TownTenants.targetOccupancy(building, rentPerUnit: rentPerUnit, districtIndex: index, cityRentLevel: level, tuning: rules.property)
        return RentForecastRead(occupancy: occupancy, monthlyIncome: rentPerUnit * Double(TownTenants.units(building, tuning: rules.property)) * occupancy)
    }

    func buyPlotRefusal(cityID: String, district: String, kind: BuildingKind) -> BuildRefusal? {
        var copy = self
        if case .failure(let why) = copy.buyPlot(cityID: cityID, district: district, intendedKind: kind) { return why }
        return nil
    }

    func startBuildRefusal(plot: AssetRef, kind: BuildingKind, floors: Int, luxury: Int, mode: ConstructionMode) -> BuildRefusal? {
        var copy = self
        if case .failure(let why) = copy.startBuild(plot: plot, kind: kind, floors: floors, luxury: luxury, mode: mode) { return why }
        return nil
    }

    func upgradeRefusal(building: AssetRef, scope: ConstructionScope, luxury: Int?, mode: ConstructionMode) -> BuildRefusal? {
        var copy = self
        if case .failure(let why) = copy.upgradeBuilding(building, scope: scope, luxury: luxury, mode: mode) { return why }
        return nil
    }

    func productionRecipes(building ref: AssetRef) -> [RecipeRead] {
        let rules = BuildRules(state: state, data: data)
        let site = state.productionSite(ref)
        guard let country = site?.countryCode ?? state.building(ref).flatMap({ [.factory, .farm].contains($0.kind) ? $0.plot.country : nil }) else { return [] }
        let grows = site?.isFarm ?? (state.building(ref)?.kind == .farm)
        return rules.production.recipes
            .filter { !$0.isExternal && (!$0.isExtraction || grows) }
            .sorted { ($0.chain, $0.step) < ($1.chain, $1.step) }
            .map { rules.recipeRead($0, state, countryCode: country, countries: data.countries) }
    }

    func productionWorkers(line lineID: Int) -> [ProductionWorkerRead] {
        guard let line = state.productionLine(lineID), let business = state.businessUsing(line.buildingRef) else { return [] }
        return state.staff(ofBusiness: business).sorted { $0.id < $1.id }.map { member in
            ProductionWorkerRead(id: member.id, name: state.people[member.id]?.name ?? member.str("name", "Worker"), lineID: member.int(ProductionWorkerDetail.line) == 0 ? nil : member.int(ProductionWorkerDetail.line))
        }
    }

    func buildBusinessChoices() -> [BuildBusinessChoice] {
        state.liveCompanies.map { BuildBusinessChoice(id: $0.id, name: $0.name) }
    }
}
