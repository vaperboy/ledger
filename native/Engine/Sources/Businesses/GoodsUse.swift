import Foundation
import GameCore
import Production

public enum GoodsUse {
    public struct Weight: Equatable, Sendable {
        public var good: GoodID
        public var weight: Double
    }

    public struct Plan: Equatable, Sendable {
        public var share: Double
        public var weights: [Weight]
    }

    static let table: [String: Plan] = {
        guard let url = Bundle.module.url(forResource: "goods_use", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: raw) else { return [:] }
        return json["trades"].object.mapValues { entry in
            Plan(share: entry["share"].double,
                 weights: entry["goods"].object.map { Weight(good: GoodID(rawValue: $0.key), weight: $0.value.double) }.sorted { $0.good.rawValue < $1.good.rawValue })
        }
    }()

    public static let catalogue: ProductionCatalogue? = try? ProductionCatalogue.bundled()

    public static func plan(_ tradeID: String) -> Plan? { table[tradeID] }

    public static var tradeIDs: [String] { table.keys.sorted() }

    public static func referencePrice(_ good: GoodID, costIndex: Double, inflation: Double) -> Double {
        (catalogue?.good(good)?.basePrice ?? 0) * costIndex * inflation
    }

    public static func unitPrice(_ good: GoodID, _ co: Company, _ w: World) -> Double {
        referencePrice(good, costIndex: w.country(co).costIndex, inflation: w.inflationIndex)
    }
}
