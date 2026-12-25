import Foundation
import GameCore
import Countries
import Finance

public struct OnlineSettlement: Equatable, Sendable {
    public var id: String
    public var amount: Double
    public var currency: String
    public var kind: String
    public var label: String
    public var companyKey: String?
    public var units: Int?
    public var unitPrice: Double?
    public var meta: JSONValue
    public var accountAmount: Double

    public init(id: String, amount: Double, currency: String, kind: String, label: String = "", companyKey: String? = nil, units: Int? = nil, unitPrice: Double? = nil,
                meta: JSONValue = .null, accountAmount: Double = 0) {
        self.id = id; self.amount = amount; self.currency = currency; self.kind = kind; self.label = label
        self.companyKey = companyKey; self.units = units; self.unitPrice = unitPrice; self.meta = meta; self.accountAmount = accountAmount
    }
}

extension GameState {
    var bookedCompanyProfit: Double { companies.reduce(0) { $0 + PeriodTotals.profit($1.activity.total) } }

    public var ownGameCompanyEarnings: Double { bookedCompanyProfit - (rest[StateKey.earnedFromPlayers]?.double ?? 0) }
}

public enum OnlineSettlements {
    public static let memory = 5000

    public static func release(_ s: inout GameState, ids: [String]) {
        guard !ids.isEmpty else { return }
        let gone: Set<String> = Set(ids)
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["booked"] = .array(online["booked"].array.filter { (v: JSONValue) -> Bool in !gone.contains(v.string) })
        s.rest[StateKey.onlineSettlements] = online
    }

    public static func walletBooked(_ s: GameState) -> Double { (s.rest[StateKey.onlineSettlements] ?? .null)["wallet"].double }

    public static func setWalletBooked(_ s: inout GameState, _ value: Double) {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["wallet"] = .number(value.isFinite ? value : 0)
        s.rest[StateKey.onlineSettlements] = online
    }

    public static func acknowledgedSync(_ s: GameState) -> Int { (s.rest[StateKey.onlineSettlements] ?? .null)["sync"].int }

    public static func setAcknowledgedSync(_ s: inout GameState, _ value: Int) {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["sync"] = .number(Double(value))
        s.rest[StateKey.onlineSettlements] = online
    }

    public static let bookedWhenPaidByServer: Set<String> = [
        "market_sale", "pm_sale", "venture_stake", "venture_capital_call", "venture_dividend", "venture_exit", "venture_dissolved",
    ]

    public static func noteWalletMovement(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) {
        guard item.accountAmount.isFinite, item.accountAmount != 0 else { return }
        let home: String = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode).currencyCode
        setWalletBooked(&s, walletBooked(s) + item.accountAmount * serverRate(item.currency, data) / serverRate(home, data))
    }

    static func serverRate(_ currency: String, _ data: GameData) -> Double {
        data.countries.countries.first { (c: Country) -> Bool in c.currencyCode == currency }?.fx ?? 1
    }

    public static func companyID(fromKey key: String?) -> Int? {
        guard let key, key.hasPrefix("own.") else { return nil }
        return Int(key.dropFirst(4))
    }

    public static func isBooked(_ s: GameState, id: String) -> Bool {
        (s.rest[StateKey.onlineSettlements] ?? .null)["booked"].array.contains { (v: JSONValue) -> Bool in v.string == id }
    }

    public typealias Handler = (inout GameState, OnlineSettlement, Double) -> Bool

    @discardableResult
    public static func book(_ s: inout GameState, _ items: [OnlineSettlement], data: GameData, handler: Handler? = nil) -> [String] {
        var booked: [JSONValue] = (s.rest[StateKey.onlineSettlements] ?? .null)["booked"].array
        var seen: Set<String> = Set(booked.map { (v: JSONValue) -> String in v.string })
        var done: [String] = []
        for item in items {
            if !seen.contains(item.id) {
                let before = s.bookedCompanyProfit
                bookOne(&s, item, data: data, handler: handler)
                let fromPlayers = s.bookedCompanyProfit - before
                if fromPlayers > 0 { s.rest[StateKey.earnedFromPlayers] = .number((s.rest[StateKey.earnedFromPlayers]?.double ?? 0) + fromPlayers) }
                booked.append(.string(item.id))
                seen.insert(item.id)
            }
            done.append(item.id)
        }
        if booked.count > memory { booked.removeFirst(booked.count - memory) }
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["booked"] = .array(booked)
        s.rest[StateKey.onlineSettlements] = online
        return done
    }

    public static func rate(_ currency: String, _ s: GameState, _ data: GameData) -> Double {
        let country: Country = data.countries.countries.first { (c: Country) -> Bool in c.currencyCode == currency }
            ?? data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode)
        return Currency(country: country, rates: ExchangeRates(drift: s.exchangeRates.values)).rate
    }

    public static func gameRate(_ currency: String, _ s: GameState, _ data: GameData) -> Double {
        let home: String = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode).currencyCode
        return currency == home ? 1 : rate(currency, s, data)
    }

    private static func bookOne(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, handler: Handler?) {
        let paidByServer: Bool = item.amount == 0 && item.accountAmount != 0 && bookedWhenPaidByServer.contains(item.kind)
        let amount: Double = (paidByServer ? item.accountAmount : item.amount) * gameRate(item.currency, s, data)
        let cash: Double = s.cash
        defer { if paidByServer, s.cash != cash { noteWalletMovement(&s, item, data: data) } }
        if let handler, handler(&s, item, amount) { return }
        let company: Int? = companyID(fromKey: item.companyKey).flatMap { (id: Int) -> Int? in s.company(id)?.status == .open ? id : nil }
        if item.kind.hasPrefix("market_") {
            MarketSettlements.book(&s, item, amount: amount, data: data)
            return
        }
        guard amount.isFinite, amount != 0 else { return }
        Ledger.move(&s, amount, why: item.label.isEmpty ? "Online" : item.label)
    }
}
