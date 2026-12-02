import Foundation
import GameCore
import Finance

public enum LoanChecks {
    public static func lendingBlocked(_ s: GameState) -> Bool { Banking.loanBanUntil(s) != nil || Banking.creditBand(s.credit) == "E" }

    public static func approves(_ s: GameState, companyID: Int, amount: Double, security: Double = 0, data: GameData) -> Bool {
        guard amount > 0 else { return true }
        guard !lendingBlocked(s), let co = s.company(companyID), !co.flag("loanFrozen") else { return false }
        let off = Banking.offer(kind: "biz", amount: amount, company: co, state: s, netWorth: Valuation.netWorth(s, trades: data.catalog).total,
                                companyValue: Valuation.companyValue(co, state: s, trades: data.catalog),
                                context: FinanceContext(countries: data.countries, trades: data.catalog))
        return amount <= max(0, off.maximum) + max(0, security)
    }

    public static func needsGuarantee(_ s: GameState, companyID: Int, amount: Double) -> Bool {
        guard let co = s.company(companyID) else { return false }
        return Banking.needsGuarantee(company: co, amount: amount, week: s.week)
    }
}
