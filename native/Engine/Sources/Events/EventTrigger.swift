import Foundation
import GameCore
import Businesses

public struct EventTrigger: Sendable {
    public var families: Set<String> = []
    public var trades: Set<String> = []
    public var excludedTrades: Set<String> = []
    public var countries: Set<String> = []
    public var needsGoods = false
    public var minimumBusinessShare = 0.0
    public var needsPremises = false

    public init() {}

    init(json e: JSONValue) {
        func set(_ k: String) -> Set<String> { Set(e[k].array.map { $0.string }) }
        families = set("fam")
        trades = set("tr")
        excludedTrades = set("notTr")
        countries = set("cc")
        needsGoods = e["goods"].bool
        if case .bool(let b) = e["b2b"] { minimumBusinessShare = b ? 0.3 : 0 } else { minimumBusinessShare = e["b2b"].double }
        needsPremises = e["prem"].bool
    }

    public func matches(trade bd: Trade, country cc: String? = nil) -> Bool {
        if !families.isEmpty && !families.contains(bd.family) { return false }
        if !trades.isEmpty && !trades.contains(bd.id) { return false }
        if excludedTrades.contains(bd.id) { return false }
        if let cc, !countries.isEmpty, !countries.contains(cc) { return false }
        if needsGoods && bd.costOfSales <= 0.08 { return false }
        if minimumBusinessShare > 0 && bd.businessShare <= minimumBusinessShare { return false }
        if needsPremises {
            guard let kind = bd.premisesKind, kind != "none", kind != "home" else { return false }
        }
        return true
    }
}
