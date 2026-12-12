import GameCore

public struct VentureCompanyStake: Equatable, Codable, Sendable {
    public var companyID: Int
    public var runner: OwnerRef
    public var bookValue: Double

    public init(companyID: Int, runner: OwnerRef, bookValue: Double) {
        self.companyID = companyID
        self.runner = runner
        self.bookValue = bookValue
    }
}

public enum VentureCompanyFunding {
    public static func fund(venture: Venture, runner: OwnerRef, companyID: Int) -> Result<VentureOutcome, VentureError> {
        guard venture.status == .active else { return .failure(.notActive) }
        guard venture.company == nil else { return .failure(.businessExists) }
        let amount = VentureCents.rounded(venture.cash)
        guard amount > 0 else { return .failure(.invalidAmount) }
        var updated = venture
        updated.cash = 0
        updated.company = VentureCompanyStake(companyID: companyID, runner: runner, bookValue: amount)
        let effects: [VentureEffect] = [
            .money(VentureMove(from: venture.owner, to: runner, amount: amount, category: .setUpMoney)),
            .notice(VentureNotice(recipient: runner, venture: venture.id, kind: .founded, amount: amount))
        ]
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    public static func sold(venture: Venture, price: Double) -> Result<VentureOutcome, VentureError> {
        guard let stake = venture.company else { return .failure(.noCompany) }
        let amount = VentureCents.rounded(price)
        var updated = venture
        updated.company = nil
        updated.cash = VentureCents.rounded(venture.cash + amount)
        let effects: [VentureEffect] = amount > 0 ? [.money(VentureMove(from: stake.runner, to: venture.owner, amount: amount, category: .companySale))] : []
        return .success(VentureOutcome(venture: updated, effects: effects))
    }
}
