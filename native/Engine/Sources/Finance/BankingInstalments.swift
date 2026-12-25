import Foundation
import GameCore
import Countries

extension Banking {
    public struct Instalment: Equatable, Sendable {
        public var payment: Double
        public var interest: Double
        public var principal: Double
        public var yearlyRate: Double
        public var monthsLeft: Int
        public var total: Double { interest + principal }
    }

    public static func instalment(of l: Loan, state s: GameState, context: FinanceContext) -> Instalment {
        let r = rate(of: l, state: s, modifiers: context.lending)
        var payment = l.monthlyPayment
        let remaining = max(1, Double((l.termMonths == 0 ? 120 : l.termMonths) - monthsElapsed(l, state: s)))
        if l.monthlyPayment > 0 && l.kind != "start" {
            payment = max(Loans.annuity(principal: l.balance, yearlyRate: r, months: remaining), l.balance * r / 12 * 1.02)
        }
        let interest = l.balance * r / 12
        let principal: Double = (l.graceUntilWeek > 0 && s.week < l.graceUntilWeek) ? 0 : min(l.balance, max(0, payment - interest))
        return Instalment(payment: payment, interest: interest, principal: principal, yearlyRate: r, monthsLeft: Int(saturating: remaining))
    }

    public static func monthsElapsed(_ l: Loan, state s: GameState) -> Int {
        max(0, GameCalendar.monthIndex(week: s.week) - GameCalendar.monthIndex(week: l.startWeek) + (instalmentSettled(l, state: s) ? 1 : 0))
    }

    public static func paidThroughMonth(_ l: Loan) -> Int? { l.raw["ptm"].map { $0.int } }

    public static func instalmentSettled(_ l: Loan, state s: GameState) -> Bool {
        guard let p = paidThroughMonth(l) else { return false }
        return p >= GameCalendar.monthIndex(week: s.week)
    }

    public static func accruedInterest(of l: Loan, state s: GameState, context: FinanceContext) -> Double {
        if instalmentSettled(l, state: s) { return 0 }
        let d = GameCalendar.date(week: s.week, dayOffset: s.day)
        let dim = GameCalendar.daysFromCivil(year: d.month == 11 ? d.year + 1 : d.year, month: d.month == 11 ? 1 : d.month + 2, day: 1)
            - GameCalendar.daysFromCivil(year: d.year, month: d.month + 1, day: 1)
        let fraction = min(1, max(0, Double(d.day) / Double(max(1, dim))))
        let r = rate(of: l, state: s, modifiers: context.lending)
        return jsRound(l.balance * r / 12 * fraction)
    }

    public struct Payoff: Equatable, Sendable {
        public var balance: Double
        public var accruedInterest: Double
        public var total: Double { balance + accruedInterest }
    }
    public static func payoff(loanID: Int, state s: GameState, context: FinanceContext) -> Payoff? {
        guard let l = s.loans.first(where: { $0.id == loanID }) else { return nil }
        return Payoff(balance: l.balance, accruedInterest: accruedInterest(of: l, state: s, context: context))
    }

    public enum EarlyInstalment: Equatable, Sendable { case paid(Double), alreadySettled, notEnoughMoney, noLoan }

    public static func payInstalmentNow(loanID: Int, state s: inout GameState, context: FinanceContext) -> EarlyInstalment {
        guard let li = s.loans.firstIndex(where: { $0.id == loanID }) else { return .noLoan }
        let l = s.loans[li]
        if instalmentSettled(l, state: s) { return .alreadySettled }
        let inst = instalment(of: l, state: s, context: context)
        let amount = jsRound(inst.total)
        if Payments.liquid(s) < amount { return .notEnoughMoney }
        settle(&s, loan: l, inst: inst, context: context)
        guard let lj = s.loans.firstIndex(where: { $0.id == loanID }) else { return .paid(amount) }
        s.loans[lj].set("ptm", .number(Double(GameCalendar.monthIndex(week: s.week))))
        return .paid(amount)
    }

    private static func settle(_ s: inout GameState, loan l: Loan, inst: Instalment, context: FinanceContext) {
        Payments.playerPaysLoanInstalment(&s, interest: inst.interest, principal: inst.principal, loanName: l.name)
        guard let lj = s.loans.firstIndex(where: { $0.id == l.id }) else { return }
        s.loans[lj].balance -= inst.principal
        s.loans[lj].monthlyPayment = inst.payment
        if s.loans[lj].balance < 1 { s.loans.remove(at: lj) }
    }

    public static func repay(loanID: Int, amount: Double, state s: inout GameState, context: FinanceContext? = nil) -> Bool {
        guard amount.isFinite, amount > 0 else { return false }
        guard let li = s.loans.firstIndex(where: { $0.id == loanID }) else { return false }
        let amt = min(amount, s.loans[li].balance)
        let loan = s.loans[li]
        let closing = amt >= loan.balance - 0.5
        let accrued = (closing && context != nil) ? accruedInterest(of: loan, state: s, context: context!) : 0
        if s.cash < amt + accrued { return false }
        Payments.playerPays(&s, amt, label: "Loan repaid")
        if accrued > 0 { Payments.playerPays(&s, accrued, label: "Loan interest to payoff date"); s.stats.interestPaid += accrued }
        s.loans[li].balance -= amt
        if s.loans[li].balance < 1 {
            s.loans.remove(at: li)
        } else if let c = context {
            s.loans[li].monthlyPayment = instalment(of: s.loans[li], state: s, context: c).payment
        }
        return true
    }

    public static func close(loanID: Int, repaid: Double, keep: Bool = false, state s: inout GameState) {
        guard let li = s.loans.firstIndex(where: { $0.id == loanID }) else { return }
        if keep {
            s.loans[li].balance -= max(0, min(s.loans[li].balance, repaid))
            if s.loans[li].balance < 1 { s.loans.remove(at: li) }
        } else {
            s.loans.remove(at: li)
        }
    }

    public static func collectMonthlyInstalments(state s: inout GameState, context: FinanceContext) {
        let month = GameCalendar.monthIndex(week: s.week)
        let pausedLoans: Set<Int> = Set(s.companies.filter(\.isHeldForSale).flatMap { s.loans(onAssetsOf: $0.id).map(\.id) })
        for loanSnapshot in s.loans where !pausedLoans.contains(loanSnapshot.id) {
            guard let li = s.loans.firstIndex(where: { $0.id == loanSnapshot.id }) else { continue }
            var l = s.loans[li]
            if instalmentSettled(l, state: s) { continue }
            let inst = instalment(of: l, state: s, context: context)
            if l.monthlyPayment > 0 && l.kind != "start" { l.monthlyPayment = inst.payment; s.loans[li] = l }
            settle(&s, loan: l, inst: inst, context: context)
            if let lj = s.loans.firstIndex(where: { $0.id == l.id }) { s.loans[lj].set("ptm", .number(Double(month))) }
        }
    }

}
