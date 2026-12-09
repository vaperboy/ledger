import Foundation

public struct Receivable: JSONRecord {
    public var raw: [String: JSONValue]
    public init(raw: [String: JSONValue]) { self.raw = raw }
    public init(amount: Double, dueWeek: Int, willDefault: Bool, business: Int) {
        self.raw = ["a": .number(amount), "due": .number(Double(dueWeek)), "bad": .bool(willDefault), "biz": .number(Double(business))]
    }
    public var amount: Double { get { num("a") } set { set("a", newValue) } }
    public var dueWeek: Int { get { int("due") } set { set("due", newValue) } }
    public var willDefault: Bool { get { flag("bad") } set { set("bad", newValue) } }
    public var business: Int { get { int("biz") } set { set("biz", newValue) } }
}

extension PlayerBills {
    public func receivables(of business: Int) -> [Receivable] { receivables.filter { $0.business == business } }

    public mutating func setReceivables(_ list: [Receivable], of business: Int) {
        receivables.removeAll { $0.business == business }
        receivables.append(contentsOf: list.map { var r = $0; r.business = business; return r })
    }

    public func totalReceivable(of business: Int) -> Double { receivables(of: business).reduce(0) { $0 + $1.amount } }

    public var totalReceivable: Double { receivables.reduce(0) { $0 + $1.amount } }
}
