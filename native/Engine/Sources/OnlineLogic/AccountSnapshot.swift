import Foundation

public struct AccountHolding: Codable, Equatable, Sendable {
    public var kind: String
    public var id: Int
    public var good: String?
    public var quantity: Int
    public var value: Double
    public var assets: Double?
    public var debts: Double?
    public var earnings: Double?
    public var model: String?

    public init(kind: String, id: Int, good: String? = nil, quantity: Int = 1, value: Double = 0, assets: Double? = nil, debts: Double? = nil, earnings: Double? = nil, model: String? = nil) {
        self.model = model
        self.assets = assets
        self.debts = debts
        self.earnings = earnings
        self.kind = kind
        self.id = id
        self.good = good
        self.quantity = quantity
        self.value = value
    }
}

public struct AccountSnapshot: Codable, Equatable, Sendable {
    public static let holdingLimit = 3000
    public static let graceWeekLimit = 4

    public var currency: String
    public var cash: Double
    public var netWorth: Double
    public var loanTotal: Double
    public var loanCount: Int
    public var taxOwed: Double
    public var wageShortfall: Double
    public var graceWeek: Int
    public var gameWeek: Int
    public var holdings: [AccountHolding]
    public var walletBooked: Double
    public var ack: Int

    public init(currency: String, cash: Double, netWorth: Double, loanTotal: Double = 0, loanCount: Int = 0, taxOwed: Double = 0,
                wageShortfall: Double = 0, graceWeek: Int = 0, gameWeek: Int, holdings: [AccountHolding] = [], walletBooked: Double = 0, ack: Int = 0) {
        self.currency = currency
        self.cash = cash
        self.netWorth = netWorth
        self.loanTotal = loanTotal
        self.loanCount = loanCount
        self.taxOwed = taxOwed
        self.wageShortfall = wageShortfall
        self.graceWeek = graceWeek
        self.gameWeek = gameWeek
        self.holdings = holdings
        self.walletBooked = walletBooked
        self.ack = ack
    }

    public func cashCorrection(serverCash: Double) -> Double { serverCash - cash - walletBooked }
}

public enum AccountSyncWire {
    public static func account(_ s: AccountSnapshot) -> [String: JSONScalar] {
        [
            "currency": .string(s.currency),
            "cash": .number(s.cash),
            "netWorth": .number(s.netWorth),
            "loanTotal": .number(s.loanTotal),
            "loanCount": .number(Double(s.loanCount)),
            "taxOwed": .number(s.taxOwed),
            "wageShortfall": .number(s.wageShortfall),
            "graceWeek": .number(Double(s.graceWeek)),
            "gameWeek": .number(Double(s.gameWeek)),
            "ack": .number(Double(s.ack))
        ]
    }

    public static func holdings(_ s: AccountSnapshot) -> [[String: JSONScalar]] {
        s.holdings.map { h in
            var row: [String: JSONScalar] = ["kind": .string(h.kind), "id": .number(Double(h.id)), "quantity": .number(Double(h.quantity)), "value": .number(h.value)]
            if let good = h.good { row["good"] = .string(good) }
            if let model = h.model { row["model"] = .string(model) }
            if let assets = h.assets { row["assets"] = .number(assets) }
            if let debts = h.debts { row["debts"] = .number(debts) }
            if let earnings = h.earnings { row["earnings"] = .number(earnings) }
            return row
        }
    }
}
