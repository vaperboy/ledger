import Foundation
import GameCore
import Countries

public struct TradeRules: Codable, Equatable, Sendable {
    public var freightPerCubicMetre: [String: Double]
    public var handling: Double
    public var duty: [String: Double]
    public var nearDutyFactor: Double
    public var days: [String: Int]
    public var roomShare: Double
    public var worthSelling: Double
    public var warehouseSaving: Double
}

public struct ExportQuote: Equatable, Sendable {
    public var to: String
    public var price: Double
    public var freight: Double
    public var duty: Double
    public var days: Int
    public var room: Double

    public var net: Double { price - freight - duty }

    public init(to: String, price: Double, freight: Double, duty: Double, days: Int, room: Double) {
        self.to = to
        self.price = price
        self.freight = freight
        self.duty = duty
        self.days = days
        self.room = room
    }

    public init(json j: JSONValue) {
        self.init(to: j["to"].string, price: j["price"].double, freight: j["freight"].double, duty: j["duty"].double, days: j["days"].int, room: j["room"].double)
    }
}

public enum TradeRoutes {
    public static var rules: TradeRules { GoodsMarket.rules.trade }

    static let serverKey = "exq"
    static let homeOnlyKey = "aho"
    static let soldKey = "exs"
    static let reportKey = "exr"

    public static func freight(volume: Double, price: Double, distance: String) -> Double {
        volume * (rules.freightPerCubicMetre[distance] ?? 0) + price * rules.handling
    }

    public static func duty(priceClass: String, price: Double, distance: String) -> Double {
        price * (rules.duty[priceClass] ?? 0) * (distance == "near" ? rules.nearDutyFactor : 1)
    }

    public static func quote(to: String, price: Double, volume: Double, priceClass: String, distance: String, room: Double) -> ExportQuote {
        ExportQuote(to: to, price: price, freight: freight(volume: volume, price: price, distance: distance), duty: duty(priceClass: priceClass, price: price, distance: distance),
                    days: rules.days[distance] ?? 5, room: room)
    }

    public static func sellsAbroad(_ s: GameState, _ good: GoodID) -> Bool {
        !(s.rest[homeOnlyKey]?.array ?? []).contains { $0.string == good.rawValue }
    }

    public static func setSellsAbroad(_ s: inout GameState, _ good: GoodID, _ abroad: Bool) {
        var goods = Set((s.rest[homeOnlyKey]?.array ?? []).map(\.string))
        if abroad { goods.remove(good.rawValue) } else { goods.insert(good.rawValue) }
        s.rest[homeOnlyKey] = goods.isEmpty ? nil : .array(goods.sorted().map { .string($0) })
    }

    public static func apply(_ s: inout GameState, quotes: JSONValue) {
        guard !quotes["goods"].object.isEmpty || quotes["from"].string != "" else { return }
        s.rest[serverKey] = quotes
    }

    public static func serverQuotes(_ s: GameState, _ good: GoodID, from: String) -> [ExportQuote]? {
        guard let store = s.rest[serverKey], store["from"].string == from else { return nil }
        return store["goods"][good.rawValue].array.map { ExportQuote(json: $0) }
    }

    public static func sold(_ s: GameState, _ good: GoodID, to: String) -> Double {
        s.rest[soldKey]?[good.rawValue + "|" + to].double ?? 0
    }

    public static func record(_ s: inout GameState, _ good: GoodID, from: String, to: String, units: Double) {
        var store = s.rest[soldKey]?.object ?? [:]
        let name = good.rawValue + "|" + to
        store[name] = .number((store[name]?.double ?? 0) + units)
        s.rest[soldKey] = .object(store)
        guard SharedEconomy.isShared(s) else { return }
        var lines = s.rest[reportKey]?.object ?? [:]
        let line = good.rawValue + "|" + from + "|" + to
        lines[line] = .number((lines[line]?.double ?? 0) + units)
        s.rest[reportKey] = .object(lines)
    }

    public static func newWeek(_ s: inout GameState) { s.rest[soldKey] = nil }

    public static func unreported(_ s: GameState) -> [(good: String, from: String, to: String, units: Double)] {
        (s.rest[reportKey]?.object ?? [:]).sorted { $0.key < $1.key }.compactMap { name, units in
            let parts = name.split(separator: "|").map(String.init)
            return parts.count == 3 ? (parts[0], parts[1], parts[2], units.double) : nil
        }
    }

    public static func markReported(_ s: inout GameState) { s.rest[reportKey] = nil }
}
