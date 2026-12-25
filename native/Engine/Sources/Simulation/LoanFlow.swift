import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public enum LoanPayout: String, CaseIterable, Sendable {
    case current
}

public struct LoanPayoutAccount: Equatable, Sendable, Identifiable {
    public var id: LoanPayout
    public var name: String
    public var balance: Double
}

public struct LoanExample: Equatable, Sendable, Identifiable {
    public var id: Int { termMonths }
    public var termMonths: Int
    public var monthlyPayment: Double
    public var totalInterest: Double
}

public struct LoanAssessment: Equatable, Sendable {
    public var kind: String
    public var borrowerName: String
    public var approved: Bool
    public var refusal: String?
    public var minimum: Double
    public var maximum: Double
    public var creditBand: String
    public var yearlyRate: Double
    public var feeRate: Double
    public var termOptions: [Int]
    public var defaultTermMonths: Int
    public var examplesAtMaximum: [LoanExample]
    public var conditions: [String]
    public var payoutAccounts: [LoanPayoutAccount]
    public var requiredPapers: [String]
}

public struct LoanRecord: Equatable, Sendable, Identifiable {
    public var id: Int
    public var number: String
    public var name: String
    public var kind: String
    public var lender: String
    public var borrowerName: String
    public var security: AssetRef?
    public var principal: Double
    public var balance: Double
    public var yearlyRate: Double
    public var termMonths: Int
    public var monthsLeft: Int
    public var startWeek: Int
    public var startDateText: String
    public var instalment: Double
    public var nextInstalmentText: String
    public var thisMonthSettled: Bool
    public var arrangementFee: Double
    public var payoutAccount: String
    public var toLoan: Double = 0
    public var toInterest: Double = 0
    public var boughtName: String? = nil
    public var usedAt: String? = nil
}

public extension GameEngine {

    func loanAssessment(kind: String, security: AssetRef? = nil) -> LoanAssessment {
        let cur = context.currency(state.homeCountryCode, state)
        let offer = loanOffer(kind: kind, amount: 0, security: security)
        let minimum = cur.scaledPrice(5000)
        let terms = Self.loanTermChoices
        let defaultTerm = terms.contains(36) ? 36 : (terms.first ?? 12)
        var refusal: String?
        if kind != "cons" && kind != "secured" { refusal = "The bank does not offer that loan here." }
        else if kind == "secured", security.flatMap({ state.holdings.record($0) }) == nil { refusal = "Choose a building or machine you own to secure the loan." }
        else if let until = Banking.loanBanUntil(state) { refusal = "After a bankruptcy the bank lends again from \(GameCalendar.dateString(week: until))." }
        else if let late = TaxBills.blockedReason(state) { refusal = late }
        else if let until = Banking.graceUntil(state) { refusal = "The bank lends again once your grace period ends on \(GameCalendar.dateString(week: until))." }
        else if kind == "secured", let record = security.flatMap({ state.holdings.record($0) }), !record.meetsSecurityConditions { refusal = "A building that secures a loan must be insured." }
        else if offer.maximum <= 0 { refusal = "The bank would not lend to you at the moment." }
        else if offer.maximum < minimum { refusal = "The bank would lend less than its smallest loan (\(cur.amount(minimum)))." }
        let approved = refusal == nil
        let atMax = approved ? offer.maximum : 0
        let probe = loanApplicationQuote(kind: kind, amount: max(minimum, atMax), termMonths: defaultTerm, security: security)
        let examples: [LoanExample] = approved ? terms.map { t in
            let q = loanQuote(kind: kind, amount: atMax, termMonths: t, security: security)
            return LoanExample(termMonths: t, monthlyPayment: q.monthlyPayment, totalInterest: q.totalInterest)
        } : []
        var conditions = [
            "The loan owed is the full amount you choose; the arrangement fee of \(Figures.percent(probe.feeRate, decimals: 3)) is taken when the money is paid out.",
            "Interest follows the central bank rate plus the bank's margin for credit band \(offer.creditBand). The instalment is re-worked every month at that month's rate.",
            "Instalments are taken on the last day of each month. A payment the account cannot cover lowers the credit score.",
        ]
        if kind == "cons" {
            conditions.append("An unsecured loan can be up to \(Int(Banking.incomeMultiple)) times your yearly income, less what you already owe without security.")
        } else {
            conditions.append("A secured loan can be up to \(Figures.percent(LoanSecurityRule.lendingShare, decimals: 0)) of the value of what secures it. A building that secures a loan must stay insured.")
        }
        let accounts: [LoanPayoutAccount] = [LoanPayoutAccount(id: .current, name: "Your account", balance: state.cash)]
        return LoanAssessment(kind: kind, borrowerName: state.player.name, approved: approved, refusal: refusal, minimum: minimum, maximum: atMax,
                              creditBand: offer.creditBand, yearlyRate: probe.yearlyRate, feeRate: probe.feeRate, termOptions: terms, defaultTermMonths: defaultTerm,
                              examplesAtMaximum: examples, conditions: conditions, payoutAccounts: accounts,
                              requiredPapers: kind == "cons" ? ["Full name", "Proof of income"] : ["Full name"])
    }

