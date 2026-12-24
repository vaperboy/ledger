import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Property
import Production
@testable import Simulation

enum BuildTestSupport {
    static func engine(seed: Int = 7, cash: Double = 20_000_000_000) throws -> GameEngine {
        var e = try GameEngine.newTestGame(countryCode: "UK", playerName: "T", seed: seed)
        e.update { s, _, _ in
            Ledger.move(&s, cash, why: "Test funds")
            s.rest["ldr"] = nil
        }
        return e
    }

    static func cityID(_ e: GameEngine) -> String { e.state.player.cityID }

    static func rules(_ e: GameEngine) -> BuildRules { BuildRules(state: e.state, data: e.data) }

    static func week(_ e: inout GameEngine, count: Int = 1) {
        for _ in 0..<count {
            e.update { s, d, _ in
                s.week += 1
                BuildWeek.run(&s, data: d)
            }
        }
    }

    static func month(_ e: inout GameEngine) {
        e.update { s, d, _ in BuildWeek.monthly(&s, data: d) }
    }

    @discardableResult
    static func addBuilding(_ e: inout GameEngine, kind: BuildingKind, floors: Int = 1, luxury: Int = 1, insured: Bool = false, district: String = "Centre", condition: Double = 100) -> AssetRef {
        var ref = AssetRef(kind: .building, id: 0)
        let rules = rules(e)
        let city = cityID(e)
        e.update { s, _, _ in
            s.ensureDistricts(country: s.homeCountryCode, city: city)
            let d = s.district(country: s.homeCountryCode, city: city, name: district)!
            let spec = rules.property.spec(for: kind)
            let plot = PlotPricing.plot(id: s.makeID(), country: s.homeCountryCode, city: city, district: d, sizeM2: spec.plotSizeM2, cityPriceLevel: 1, landPriceFactor: spec.landPriceFactor, tuning: rules.property)
            let building = Building(id: s.makeID(), owner: s.playerOwner, kind: kind, plot: plot, floors: floors, luxury: luxury, buildCost: 5_000_000, condition: condition, insured: insured)
            s.writeBuilding(building, value: BuildingValuation.value(building, districtIndex: d.valueIndex, tuning: rules.property).total)
            ref = building.assetRef
        }
        return ref
    }

    static func hireBuilders(_ e: inout GameEngine, count: Int) -> [Int] {
        (0..<count).map { e.hireBuilder(name: "Builder \($0)") }
    }

    static func stock(_ e: inout GameEngine, _ good: GoodID, _ quantity: Int) {
        e.update { s, data, _ in
            let price = MarketCatalog(state: s, data: data).goodBase(good, countryCode: s.homeCountryCode) ?? 0
            Payments.playerPays(&s, price * Double(quantity), label: "Imports")
            s.addMarketStock(owner: s.playerOwner, good: good, quantity: quantity, unitCost: price, countryCode: s.homeCountryCode)
        }
    }

    static func stockYard(_ e: inout GameEngine, materials: [GoodID: Int]) {
        for (good, quantity) in materials.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            stock(&e, good, quantity)
        }
    }

    static func gapsAreEmpty(_ e: GameEngine) -> Bool { Ledger.gaps(e.state).isEmpty }
}

extension GameEngine {
    @discardableResult
    mutating func placeStock(good: GoodID, quantity: Double, building: AssetRef? = nil) -> Result<Double, BuildRefusal> {
        let rules = BuildRules(state: state, data: data)
        var result: Result<Double, BuildRefusal> = .failure(.notAStorageBuilding)
        update { s, _, _ in
            guard let info = rules.production.good(good), quantity > 0 else { return result = .failure(.unknownGood) }
            var warehouse: Warehouse
            if let building {
                guard let store = s.storageBuilding(building) else { return }
                warehouse = s.warehouse(of: store, tuning: rules.property)
            } else {
                guard info.construction else { return }
                warehouse = s.yardWarehouse()
            }
            let added = warehouse.adding(StockMovement(good: good, quantity: quantity, unitCost: info.basePrice), week: s.week, catalogue: rules.production)
            guard added.rejected < 0.000001 else { return result = .failure(.notEnoughRoom) }
            let cost = quantity * info.basePrice
            guard s.cash >= cost else { return result = .failure(.notEnoughCash) }
            Payments.playerPays(&s, cost, label: "Imports")
            s.store(added.warehouse)
            result = .success(cost)
        }
        return result
    }
}
