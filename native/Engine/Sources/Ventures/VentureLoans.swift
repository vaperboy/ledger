import GameCore

public enum VentureLoans {
    static func draw(venture: Venture, amount: Double) -> Result<VentureOutcome, VentureError> {
        let value = VentureCents.rounded(amount)
        guard value > 0 else { return .failure(.invalidAmount) }
        var updated = venture
        updated.cash += value
        updated.debts += value
        let effects: [VentureEffect] = [.money(VentureMove(from: nil, to: venture.owner, amount: value, category: .loanDrawn))] + VentureDecisions.notifyHolders(of: venture, kind: .loanTaken, amount: value)
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    public static func repay(venture: Venture, amount: Double) -> Result<VentureOutcome, VentureError> {
        guard venture.status != .closed else { return .failure(.notActive) }
        let value = VentureCents.rounded(amount)
        guard value > 0, value <= VentureCents.rounded(venture.debts) else { return .failure(.invalidAmount) }
        guard value <= venture.cash else { return .failure(.insufficientCash) }
        var updated = venture
        updated.cash -= value
        updated.debts -= value
        return .success(VentureOutcome(venture: updated, effects: [.money(VentureMove(from: venture.owner, to: nil, amount: value, category: .loanRepaid))]))
    }
}
