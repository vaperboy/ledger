import Foundation
import GameCore
import Finance
import Businesses

public enum EarlyPaymentOutcome: Equatable, Sendable {
    case paid(amount: Double)
    case refused(String)
}

public extension GameEngine {
    @discardableResult
    mutating func payObligationNow(_ o: Obligation) -> EarlyPaymentOutcome {
        var result = EarlyPaymentOutcome.refused("This payment cannot be paid early here.")
        let today = Payday.dayNumber(week: state.week, day: state.day)
        update { s, _, ctx in
            guard let i = s.companyIndex(o.companyID), s.companies[i].status.isLive else { result = .refused("That company is no longer trading."); return }
            let co = s.companies[i]
            let room = max(0, s.cash + ctx.overdraftRoom(co, s))
            func short(_ need: Double) -> Bool {
                if room >= need - 0.5 { return false }
                result = .refused("The account does not hold \(ctx.currency(co.countryCode, s).display(need)) yet. Move money in first.")
                return true
            }
            switch o.kind {
            case .bills:
                let owed = s.bills.owed("rent", by: co.id) + s.bills.owed("other", by: co.id)
                guard owed > 1 else { result = .refused("Nothing is owed on rent or supplier bills."); return }
                if short(owed) { return }
                if let paid = Payday.payBillsEarly(&s, i, today: today, context: ctx) { result = .paid(amount: paid) }
            case .tax, .payroll, .loan:
                result = .refused("Payroll and loan instalments are paid with their own buttons.")
            }
        }
        return result
    }
}
