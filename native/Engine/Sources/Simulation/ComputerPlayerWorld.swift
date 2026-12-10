import Foundation
import GameCore
import Countries
import Businesses
import ComputerPlayers
import PlayerMarket

public enum ComputerPlayerScope: String, Sendable {
    case full
    case homeCountry
    case none
}

extension GameState {
    var computerPlayerScope: ComputerPlayerScope {
        get { rest[StateKey.computerPlayerScope].flatMap { ComputerPlayerScope(rawValue: $0.string) } ?? .full }
        set { rest[StateKey.computerPlayerScope] = .string(newValue.rawValue) }
    }

    func computerProfiles(catalog: MarketCatalog) -> [ComputerPlayerProfile] {
        let all = ComputerPlayerSeeder.profiles(countryCodes: catalog.countryCodes, seed: seed)
        switch computerPlayerScope {
        case .full: return all
        case .homeCountry: return all.filter { $0.homeCountryCode == homeCountryCode }
        case .none: return []
        }
    }

    mutating func ensureComputerPlayers(world: inout MarketWorld, catalog: MarketCatalog) {
        guard !world.seeded else { return }
        world.seeded = true
        for profile in computerProfiles(catalog: catalog) {
            seedComputerPlayer(profile, world: &world, catalog: catalog)
        }
        world.computerCash[MarketFiller.owner.computerID] = ComputerPlayerStart.fillerCash * catalog.costIndex(homeCountryCode)
    }

    private mutating func seedComputerPlayer(_ profile: ComputerPlayerProfile, world: inout MarketWorld, catalog: MarketCatalog) {
        let owner = profile.owner
        let code = profile.homeCountryCode
        var random = HashedRandom("\(seed):cps:\(profile.id)")
        var stockValue = 0.0
        for good in catalog.essentialGoods {
            guard let base = catalog.goodBase(good, countryCode: code) else { continue }
            let target = max(1, catalog.weeklyDemand(good, countryCode: code)) * profile.temperament.stockCoverWeeks
            let unitCost = CentRounding.cents(base * 0.8)
            addMarketStock(owner: owner, good: good, quantity: target, unitCost: unitCost, countryCode: code)
            stockValue += Double(target) * unitCost
        }
        seedMachines(profile, random: &random, catalog: catalog)
        seedBuildings(profile, random: &random, catalog: catalog)
        world.computerCash[profile.id] = CentRounding.cents(ComputerPlayerStart.cash * catalog.costIndex(code) * catalog.inflation + stockValue * 0.5)
    }

    private mutating func seedMachines(_ profile: ComputerPlayerProfile, random: inout HashedRandom, catalog: MarketCatalog) {
        let trades = catalog.data.catalog.all.filter { $0.equipment.contains { $0.vehicleModels == nil && $0.cost > 0 } }
        let year = GameCalendar.year(week: week)
        for _ in 0..<ComputerPlayerStart.machines where !trades.isEmpty {
            let trade = trades[min(trades.count - 1, Int(random.next() * Double(trades.count)))]
            let machines = trade.equipment.filter { $0.vehicleModels == nil && $0.cost > 0 }
            let spec = machines[min(machines.count - 1, Int(random.next() * Double(machines.count)))]
            let age = Int(random.next() * 6)
            let key = ModelKey.equipment(trade: trade.id, equipmentID: spec.id)
            guard let base = catalog.modelBase(key, countryCode: profile.homeCountryCode) else { continue }
            let detail: [String: JSONValue] = [MarketHoldingDetail.model: .string(key), MachineDetail.line: .string(spec.id), MarketHoldingDetail.age: .number(Double(year - age)),
                                               MachineDetail.bookValue: .number(UsedPrice.fromBase(base, ageYears: age)), MachineDetail.machineCost: .number(base), "tc": .number(0.9), "u": 0]
            let ref = addHolding(.equipment, owner: profile.owner, detail: detail)
            setBuildingDetail(ref, MachineDetail.unit, .number(Double(ref.id)))
        }
        let models = catalog.data.catalog.tables.vehicles.keys.sorted()
        for _ in 0..<ComputerPlayerStart.vehicles where !models.isEmpty {
            let model = models[min(models.count - 1, Int(random.next() * Double(models.count)))]
            let age = Int(random.next() * 6)
            let key = ModelKey.vehicle(modelID: model)
            guard let base = catalog.modelBase(key, countryCode: profile.homeCountryCode) else { continue }
            let ref = addHolding(.vehicle, owner: profile.owner, detail: ["model": .string(model), MarketHoldingDetail.model: .string(key), MarketHoldingDetail.age: .number(Double(year - age)),
                                                                          "bv": .number(UsedPrice.fromBase(base, ageYears: age)), "cost": .number(base), "cond": 0.9])
            setBuildingDetail(ref, "id", .number(Double(ref.id)))
        }
    }

    private mutating func seedBuildings(_ profile: ComputerPlayerProfile, random: inout HashedRandom, catalog: MarketCatalog) {
        let kinds = catalog.data.catalog.tables.premises.filter { $0.value.pricePerM2 > 0 && $0.value.rentPerM2Year > 0 }.keys.sorted()
        guard let country = catalog.data.countries[profile.homeCountryCode], !kinds.isEmpty else { return }
        for n in 0..<ComputerPlayerStart.buildings {
            let kind = kinds[min(kinds.count - 1, Int(random.next() * Double(kinds.count)))]
            guard let premises = catalog.data.catalog.tables.premises[kind] else { continue }
            let m2 = max(15, (20 + random.next() * 100).rounded())
            let city = country.cities[min(country.cities.count - 1, Int(random.next() * Double(country.cities.count)))]
            let value = CentRounding.cents(m2 * premises.pricePerM2 * catalog.costIndex(profile.homeCountryCode) * catalog.inflation)
            let detail: [String: JSONValue] = [BuildingDetail.placeKind: .string(kind), BuildingDetail.squareMetres: .number(m2), BuildingDetail.city: .string(city.id),
                                               BuildingDetail.country: .string(profile.homeCountryCode), BuildingDetail.value: .number(value),
                                               BuildingDetail.title: .string("\(premises.name) \(n + 1), \(city.name)")]
            addHolding(.building, owner: profile.owner, detail: detail)
        }
    }
}

enum ComputerPlayerStart {
    static let cash = 4_000_000.0
    static let fillerCash = 1_000_000.0
    static let machines = 4
    static let vehicles = 2
    static let buildings = 3
}

extension OwnerRef {
    var computerID: String {
        if case .player(let id) = self { return id }
        return ""
    }
}
