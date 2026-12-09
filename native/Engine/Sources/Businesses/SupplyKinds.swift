import Foundation
import GameCore
import Countries
import Finance

public enum SupplyKinds {
    public struct Kind: Equatable, Sendable {
        public var id: String
        public var name: String
        public var suppliers: [String]
        public var local: Bool
        public var category: String
        public var noCapacity: Bool
        public var buyers: [String: Double]
        public var delivered = false
    }

    public static let kinds: [Kind] = {
        SupplyMap.allLines.compactMap { (l: SupplyMap.LineSpec) -> Kind? in
            var buyers: [String: Double] = [:]
            for t in SupplyMap.buyers(of: l.id) { if let share = SupplyMap.need(t, line: l.id)?.salesShare { buyers[t] = share } }
            guard !buyers.isEmpty, !l.suppliers.isEmpty else { return nil }
            return Kind(id: l.id, name: l.name, suppliers: l.suppliers, local: l.local, category: l.category, noCapacity: l.noCapacity, buyers: buyers, delivered: l.delivered)
        }
    }()

    public static func kind(_ id: String) -> Kind? { kinds.first { $0.id == id } }
    public static let automaticKinds: Set<String> = ["power", "web"]

    public static func kindsFor(_ co: Company) -> [Kind] {
        kinds.filter { !automaticKinds.contains($0.id) && $0.buyers[co.type] != nil }
    }

    static func weeklySpend(_ b: Company, _ k: Kind) -> Double { max(0, (k.delivered ? b.num("dlvRev") : b.lastWeekRevenue) * (k.buyers[b.type] ?? 0)) }
    public static func yearlySpend(_ b: Company, _ k: Kind) -> Double {
        if k.delivered { return weeklySpend(b, k) * 52 }
        let h = b.activityHistory.suffix(3)
        let rv = h.reduce(0.0) { $0 + $1.revenue }
        let y = h.isEmpty ? b.lastWeekRevenue * 52 : rv / Double(h.count) * 12
        return max(0, y * (k.buyers[b.type] ?? 0))
    }

    public static var deliveryKind: Kind? { kinds.first { $0.delivered } }

    public static func deliveryWay(_ tradeID: String, _ balance: Balance) -> Balance.SalesWay? {
        balance.salesWays[tradeID]?.first { $0.kind == "platform" && ($0.options["deliv"] ?? 0) > 0 }
    }

    public static func deliveryFill(buyer co: Company, way: Balance.SalesWay) -> Double { clamp(way.options["rel"] ?? 1, 0, 1) }
}
