import Foundation
import GameCore

extension Loan {
    public var easedWeek: Int? {
        get { raw["easedW"].map { $0.int } }
        set { raw["easedW"] = newValue.map { .number(Double($0)) } }
    }
}

extension Banking {
    public static let easeExtraShare = 0.5
    public static let easeLeastExtraMonths = 12
    public static let easeLeastMonthsLeft = 6

    public enum EaseRefusal: Error, Equatable, Sendable { case noLoan, alreadyEased, paymentExtended, tooShort }

    public struct EaseOffer: Equatable, Sendable {
        public var loanID: Int
        public var monthlyNow: Double
        public var monthlyAfter: Double
        public var monthsNow: Int
        public var monthsAfter: Int
        public var interestNow: Double
        public var interestAfter: Double
        public var monthlySaving: Double { monthlyNow - monthlyAfter }
        public var extraInterest: Double { interestAfter - interestNow }
    }

    public static func easeOffer(loanID: Int, state s: GameState, context: FinanceContext) -> Result<EaseOffer, EaseRefusal> {
        guard let l = s.loans.first(where: { $0.id == loanID }), l.balance >= 1 else { return .failure(.noLoan) }
        if l.easedWeek != nil { return .failure(.alreadyEased) }
        if l.graceUntilWeek > s.week { return .failure(.paymentExtended) }
        let inst = instalment(of: l, state: s, context: context)
        let monthsNow = inst.monthsLeft
        guard monthsNow >= easeLeastMonthsLeft else { return .failure(.tooShort) }
        let monthsAfter = monthsNow + max(easeLeastExtraMonths, Int(saturating: (Double(monthsNow) * easeExtraShare).rounded()))
        let r = inst.yearlyRate
        let after = max(Loans.annuity(principal: l.balance, yearlyRate: r, months: Double(monthsAfter)), l.balance * r / 12 * 1.02)
        guard after < inst.payment - 0.5 else { return .failure(.tooShort) }
        return .success(EaseOffer(loanID: loanID, monthlyNow: inst.payment, monthlyAfter: after, monthsNow: monthsNow, monthsAfter: monthsAfter,
                                  interestNow: interestOver(balance: l.balance, rate: r, payment: inst.payment, months: monthsNow),
                                  interestAfter: interestOver(balance: l.balance, rate: r, payment: after, months: monthsAfter)))
    }

    static func interestOver(balance: Double, rate: Double, payment: Double, months: Int) -> Double {
        var left = balance
        var total = 0.0
        var month = 0
        while left >= 1 && month < months {
            let interest = left * rate / 12
            total += interest
            left -= min(left, max(0, payment - interest))
            month += 1
        }
        return total + left * rate / 12
    }

    @discardableResult
    public static func ease(loanID: Int, state s: inout GameState, context: FinanceContext) -> Result<EaseOffer, EaseRefusal> {
        let offer = easeOffer(loanID: loanID, state: s, context: context)
        guard case .success(let o) = offer, let i = s.loans.firstIndex(where: { $0.id == loanID }) else { return offer }
        let elapsed = Int(saturating: (Double(s.week - s.loans[i].startWeek) / 4.33).rounded(.down))
        s.loans[i].termMonths = elapsed + o.monthsAfter
        s.loans[i].monthlyPayment = o.monthlyAfter
        s.loans[i].easedWeek = s.week
        return offer
    }
}
