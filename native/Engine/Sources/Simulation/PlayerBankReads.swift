import Foundation
import GameCore
import Countries
import Finance

public struct LoanOffers: Equatable, Sendable {
    public var unsecuredLimit: Double
    public var securedLimit: Double
    public var pausedReason: String?
}

public struct PlayerTaxPage: Equatable, Sendable {
    public var profitTaxRate: Double
    public var profitThisYear: Double
    public var lossCarriedOver: Double
    public var lossUsedThisYear: Double
    public var salaryThisYear: Double
    public var breakdown: PersonalFinance.TaxBreakdown
    public var dueAtYearEnd: Double
    public var yearEndText: String
}

public extension GameEngine {
    var loanOffers: LoanOffers {
        let unsecured = Banking.offer(kind: "cons", amount: 0, state: state, netWorth: netWorth.total, context: context).maximum
        let securedRoom = state.totalLendableRoom
        let secured = Banking.lendingPaused(state) ? 0 : (securedRoom / 1000).rounded(.down) * 1000
        var reason: String?
        if let until = Banking.loanBanUntil(state) {
            reason = "After a bankruptcy the bank lends again from \(GameCalendar.dateString(week: until))."
        } else if let late = TaxBills.blockedReason(state) {
            reason = late
        } else if let until = Banking.graceUntil(state) {
            reason = "The bank lends again once your grace period ends on \(GameCalendar.dateString(week: until))."
        }
        return LoanOffers(unsecuredLimit: unsecured, securedLimit: secured, pausedReason: reason)
    }

    var playerTaxPage: PlayerTaxPage {
        let breakdown = taxEstimate()
        let weeks = PersonalFinance.weeksToYearEnd(week: state.week)
        let country = context.homeCountry(state)
        return PlayerTaxPage(
            profitTaxRate: ProfitTax.rate(in: country), profitThisYear: state.books.profit(.year),
            lossCarriedOver: ProfitTax.carry(state).total, lossUsedThisYear: breakdown.lossUsed, salaryThisYear: state.tax.salary,
            breakdown: breakdown, dueAtYearEnd: max(0, breakdown.total), yearEndText: GameCalendar.dateString(week: state.week + weeks))
    }
}
