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

    static func stockYard(_ e: inout GameEngine, materials: [GoodID: Int]) {
        for (good, quantity) in materials.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            _ = e.buyStockFromTown(good: good, quantity: Double(quantity))
        }
    }

    static func gapsAreEmpty(_ e: GameEngine) -> Bool { Ledger.gaps(e.state).isEmpty }
}
