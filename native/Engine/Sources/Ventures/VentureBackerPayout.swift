import GameCore

public struct VenturePayoutLine: Codable, Equatable, Sendable {
    public var owner: OwnerRef
    public var amount: Double

    public init(owner: OwnerRef, amount: Double) {
        self.owner = owner
        self.amount = amount
    }
}

public struct VentureBackerPayout: Codable, Equatable, Sendable {
    public var week: Int
    public var profit: Double
    public var lines: [VenturePayoutLine]
    public var paidToDate: Double

    public init(week: Int, profit: Double, lines: [VenturePayoutLine], paidToDate: Double) {
        self.week = week
        self.profit = profit
        self.lines = lines
        self.paidToDate = paidToDate
    }

    public var paid: Double { VentureCents.amount(lines.reduce(0) { $0 + VentureCents.cents($1.amount) }) }

    public func received(by owner: OwnerRef) -> Double {
        lines.first { $0.owner == owner }?.amount ?? 0
    }
}

public enum VentureBackerPayouts {
    public static func lines(venture: Venture, runner: OwnerRef, profit: Double) -> [VenturePayoutLine] {
        let whole = Int(saturating: profit.rounded(.down))
        guard whole > 0, venture.status == .active else { return [] }
        let holders = venture.capTable.holdings
        let parts = VentureCents.split(total: whole, weights: holders.map(\.shares))
        var lines: [VenturePayoutLine] = []
        for (holder, part) in zip(holders, parts) where part > 0 && holder.owner != runner {
            guard case .player = holder.owner else { continue }
            lines.append(VenturePayoutLine(owner: holder.owner, amount: Double(part)))
        }
        return lines
    }

    public static func record(venture: Venture, week: Int, profit: Double, lines: [VenturePayoutLine]) -> Venture {
        var updated = venture
        let before = venture.backerPayout?.paidToDate ?? 0
        let paid = lines.reduce(0) { $0 + VentureCents.cents($1.amount) }
        updated.backerPayout = VentureBackerPayout(week: week, profit: max(0, Double(Int(saturating: profit.rounded(.down)))), lines: lines, paidToDate: VentureCents.amount(VentureCents.cents(before) + paid))
        return updated
    }
}
