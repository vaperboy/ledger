import Foundation

public struct BillKey: Hashable, Comparable, Sendable {
    public var kind: String
    public var business: Int

    public init(_ kind: String, business: Int) {
        self.kind = kind
        self.business = business
    }

    public static func < (a: BillKey, b: BillKey) -> Bool { (a.business, a.kind) < (b.business, b.kind) }
}

public struct PlayerBills: Equatable, Sendable {
    public var owed: [BillKey: Double] = [:]
    public var receivables: [Receivable] = []
    public var invoices: [JSONValue] = []
    public var invoiceCount = 0
    public var wageShortfalls: [Int: Double] = [:]
    public var unpaidMonths = 0
    public var weeksNegative = 0

    public init() {}

    init(json: JSONValue) {
        for line in json["owed"].array { owed[BillKey(line["k"].string, business: line["b"].int)] = line["a"].double }
        receivables = json["recv"].array.map { Receivable(raw: $0.object) }
        invoices = json["inv"].array
        invoiceCount = json["invN"].int
        for line in json["short"].array { wageShortfalls[line["b"].int] = line["a"].double }
        unpaidMonths = json["unpaid"].int
        weeksNegative = json["negW"].int
    }

    var json: JSONValue {
        let owedLines: [JSONValue] = owed.keys.sorted().map { .object(["k": .string($0.kind), "b": .number(Double($0.business)), "a": .number(owed[$0] ?? 0)]) }
        let shortLines: [JSONValue] = wageShortfalls.keys.sorted().map { .object(["b": .number(Double($0)), "a": .number(wageShortfalls[$0] ?? 0)]) }
        return .object(["owed": .array(owedLines), "recv": .array(receivables.map { .object($0.raw) }), "inv": .array(invoices),
                        "invN": .number(Double(invoiceCount)), "short": .array(shortLines), "unpaid": .number(Double(unpaidMonths)), "negW": .number(Double(weeksNegative))])
    }

    public func owed(_ kind: String, by business: Int) -> Double { owed[BillKey(kind, business: business)] ?? 0 }

    public mutating func set(_ kind: String, by business: Int, _ amount: Double) {
        let key = BillKey(kind, business: business)
        if abs(amount) < 1e-9 { owed.removeValue(forKey: key) } else { owed[key] = amount }
    }

    public mutating func add(_ kind: String, by business: Int, _ amount: Double) {
        set(kind, by: business, owed(kind, by: business) + amount)
    }

    public func owed(by business: Int) -> [String: Double] {
        var out: [String: Double] = [:]
        for (key, amount) in owed where key.business == business { out[key.kind] = amount }
        return out
    }

    public func totalOwed(by business: Int) -> Double { owed(by: business).values.reduce(0, +) }

    public var totalOwed: Double { owed.values.reduce(0, +) }

    public mutating func clear(business: Int) {
        replaceOwed(by: business, with: [:])
        receivables.removeAll { $0.business == business }
        wageShortfalls.removeValue(forKey: business)
    }
}

extension PlayerBills {
    public mutating func settle(_ kind: String, by business: Int, _ amount: Double, below dust: Double = 0) {
        let left = max(0, owed(kind, by: business) - amount)
        set(kind, by: business, left < dust ? 0 : left)
    }
}

extension PlayerBills {
    public mutating func replaceOwed(by business: Int, with kinds: [String: Double]) {
        for key in owed.keys where key.business == business { owed.removeValue(forKey: key) }
        for (kind, amount) in kinds { set(kind, by: business, amount) }
    }
}
