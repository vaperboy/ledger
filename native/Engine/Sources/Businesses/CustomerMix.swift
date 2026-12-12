import Foundation
import GameCore
import Production

public enum CustomerMix {
    public enum Kind: Equatable, Sendable { case consumers, businesses, mixed }

    public struct Week: Equatable, Sendable {
        public var week: Int
        public var consumers: Double
        public var businesses: Double
    }

    static let minimumConsumerShare = 0.75
    static let businessOnlyShare = 0.9
    static let consumerOnlyShare = 0.05
    static let historyWeeks = 26
    static let key = "mix"

    public static func kind(_ bd: Trade) -> Kind {
        let share = bd.businessShare
        if share >= businessOnlyShare && (bd.family == "prod" || bd.id == "wholesale") { return .businesses }
        if share <= consumerOnlyShare { return .consumers }
        return .mixed
    }

    public static func consumerShare(_ bd: Trade) -> Double {
        if bd.family == "project" { return 1 }
        switch kind(bd) {
        case .consumers: return 1
        case .businesses: return sellsLeftoversToTheTown(bd) ? 1 : 0
        case .mixed: return max(minimumConsumerShare, 1 - bd.businessShare)
        }
    }

    public static let townPriceShare = TownWholesale.priceShare

    public static func sellsLeftoversToTheTown(_ bd: Trade) -> Bool { bd.family == "prod" && kind(bd) == .businesses }

    public static func townPriceFactor(_ bd: Trade) -> Double { sellsLeftoversToTheTown(bd) ? townPriceShare : 1 }

    public static func sellsToBusinesses(_ bd: Trade) -> Bool { kind(bd) != .consumers }

    public static func invoicedShare(_ bd: Trade) -> Double { bd.family == "project" ? bd.businessShare : 0 }

    static func addBusiness(_ s: inout GameState, companyID: Int, _ amount: Double) {
        guard amount > 0, let i = s.companyIndex(companyID) else { return }
        var m = s.companies[i].value(key)
        if m.isNull { m = .object([:]) }
        m["b"] = .number(m["b"].double + amount)
        s.companies[i].set(key, m)
    }

    static func closeWeek(_ s: inout GameState, _ i: Int, _ bd: Trade) {
        let co = s.companies[i]
        let total = max(0, co.activity.week["rev"] ?? 0)
        var m = co.value(key)
        if m.isNull { m = .object([:]) }
        let real = co.lastWeek.accountRevenue + m["b"].double
        let business = bd.family == "project" || kind(bd) == .businesses ? total : min(total, real)
        var history = m["h"].array
        history.append(.object(["w": .number(Double(s.week)), "c": .number(total - business), "b": .number(business)]))
        m["h"] = .array(Array(history.suffix(historyWeeks)))
        m["b"] = .number(0)
        s.companies[i].set(key, m)
    }

    public static func weeks(_ co: Company) -> [Week] {
        co.value(key)["h"].array.map { Week(week: $0["w"].int, consumers: $0["c"].double, businesses: $0["b"].double) }
    }
}
