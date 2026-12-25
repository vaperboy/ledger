import Foundation

public struct CompanyEnd: Equatable, Sendable {
    public enum Kind: String, Sendable { case sold, seizedByBank, closed, shutDown }

    public struct Bill: Equatable, Sendable {
        public var things: Double
        public var loans: Double
        public var bills: Double
        public var others: Double
        public var paid: Double
        public var fromAccount: Double

        public init(things: Double, loans: Double, bills: Double, others: Double, paid: Double, fromAccount: Double) {
            self.things = things
            self.loans = loans
            self.bills = bills
            self.others = others
            self.paid = paid
            self.fromAccount = fromAccount
        }
    }

    public var kind: Kind
    public var week: Int
    public var day: Int
    public var weeksOwned: Int
    public var staff: Int
    public var earned: Double?
    public var price: Double?
    public var buyer: String = ""
    public var bill: Bill?
    public var found: String = ""
    public var fine: Double?
    public var tradeBanWeeks: Int?
    public var officeBanWeeks: Int?

    public static let rawKey = "end"
    public static let boughtKey = "boughtDay"

    public init(_ s: GameState, _ co: Company, kind: Kind) {
        self.kind = kind
        week = s.week
        day = s.day
        let bought: JSONValue = co.value(Self.boughtKey)
        let since: Int = bought.isNull ? co.foundedWeek : bought.int / 7
        weeksOwned = max(0, s.week - since)
        staff = s.staff(of: co).count
        let books: [String: Double] = co.activity.total
        earned = bought.isNull && (books["rev"] ?? 0) > 0 ? PeriodTotals.profit(books) * co.ownership / 100 : nil
    }

    init?(json: JSONValue) {
        guard !json.isNull, let kind = Kind(rawValue: json["k"].string) else { return nil }
        self.kind = kind
        week = json["w"].int
        day = json["d"].int
        weeksOwned = json["own"].int
        staff = json["staff"].int
        earned = json["earned"].isNull ? nil : json["earned"].double
        price = json["price"].isNull ? nil : json["price"].double
        buyer = json["buyer"].string
        let b: JSONValue = json["bill"]
        bill = b.isNull ? nil : Bill(things: b["things"].double, loans: b["loans"].double, bills: b["bills"].double,
                                     others: b["others"].double, paid: b["paid"].double, fromAccount: b["account"].double)
        found = json["found"].string
        fine = json["fine"].isNull ? nil : json["fine"].double
        tradeBanWeeks = json["trade"].isNull ? nil : json["trade"].int
        officeBanWeeks = json["office"].isNull ? nil : json["office"].int
    }

    var json: JSONValue {
        var o: [String: JSONValue] = ["k": .string(kind.rawValue), "w": .number(Double(week)), "d": .number(Double(day)),
                                      "own": .number(Double(weeksOwned)), "staff": .number(Double(staff))]
        if let earned { o["earned"] = .number(earned) }
        if let price { o["price"] = .number(price) }
        if !buyer.isEmpty { o["buyer"] = .string(buyer) }
        if let bill {
            o["bill"] = .object(["things": .number(bill.things), "loans": .number(bill.loans), "bills": .number(bill.bills),
                                 "others": .number(bill.others), "paid": .number(bill.paid), "account": .number(bill.fromAccount)])
        }
        if !found.isEmpty { o["found"] = .string(found) }
        if let fine { o["fine"] = .number(fine) }
        if let tradeBanWeeks { o["trade"] = .number(Double(tradeBanWeeks)) }
        if let officeBanWeeks { o["office"] = .number(Double(officeBanWeeks)) }
        return .object(o)
    }
}

public enum ClosedReason: Equatable, Sendable {
    case owner, nobodyWorks, authorities
    case incident(String)
}

extension Company {
    static let closedWhyKey = "closeWhy"

    public var end: CompanyEnd? {
        get { CompanyEnd(json: value(CompanyEnd.rawKey)) }
        set { raw[CompanyEnd.rawKey] = newValue?.json }
    }

    public var closedReason: ClosedReason {
        if flag(CompanyKey.idle) { return .nobodyWorks }
        let why: String = str(Self.closedWhyKey)
        if why == "audit" { return .authorities }
        if why.hasPrefix("event:") { return .incident(String(why.dropFirst(6))) }
        return .owner
    }

    public mutating func noteClosedByOwner() { set(Self.closedWhyKey, "owner") }
    public mutating func noteClosedByAuthorities() { set(Self.closedWhyKey, "audit") }
    public mutating func noteClosedByIncident(_ id: String) { set(Self.closedWhyKey, "event:" + id) }
}
