import Foundation
import GameCore
import Countries

public struct LendingModifiers: Sendable {
    public var rateAdjustment: @Sendable (Loan, GameState) -> Double = { _, _ in 0 }
    public var marginAdjustment: @Sendable (String, GameState) -> Double = { _, _ in 0 }
    public init() {}
}

public struct LoanOffer: Equatable, Sendable {
    public var maximum: Double
    public var margin: Double
    public var creditBand: String
}

public enum LoanResult: Equatable, Sendable {
    case ok(Loan)
    case declined
    case tooSmall
}

public enum Banking {
    public static let consumerBaseMonths = 80_000 / ReferenceEconomy.medianWage
    public static let assumedIncomeMonths = 380_000 / ReferenceEconomy.medianWage

    public static func creditBand(_ credit: Double) -> String {
        credit >= 80 ? "A" : credit >= 65 ? "B" : credit >= 50 ? "C" : credit >= 35 ? "D" : "E"
    }

    public static func creditMargin(_ credit: Double) -> Double {
        credit >= 80 ? 0.018 : credit >= 65 ? 0.028 : credit >= 50 ? 0.045 : credit >= 35 ? 0.075 : 0.12
    }

    public static func creditWord(_ credit: Double) -> String {
        credit >= 80 ? "Excellent" : credit >= 65 ? "Good" : credit >= 50 ? "Fair" : credit >= 35 ? "Weak" : "Poor"
    }

    public static let startLoanMargin = 0.045
    public static let minimumRate = 0.005

    public static func rate(margin: Double, state: GameState) -> Double {
        var core = max(minimumRate, state.economy.policyRate + margin)
        if let cut = state.rest[StateKey.contacts]?["loanCut"], !cut.isNull, Double(state.week) < cut["until"].double { core = max(minimumRate, core - cut["cut"].double) }
        return core
    }

    public static func rate(of loan: Loan, state: GameState, modifiers: LendingModifiers = .init()) -> Double {
        rate(margin: loan.margin, state: state) + modifiers.rateAdjustment(loan, state)
    }

    public static func payment(principal: Double, margin: Double, months: Double, state: GameState) -> Double {
        Loans.annuity(principal: principal, yearlyRate: rate(margin: margin, state: state), months: months)
    }

    public static func overdraftRate(state s: GameState, country: Country, home: Country, personal: Bool = false) -> Double {
        s.economy.policyRate + (country.startingPolicyRate - home.startingPolicyRate) + country.overdraftMargin + (personal ? personalOverdraftExtra : 0)
    }
    public static let personalOverdraftExtra = 0.02

    public static func totalDebt(_ s: GameState) -> Double {
        s.loans.reduce(0) { $0 + $1.balance } + s.contractDebt
    }

    public static let incomeMultiple = 5.0
    public static let startingIncomeMonths = 12.0
    public static let incomeWindowMonths = 12

    public static func yearlyIncome(_ s: GameState, context: FinanceContext) -> Double {
        let booked = s.books.history.suffix(incomeWindowMonths).reduce(0) { $0 + $1.profit }
        let starting = startingIncomeMonths * context.homeCountry(s).medianMonthlyWage
        return max(booked, starting)
    }

    static func unsecuredOwed(_ s: GameState) -> Double {
        s.loans.filter { $0.security == nil && $0.kind != "lomb" }.reduce(0) { $0 + $1.balance }
    }

