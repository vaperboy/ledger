import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public struct LoanDocuments: Equatable, Sendable {
    public enum IncomeProof: String, CaseIterable, Sendable { case none, payslips, taxReturn, bankStatements }
    public var fullName: String
    public var incomeProof: IncomeProof
    public init(fullName: String, incomeProof: IncomeProof = .none) {
        self.fullName = fullName; self.incomeProof = incomeProof
    }
}

public struct LoanScheduleRow: Identifiable, Equatable, Sendable {
    public var id: Int { number }
    public var number: Int
    public var dateText: String
    public var payment: Double
    public var interest: Double
    public var principal: Double
    public var balance: Double
}

public struct LoanClause: Identifiable, Equatable, Sendable {
    public var id: String { title }
    public var title: String
    public var body: String
}

public struct LoanApplicationQuote: Equatable, Sendable {
    public var kind: String
    public var amount: Double
    public var termMonths: Int
    public var minimum: Double
    public var maximum: Double
    public var minTermMonths: Int
    public var maxTermMonths: Int
    public var creditBand: String
    public var yearlyRate: Double
    public var feeRate: Double
    public var fee: Double
    public var disbursal: Double
    public var monthlyPayment: Double
    public var totalRepaid: Double
    public var totalInterest: Double
    public var firstPaymentText: String
    public var paymentDayText: String
    public var schedule: [LoanScheduleRow]
    public var refusal: String?
    public var needsIncomeProof: Bool
    public var security: AssetRef?

    public init(kind: String, amount: Double, termMonths: Int, minimum: Double, maximum: Double, minTermMonths: Int, maxTermMonths: Int,
                creditBand: String, yearlyRate: Double, feeRate: Double, fee: Double, disbursal: Double, monthlyPayment: Double, totalRepaid: Double,
                totalInterest: Double, firstPaymentText: String, paymentDayText: String, schedule: [LoanScheduleRow], refusal: String?,
                needsIncomeProof: Bool, security: AssetRef? = nil) {
        self.kind = kind
        self.amount = amount
        self.termMonths = termMonths
        self.minimum = minimum
        self.maximum = maximum
        self.minTermMonths = minTermMonths
        self.maxTermMonths = maxTermMonths
        self.creditBand = creditBand
        self.yearlyRate = yearlyRate
        self.feeRate = feeRate
        self.fee = fee
        self.disbursal = disbursal
        self.monthlyPayment = monthlyPayment
        self.totalRepaid = totalRepaid
        self.totalInterest = totalInterest
        self.firstPaymentText = firstPaymentText
        self.paymentDayText = paymentDayText
        self.schedule = schedule
        self.refusal = refusal
        self.needsIncomeProof = needsIncomeProof
        self.security = security
    }
}

public enum LoanApplicationOutcome: Equatable, Sendable {
    case approved(loanID: Int, fee: Double, disbursed: Double)
    case refused(String)
}

public extension Banking {
    static func arrangementFeeRate(credit: Double) -> Double { creditMargin(credit) * 0.25 }
}

public extension GameEngine {
    static var loanTermRange: ClosedRange<Int> { (loanTermChoices.min() ?? 12)...(loanTermChoices.max() ?? 120) }

    private var accountCurrency: Currency { context.currency(state.homeCountryCode, state) }

    func wholeLoanAmount(_ v: Double) -> Double {
        let cur = accountCurrency
        return (v / cur.rate).rounded() * cur.rate
    }

    func loanShare(_ share: Double, of a: LoanAssessment) -> Double {
        let cur = accountCurrency
        let whole = (a.maximum * share / cur.rate).rounded(.down) * cur.rate
        return min(a.maximum, max(a.minimum, whole))
    }

    static func monthEndDate(fromWeek week: Int) -> (week: Int, day: Int) {
        var w = week
        while !GameCalendar.isMonthEnd(week: w) { w += 1 }
        let m = GameCalendar.date(week: w).month
        var d = 0
        while d < 6, GameCalendar.date(week: w, dayOffset: d + 1).month == m { d += 1 }
        return (w, d)
    }

    func loanApplicationQuote(kind: String, amount: Double, termMonths: Int, security: AssetRef? = nil) -> LoanApplicationQuote {
        let range = Self.loanTermRange
        let term = min(max(termMonths, range.lowerBound), range.upperBound)
        let q = loanQuote(kind: kind, amount: amount, termMonths: term, security: security)
        let cur = accountCurrency
        let feeRate = Banking.arrangementFeeRate(credit: state.credit)
        let fee = wholeLoanAmount(max(0, amount) * feeRate)
        let minimum = cur.scaledPrice(5000)
        var rows: [LoanScheduleRow] = []
        var balance = max(0, amount)
        var cursor = Self.monthEndDate(fromWeek: state.week)
        var firstText = ""
        for n in 1...term {
            if n > 1 { cursor = Self.monthEndDate(fromWeek: cursor.week + 1) }
            let text = GameCalendar.dateString(week: cursor.week, dayOffset: cursor.day)
            if n == 1 { firstText = text }
            let interest = balance * q.yearlyRate / 12
            let principal = n == term ? balance : min(balance, max(0, q.monthlyPayment - interest))
            balance -= principal
            rows.append(LoanScheduleRow(number: n, dateText: text, payment: interest + principal, interest: interest, principal: principal, balance: max(0, balance)))
        }
        var refusal: String?
        if amount < minimum { refusal = "The bank does not lend less than \(cur.amount(minimum))." }
        else if kind != "lomb", let until = Banking.loanBanUntil(state) { refusal = "After a bankruptcy the bank lends again from \(GameCalendar.dateString(week: until))." }
        else if let late = TaxBills.blockedReason(state) { refusal = late }
        else if kind != "lomb", let until = Banking.graceUntil(state) { refusal = "The bank lends again once your grace period ends on \(GameCalendar.dateString(week: until))." }
        else if q.maximum <= 0 { refusal = "The bank would not lend to you at the moment." }
        else if amount > q.maximum { refusal = "The bank would lend at most \(cur.amount(q.maximum)) on today's figures." }
        return LoanApplicationQuote(kind: kind, amount: amount, termMonths: term, minimum: minimum, maximum: q.maximum, minTermMonths: range.lowerBound,
                                    maxTermMonths: range.upperBound, creditBand: q.creditBand, yearlyRate: q.yearlyRate, feeRate: feeRate, fee: fee,
                                    disbursal: max(0, amount - fee), monthlyPayment: q.monthlyPayment, totalRepaid: q.totalRepaid,
                                    totalInterest: q.totalInterest, firstPaymentText: firstText, paymentDayText: "Last day of each month",
                                    schedule: rows, refusal: refusal, needsIncomeProof: kind == "cons", security: security)
    }