    @discardableResult
    mutating func payLoanInstalmentNow(loanID: Int) -> Banking.EarlyInstalment {
        var r = Banking.EarlyInstalment.noLoan
        update { s, _, ctx in r = Banking.payInstalmentNow(loanID: loanID, state: &s, context: ctx) }
        return r
    }

    func loanPayoffQuote(loanID: Int) -> Banking.Payoff? { Banking.payoff(loanID: loanID, state: state, context: context) }

    @discardableResult
    mutating func payOffLoan(loanID: Int) -> Bool {
        guard let q = loanPayoffQuote(loanID: loanID) else { return false }
        return repayLoan(id: loanID, amount: q.balance)
    }

    func loanSchedule(loanID: Int) -> [LoanScheduleRow] {
        guard let l = state.loans.first(where: { $0.id == loanID }), l.balance > 0 else { return [] }
        let inst = Banking.instalment(of: l, state: state, context: context)
        var week = state.week
        if Banking.instalmentSettled(l, state: state) || GameCalendar.monthIndex(week: week) < 0 { week += 5 }
        var cursor = Self.monthEndDate(fromWeek: week)
        var balance = l.balance
        var rows: [LoanScheduleRow] = []
        let n = max(1, loanMonthsLeft(loanID: loanID) ?? inst.monthsLeft)
        for k in 1...n {
            if k > 1 { cursor = Self.monthEndDate(fromWeek: cursor.week + 1) }
            let interest = balance * inst.yearlyRate / 12
            let principal = k == n ? balance : min(balance, max(0, inst.payment - interest))
            balance -= principal
            rows.append(LoanScheduleRow(number: k, dateText: GameCalendar.dateString(week: cursor.week, dayOffset: cursor.day), payment: interest + principal,
                                        interest: interest, principal: principal, balance: max(0, balance)))
            if balance < 1 { break }
        }
        return rows
    }

    static func machineName(of loanName: String) -> String? {
        let prefix = "Machine finance: "
        return loanName.hasPrefix(prefix) ? String(loanName.dropFirst(prefix.count)) : nil
    }

    func paymentShortfall() -> Double {
        loanRecords().filter { !$0.thisMonthSettled }.map { jsRound($0.instalment) - state.cash }.max().map { max(0, $0) } ?? 0
    }

    func loanRecords() -> [LoanRecord] {
        state.loans.compactMap { l in
            guard l.balance > 0 else { return nil }
            let inst = Banking.instalment(of: l, state: state, context: context)
            let settled = Banking.instalmentSettled(l, state: state)
            var w = state.week
            if settled { w += 5 }
            let next = Self.monthEndDate(fromWeek: w)
            let app = l.value("app")
            return LoanRecord(id: l.id, number: "LN-\(String(format: "%05d", l.id))", name: l.name, kind: l.kind, lender: "Bank",
                              borrowerName: state.player.name, security: l.security,
                              principal: l.originalAmount, balance: l.balance, yearlyRate: inst.yearlyRate, termMonths: l.termMonths, monthsLeft: loanMonthsLeft(loanID: l.id) ?? inst.monthsLeft,
                              startWeek: l.startWeek, startDateText: GameCalendar.dateString(week: l.startWeek), instalment: inst.total,
                              nextInstalmentText: GameCalendar.dateString(week: next.week, dayOffset: next.day), thisMonthSettled: settled,
                              arrangementFee: app["fee"].double, payoutAccount: app["into"].isNull ? "current" : app["into"].string,
                              toLoan: inst.principal, toInterest: inst.interest,
                              boughtName: Self.machineName(of: l.name), usedAt: l.security.flatMap { state.holdings.record($0)?.usedBy }.flatMap { state.company($0)?.name })
        }
    }
}
