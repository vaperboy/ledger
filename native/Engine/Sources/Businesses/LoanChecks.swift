import Foundation
import GameCore
import Finance

public enum LoanChecks {
    public static func lendingBlocked(_ s: GameState) -> Bool { Banking.lendingPaused(s) || Banking.creditBand(s.credit) == "E" }

    public static func approves(_ s: GameState, amount: Double, security: Double = 0, data: GameData) -> Bool {
        guard amount > 0 else { return true }
        guard !lendingBlocked(s) else { return false }
        let off = Banking.offer(kind: "cons", amount: amount, state: s, netWorth: Valuation.netWorth(s, trades: data.catalog).total,
                                context: FinanceContext(countries: data.countries, trades: data.catalog))
        return amount <= max(0, off.maximum) + max(0, security)
    }
}
