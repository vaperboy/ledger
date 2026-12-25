import Foundation
import GameCore

public struct ResearchFacts: Equatable, Sendable {
    public struct Item: Equatable, Sendable {
        public var name: String
        public var change: Double
    }

    public struct Rival: Equatable, Sendable {
        public var company: String
        public var owner: String
        public var size: String
        public var health: String
        public var change: Double
        public var cheap: Bool
    }

    public struct Product: Equatable, Sendable {
        public var name: String
        public var profit: Double
        public var isService: Bool
    }

    public var mine: Double = 0
    public var low: Double?
    public var high: Double?
    public var items: [Item] = []
    public var rivalCount: Int = 0
    public var rivals: [Rival] = []
    public var taken: Double = 0
    public var total: Double = 0
    public var season: Double = 0
    public var economy: Double = 0
    public var pressure: Double = 0
    public var takenNow: Double = 0
    public var takenLater: Double = 0
    public var products: [Product] = []

    public init() {}

    init?(json j: JSONValue) {
        guard !j.isNull else { return nil }
        mine = j["mine"].double
        low = j["low"].isNull ? nil : j["low"].double
        high = j["high"].isNull ? nil : j["high"].double
        items = j["items"].array.map { Item(name: $0["n"].string, change: $0["c"].double) }
        rivalCount = j["count"].int
        rivals = j["rivals"].array.map {
            Rival(company: $0["n"].string, owner: $0["o"].string, size: $0["s"].string, health: $0["h"].string, change: $0["c"].double, cheap: $0["ch"].bool)
        }
        taken = j["taken"].double
        total = j["total"].double
        season = j["season"].double
        economy = j["econ"].double
        pressure = j["press"].double
        takenNow = j["now"].double
        takenLater = j["later"].double
        products = j["products"].array.map { Product(name: $0["n"].string, profit: $0["p"].double, isService: $0["s"].bool) }
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["mine": .number(mine), "count": .number(Double(rivalCount)), "taken": .number(taken), "total": .number(total),
                                      "season": .number(season), "econ": .number(economy), "press": .number(pressure), "now": .number(takenNow), "later": .number(takenLater)]
        if let low { o["low"] = .number(low) }
        if let high { o["high"] = .number(high) }
        o["items"] = .array(items.map { .object(["n": .string($0.name), "c": .number($0.change)]) })
        o["rivals"] = .array(rivals.map {
            .object(["n": .string($0.company), "o": .string($0.owner), "s": .string($0.size), "h": .string($0.health), "c": .number($0.change), "ch": .bool($0.cheap)])
        })
        o["products"] = .array(products.map { .object(["n": .string($0.name), "p": .number($0.profit), "s": .bool($0.isService)]) })
        return .object(o)
    }
}
