import Foundation
import GameCore
import Countries
import PlayerMarket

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

public struct ExportLine: Equatable, Sendable {
    public var good: GoodID
    public var from: String
    public var to: String
    public var units: Double
    public var building: Int?

    public init(good: GoodID, from: String, to: String, units: Double, building: Int? = nil) {
        self.good = good
        self.from = from
        self.to = to
        self.units = units
        self.building = building
    }

    var json: JSONValue {
        var row: [String: JSONValue] = ["good": .string(good.rawValue), "from": .string(from), "to": .string(to), "units": .number(units)]
        if let building { row["building"] = .number(Double(building)) }
        return .object(row)
    }

    public init(json j: JSONValue) {
        self.init(good: GoodID(rawValue: j["good"].string), from: j["from"].string, to: j["to"].string, units: j["units"].double, building: j["building"] == .null ? nil : j["building"].int)
    }
}

public struct ExportShipment: Equatable, Sendable {
    public struct Maker: Equatable, Sendable {
        public var id: Int
        public var units: Double
        public var cost: Double

        public init(id: Int, units: Double, cost: Double) {
            self.id = id
            self.units = units
            self.cost = cost
        }
    }

    public var ref: String
    public var good: GoodID
    public var from: String
    public var to: String
    public var units: Double
    public var cost: Double
    public var expected: Double
    public var days: Int
    public var arrivesAt: Double
    public var makers: [Maker]
    public var automatic: Bool

    public init(ref: String, good: GoodID, from: String, to: String, units: Double, cost: Double, expected: Double, days: Int, arrivesAt: Double, makers: [Maker], automatic: Bool) {
        self.ref = ref
        self.good = good
        self.from = from
        self.to = to
        self.units = units
        self.cost = cost
        self.expected = expected
        self.days = days
        self.arrivesAt = arrivesAt
        self.makers = makers
        self.automatic = automatic
    }

    var json: JSONValue {
        .object(["ref": .string(ref), "good": .string(good.rawValue), "from": .string(from), "to": .string(to), "units": .number(units), "cost": .number(cost),
                 "expected": .number(expected), "days": .number(Double(days)), "at": .number(arrivesAt), "auto": .bool(automatic),
                 "makers": .array(makers.map { .object(["id": .number(Double($0.id)), "units": .number($0.units), "cost": .number($0.cost)]) })])
    }

    init(json j: JSONValue) {
        self.init(ref: j["ref"].string, good: GoodID(rawValue: j["good"].string), from: j["from"].string, to: j["to"].string, units: j["units"].double, cost: j["cost"].double,
                  expected: j["expected"].double, days: j["days"].int, arrivesAt: j["at"].double,
                  makers: j["makers"].array.map { Maker(id: $0["id"].int, units: $0["units"].double, cost: $0["cost"].double) }, automatic: j["auto"].bool)
    }
}

public struct ExportRequest: Equatable, Sendable {
    public var id: String
    public var lines: [ExportLine]

    public init(id: String, lines: [ExportLine]) {
        self.id = id
        self.lines = lines
    }
}

public struct ImportOffer: Equatable, Sendable {
    public var from: String
    public var price: Double
    public var freight: Double
    public var duty: Double
    public var days: Int

    public var landed: Double { price + freight + duty }

    public init(json j: JSONValue) {
        from = j["from"].string
        price = j["price"].double
        freight = j["freight"].double
        duty = j["duty"].double
        days = j["days"].int
    }
}

public enum TradeRoutes {
    public static var rules: TradeRules { GoodsMarket.rules.trade }

    static let serverKey = "exq"
    static let importKey = "imq"
    static let homeOnlyKey = "aho"
    static let soldKey = "exs"
    static let pendingKey = "exp"
    static let shipmentKey = "exw"
    public static let secondsPerDay = 86_400.0

    public static func shipments(_ s: GameState) -> [ExportShipment] { (s.rest[shipmentKey]?.array ?? []).map { ExportShipment(json: $0) } }

    public static func setShipments(_ s: inout GameState, _ list: [ExportShipment]) {
        s.rest[shipmentKey] = list.isEmpty ? nil : .array(list.map(\.json))
    }

    public static func costAtSea(_ s: GameState) -> Double { shipments(s).reduce(0) { $0 + $1.cost } }

    public static func daysLeft(arrivesAt: Double, now: Double) -> Int { max(0, Int(saturating: ((arrivesAt - now) / secondsPerDay).rounded(.up))) }

    public static var table: GoodsTariff {
        GoodsTariff(goods: [:], freightPerCubicMetre: rules.freightPerCubicMetre, handling: rules.handling, duty: rules.duty, nearDutyFactor: rules.nearDutyFactor, days: rules.days)
    }

    public static func quote(to: String, price: Double, volume: Double, priceClass: String, distance: String, room: Double) -> ExportQuote {
        ExportQuote(to: to, price: price, freight: table.freight(volume: volume, price: price, distance: distance), duty: table.customs(priceClass: priceClass, price: price, distance: distance),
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

    public static func applyImports(_ s: inout GameState, quotes: JSONValue) {
        guard quotes["to"].string != "" else { return }
        s.rest[importKey] = quotes
    }

    public static func imports(_ s: GameState, _ good: GoodID, to: String) -> [ImportOffer] {
        guard let store = s.rest[importKey], store["to"].string == to else { return [] }
        return store["goods"][good.rawValue].array.map { ImportOffer(json: $0) }.filter { $0.price > 0 && $0.from != to }
            .sorted { ($0.landed, $0.from) < ($1.landed, $1.from) }
    }

    public static func sold(_ s: GameState, _ good: GoodID, to: String) -> Double {
        s.rest[soldKey]?[good.rawValue + "|" + to].double ?? 0
    }

    public static func record(_ s: inout GameState, _ good: GoodID, to: String, units: Double) {
        var store = s.rest[soldKey]?.object ?? [:]
        let name = good.rawValue + "|" + to
        store[name] = .number((store[name]?.double ?? 0) + units)
        s.rest[soldKey] = .object(store)
    }

    public static func newWeek(_ s: inout GameState) { s.rest[soldKey] = nil }

    public static func clearQuotes(_ s: inout GameState) {
        s.rest[serverKey] = nil
        s.rest[importKey] = nil
    }

    public static func pending(_ s: GameState) -> ExportRequest? {
        guard let store = s.rest[pendingKey], !store["request"].string.isEmpty else { return nil }
        return ExportRequest(id: store["request"].string, lines: store["lines"].array.map { ExportLine(json: $0) })
    }

    public static func setPending(_ s: inout GameState, _ request: ExportRequest?) {
        s.rest[pendingKey] = request.map { .object(["request": .string($0.id), "lines": .array($0.lines.map(\.json))]) }
    }

    public static func reserved(_ s: GameState, _ good: GoodID, from: String? = nil, building: Int? = nil) -> Double {
        (pending(s)?.lines ?? []).filter { $0.good == good && (from == nil || $0.from == from) && (building == nil || $0.building == building) }
            .reduce(0) { $0 + $1.units }
    }
}
