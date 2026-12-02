import Foundation
import GameCore
import Countries
import Finance

public enum ClawBack {
    public static let windowMonths = 12
    public static let repayMonths = 36

    static func mark(_ r: inout MonthRecord, _ co: Company, loans: [Loan]) {
        r.set("sur", co.retainedCash)
        r.set("insol", CompanyFigures.debts(co, loans: loans) > max(0, CompanyFigures.assets(co)) + 0.5)
    }

    public static func takenOut(_ s: GameState, _ co: Company) -> Double {
        let now = GameCalendar.monthIndex(week: s.week)
        var before = 0.0
        var taken = 0.0
        for r in co.monthlyHistory where r.raw["sur"] != nil {
            let v = r.num("sur")
            if r.monthIndex > now - windowMonths, r.flag("insol") { taken += v - before }
            before = v
        }
        taken += co.retainedCash - before
        return max(0, taken)
    }

    public static func borrowedStillHeld(_ s: GameState, _ co: Company) -> Double {
        let owed = s.loans.filter { $0.companyID == co.id && !$0.isGuaranteed }.reduce(0) { $0 + $1.balance }
        return max(0, min(co.retainedCash, owed))
    }

    @discardableResult
    static func collect(_ s: inout GameState, amount: Double, from co: Company) -> (paid: Double, owed: Double) {
        let amt = jsRound(amount)
        guard amt >= 1 else { return (0, 0) }
        let paid = jsRound(min(amt, max(0, s.cash)))
        if paid > 0 { Payments.playerPays(&s, paid, label: "Paid back to the estate of \(co.name)", companyID: co.id) }
        let owed = amt - paid
        if owed >= 1 {
            var l = Loan(raw: [:])
            l.id = s.makeID(); l.kind = "cons"; l.name = "Owed to the estate of \(co.name)"
            l.balance = owed; l.originalAmount = owed; l.margin = Banking.creditMargin(s.credit)
            l.termMonths = repayMonths; l.companyID = 0; l.startWeek = s.week; l.isGuaranteed = false
            l.monthlyPayment = Loans.annuity(principal: owed, yearlyRate: s.economy.policyRate + l.margin, months: Double(repayMonths))
            s.loans.append(l)
        }
        return (paid, max(0, owed))
    }
}
