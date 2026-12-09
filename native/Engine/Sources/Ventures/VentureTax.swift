import GameCore

public struct VentureIncomeTax: Sendable {
    public struct Bracket: Sendable {
        public var upTo: Double?
        public var rate: Double

        public init(upTo: Double?, rate: Double) {
            self.upTo = upTo
            self.rate = rate
        }
    }

    public var taxOnProfit: @Sendable (Double) -> Double

    public init(taxOnProfit: @escaping @Sendable (Double) -> Double) {
        self.taxOnProfit = taxOnProfit
    }

    public init(flatRate: Double) {
        self.init { max(0, $0) * flatRate }
    }

    public init(brackets: [Bracket]) {
        self.init { profit in
            var remaining = max(0, profit)
            var floor = 0.0
            var tax = 0.0
            for bracket in brackets where remaining > 0 {
                let width = bracket.upTo.map { $0 - floor } ?? remaining
                let taxed = min(remaining, width)
                tax += taxed * bracket.rate
                remaining -= taxed
                floor += taxed
            }
            return tax
        }
    }
}

public enum VentureTax {
    public static func settleYear(venture: Venture, yearlyProfit: Double, rule: VentureIncomeTax) -> Result<VentureOutcome, VentureError> {
        guard venture.status != .closed else { return .failure(.notActive) }
        var updated = venture
        let taxable = max(0, yearlyProfit - venture.lossCarriedForward)
        updated.lossCarriedForward = yearlyProfit < 0 ? venture.lossCarriedForward - yearlyProfit : max(0, venture.lossCarriedForward - yearlyProfit)
        let due = VentureCents.rounded(rule.taxOnProfit(taxable))
        guard due > 0 else { return .success(VentureOutcome(venture: updated, effects: [])) }
        let paid = min(due, venture.cash)
        let arrears = VentureCents.rounded(due - paid)
        updated.cash -= paid
        updated.debts += arrears
        var effects: [VentureEffect] = []
        if paid > 0 {
            effects.append(.money(VentureMove(from: venture.owner, to: nil, amount: paid, category: .incomeTax)))
        }
        if let board = venture.board {
            effects.append(.notice(VentureNotice(recipient: board, venture: venture.id, kind: .taxSettled, amount: paid)))
            if arrears > 0 {
                effects.append(.notice(VentureNotice(recipient: board, venture: venture.id, kind: .taxArrears, amount: arrears)))
            }
        }
        return .success(VentureOutcome(venture: updated, effects: effects))
    }
}