    func loanAgreement(kind: String, amount: Double, termMonths: Int, security: AssetRef? = nil) -> [LoanClause] {
        let q = loanApplicationQuote(kind: kind, amount: amount, termMonths: termMonths, security: security)
        let cur = accountCurrency
        let borrower = state.player.name
        let pct = { (r: Double) in Figures.percent(r, decimals: 3) }
        let securityClause: [LoanClause] = kind == "secured"
            ? [LoanClause(title: "6. What you promised", body: "If you cannot pay, the bank can take what you promised it for this loan. A building must stay insured while the loan runs. If it is not, the bank can ask for all the money back.")] : []
        return [
            LoanClause(title: "1. The loan", body: "The bank lends you, \(borrower), \(cur.amount(q.amount)) for \(q.termMonths) months. You owe the full \(cur.amount(q.amount))."),
            LoanClause(title: "2. The fee", body: "The bank keeps \(cur.amount(q.fee)) as its fee. That is \(pct(q.feeRate)) of the loan. You get \(cur.amount(q.disbursal))."),
            LoanClause(title: "3. Interest", body: "You pay \(pct(q.yearlyRate)) a year today. This depends on your credit, which is \(Banking.creditWord(state.credit).lowercased()). It goes up or down when the country's main interest rate moves. Then your monthly payment changes, and the loan still ends on time."),
            LoanClause(title: "4. Paying it back", body: "You pay \(cur.amount(q.monthlyPayment)) a month at today's rate. In all you pay \(cur.amount(q.totalRepaid)), and \(cur.amount(q.totalInterest)) of that is interest. You pay on the \(q.paymentDayText.lowercased()), starting on \(q.firstPaymentText)."),
            LoanClause(title: "5. If you cannot pay", body: "If you miss a payment, your credit goes down. If you cannot pay, you get four more weeks. After that the bank sells things you own until the debt is paid."),
        ] + securityClause
    }

    @discardableResult
    mutating func applyForLoan(kind: String, amount: Double, termMonths: Int, security: AssetRef? = nil, documents: LoanDocuments, agreed: Bool, payInto: LoanPayout = .current) -> LoanApplicationOutcome {
        guard kind == "cons" || kind == "secured" else { return .refused("The bank does not offer that loan here.") }
        guard agreed else { return .refused("The agreement has to be accepted first.") }
        let squash = { (t: String) in t.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        guard !documents.fullName.trimmingCharacters(in: .whitespaces).isEmpty else { return .refused("The application needs your full name.") }
        guard squash(documents.fullName) == squash(state.player.name) else { return .refused("The name on the application does not match the name the bank holds for you.") }
        if kind == "cons", documents.incomeProof == .none { return .refused("The bank needs proof of income for a personal loan.") }
        if kind == "secured" {
            guard let record = security.flatMap({ state.holdings.record($0) }), record.owner == state.playerOwner, record.isSecurable else { return .refused("Choose a building or machine you own to secure the loan.") }
            if !record.meetsSecurityConditions { return .refused("A building that secures a loan must be insured.") }
        }
        let quote = loanApplicationQuote(kind: kind, amount: amount, termMonths: termMonths, security: security)
        if let r = quote.refusal { return .refused(r) }
        let before = Set(state.loans.map(\.id))
        switch takeLoan(kind: kind, amount: amount, termMonths: quote.termMonths, security: security) {
        case .declined: return .refused("The bank declined the loan on today's figures.")
        case .tooSmall: return .refused("The amount is below the bank's smallest loan.")
        case .ok: break
        }
        guard let loan = state.loans.first(where: { !before.contains($0.id) }) else { return .refused("The bank could not book the loan.") }
        let fee = quote.fee
        if fee > 0 { update { s, _, _ in Payments.playerPays(&s, fee, label: "Loan arrangement fee") } }
        let disbursed = amount - fee
        update { s, _, _ in
            if let li = s.loans.firstIndex(where: { $0.id == loan.id }) {
                s.loans[li].set("app", .object(["w": .number(Double(s.week)), "fee": .number(fee), "net": .number(disbursed), "into": .string("current"),
                                                "term": .number(Double(quote.termMonths)), "rate": .number(quote.yearlyRate), "name": .string(documents.fullName)]))
            }
        }
        return .approved(loanID: loan.id, fee: fee, disbursed: disbursed)
    }
}