    public static func offer(kind: String, amount: Double, state s: GameState, netWorth: Double, collateral: Double = 0,
                             security: AssetRef? = nil, forTax: Bool = false, context: FinanceContext) -> LoanOffer {
        let band = creditBand(s.credit)
        var margin = creditMargin(s.credit) + (kind == "secured" ? -0.012 : kind == "cons" ? 0.03 : kind == "lomb" ? -0.004 : 0)
        let bandOpen = band != "E"
        let bandShare: Double = band == "D" ? 0.5 : 1
        var maxLoan: Double
        switch kind {
        case "cons":
            maxLoan = bandOpen ? max(0, yearlyIncome(s, context: context) * incomeMultiple * bandShare - unsecuredOwed(s)) : 0
        case "secured":
            maxLoan = bandOpen ? (security.map { s.lendableRoom(on: $0) } ?? 0) : 0
        case "lomb":
            let borrowed = s.loans.filter { $0.kind == "lomb" }.reduce(0) { $0 + $1.balance }
            maxLoan = bandOpen ? max(0, collateral - borrowed) : 0
        default:
            maxLoan = 0
        }
        if kind != "lomb", lendingPaused(s) { maxLoan = 0 }
        if !forTax, TaxBills.isLate(s) { maxLoan = 0 }
        if totalDebt(s) > max(1, netWorth) * 0.6 { margin += 0.012 }
        margin += context.lending.marginAdjustment(kind, s)
        return LoanOffer(maximum: (maxLoan / 1000).rounded(.down) * 1000, margin: margin, creditBand: band)
    }

    public static let graceWeeks = 4
    public static let bankruptcyLoanBanWeeks = 104
    public static let loanBanText = "No new bank loans for two years."

    public static func graceUntil(_ s: GameState) -> Int? {
        guard let w = s.rest[StateKey.flags]?["graceW"], !w.isNull, s.week < w.int else { return nil }
        return w.int
    }
    public static func startGrace(_ s: inout GameState) {
        var f = s.rest[StateKey.flags] ?? .object([:])
        f["graceW"] = .number(Double(s.week + graceWeeks))
        s.rest[StateKey.flags] = f
    }
    public static func graceEnded(_ s: GameState) -> Bool {
        guard let w = s.rest[StateKey.flags]?["graceW"], !w.isNull else { return false }
        return s.week >= w.int
    }
    public static func graceStarted(_ s: GameState) -> Bool {
        guard let w = s.rest[StateKey.flags]?["graceW"] else { return false }
        return !w.isNull
    }
    public static func endGrace(_ s: inout GameState) {
        guard var f = s.rest[StateKey.flags] else { return }
        f["graceW"] = .null
        s.rest[StateKey.flags] = f
    }
    public static func lendingPaused(_ s: GameState) -> Bool { loanBanUntil(s) != nil || graceUntil(s) != nil || TaxBills.isLate(s) }

    public static func loanBanUntil(_ s: GameState) -> Int? {
        guard let w = s.rest[StateKey.flags]?["bustW"], !w.isNull else { return nil }
        let until = w.int + bankruptcyLoanBanWeeks
        return s.week < until ? until : nil
    }
    public static func recordBankruptcy(_ s: inout GameState) {
        var f = s.rest[StateKey.flags] ?? .object([:])
        f["bustW"] = .number(Double(s.week))
        s.rest[StateKey.flags] = f
    }

    public static let termChoices = [12, 24, 36, 60, 84, 120]

    public static func take(kind: String, amount: Double, termMonths: Int, security: AssetRef? = nil, state s: inout GameState, netWorth: Double,
                            collateral: Double = 0, forTax: Bool = false, context: FinanceContext) -> LoanResult {
        guard amount.isFinite, let shortest = termChoices.min(), let longest = termChoices.max(), (shortest...longest).contains(termMonths) else { return .declined }
        let off = offer(kind: kind, amount: amount, state: s, netWorth: netWorth, collateral: collateral, security: security, forTax: forTax, context: context)
        if amount > off.maximum { return .declined }
        let currency = context.currency(s.homeCountryCode, s)
        if amount < currency.scaledPrice(5000) { return .tooSmall }
        var loan = Loan(raw: [:])
        loan.id = s.makeID()
        loan.kind = kind
        loan.name = kind == "cons" ? "Consumer loan" : kind == "lomb" ? "Loan against your collection" : "Secured loan"
        loan.balance = amount
        loan.originalAmount = amount
        loan.margin = off.margin
        loan.termMonths = termMonths
        loan.startWeek = s.week
        loan.security = kind == "secured" ? security : nil
        loan.monthlyPayment = Banking.payment(principal: amount, margin: off.margin, months: Double(termMonths), state: s)
        s.loans.append(loan)
        Payments.playerReceives(&s, amount, label: "Loan drawn")
        return .ok(loan)
    }
}
