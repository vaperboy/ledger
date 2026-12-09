import GameCore

public enum VentureDividends {
    public static func propose(venture: Venture, by board: OwnerRef, amount: Double) -> Result<VentureOutcome, VentureError> {
        VentureVoting.propose(venture: venture, by: board, decision: .dividend(amount: VentureCents.rounded(amount)))
    }

    static func pay(venture: Venture, amount: Double) -> Result<VentureOutcome, VentureError> {
        let cents = VentureCents.cents(amount)
        guard cents > 0 else { return .failure(.invalidAmount) }
        guard cents <= VentureCents.cents(venture.cash) else { return .failure(.insufficientCash) }
        let holders = venture.capTable.holdings
        let parts = VentureCents.split(total: cents, weights: holders.map(\.shares))
        var updated = venture
        updated.cash = VentureCents.amount(VentureCents.cents(venture.cash) - cents)
        var effects: [VentureEffect] = []
        for (holder, part) in zip(holders, parts) where part > 0 {
            let share = VentureCents.amount(part)
            effects.append(.money(VentureMove(from: venture.owner, to: holder.owner, amount: share, category: .dividend)))
            effects.append(.notice(VentureNotice(recipient: holder.owner, venture: venture.id, kind: .dividendPaid, amount: share)))
        }
        return .success(VentureOutcome(venture: updated, effects: effects))
    }
}
