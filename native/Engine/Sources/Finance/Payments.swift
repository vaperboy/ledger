import Foundation
import GameCore
import Countries

public enum Payments {
    public static let missedInstalmentCreditDrop = 4.0
    static let monthlyCategories: Set<String> = ["oth", "mkt", "ins", "acc", "rent"]

    @discardableResult
    public static func companyPays(_ s: inout GameState, companyID: Int, amount: Double, category: String?, label: String? = nil, note: String? = nil) -> Bool {
        guard let i = s.companyIndex(companyID) else { return false }
        var amt = amount
        if category == "fine" {
            if let q = s.companies[i].value(CompanyKey.lawyer)["q"].isNull ? nil : s.companies[i].value(CompanyKey.lawyer)["q"].double { amt *= 1.1 - 0.45 * q }
            if s.hasHeadOffice("law") { amt *= 0.85 }
            if s.companies[i].flag("brdLaw") { amt *= 0.9 }
            if amt > 0, s.rest[StateKey.contacts]?["fineCut"].double ?? 0 != 0 { amt *= 0.5; s.rest[StateKey.contacts]?["fineCut"] = 0 }
        }
        if s.transient.simulatingWeek && s.dayMode && label == nil, let cat = category, monthlyCategories.contains(cat), s.companies[i].status.isLive {
            let a = jsRound(amt)
            if a <= 0 { return true }
            s.bills.add("other", by: companyID, a)
            book(&s, companyID: companyID, category: cat, amount: a, note: note ?? label)
            return true
        }
        amt = jsRound(amt)
        if amt <= 0 { return true }
        if Ledger.observer != nil { Ledger.cause = "pays:\(category ?? "-"):\(label ?? "")" }
        AccountingLedger.note(category: category, label: label ?? defaultLabel(category, income: false))
        Ledger.moveRaw(&s, -amt, businessID: companyID)
        if let cat = category { book(&s, companyID: companyID, category: cat, amount: amt, note: note ?? label) }
        return s.cash >= 0
    }

    static let categoryNames: [String: String] = ["rev": "Sales", "cogs": "Supplier purchases", "wages": "Payroll", "rent": "Rent", "mkt": "Marketing", "ins": "Insurance",
                                                   "oth": "Running costs", "int": "Interest", "fine": "Fines", "acc": "Accounting fees", "tax": "Tax", "loss": "Losses"]
    static func defaultLabel(_ category: String?, income: Bool) -> String { category.flatMap { categoryNames[$0] } ?? (income ? "Receipt" : "Payment") }

    public static func companyReceives(_ s: inout GameState, companyID: Int, amount: Double, category: String?, label: String?, bookInPnL: Bool = true) {
        guard s.companyIndex(companyID) != nil else { return }
        let amt = jsRound(amount)
        if Ledger.observer != nil { Ledger.cause = "gets:\(category ?? "-"):\(label ?? "")" }
        AccountingLedger.note(category: category, label: label ?? defaultLabel(category, income: true))
        Ledger.moveRaw(&s, amt, businessID: companyID)
        if let cat = category, bookInPnL { book(&s, companyID: companyID, category: cat, amount: amt, note: label) }
    }

    public static func book(_ s: inout GameState, companyID: Int, category: String, amount: Double, note: String? = nil) {
        guard let i = s.companyIndex(companyID) else { return }
        s.noteDayCost(companyID: companyID, book: category, name: note ?? "", amount: amount)
        s.books.add(category, amount)
        var activity = s.companies[i].activity
        activity.add(category, amount)
        s.companies[i].activity = activity
    }

    public static func ownerReceivesSale(_ s: inout GameState, from co: Company, amount: Double, gain: Double, label: String) {
        playerReceives(&s, amount, label: label, companyID: co.id)
        s.tax.gains += max(0, gain)
    }

    public static func playerPays(_ s: inout GameState, _ amount: Double, label: String, companyID: Int = 0) {
        Ledger.move(&s, -jsRound(amount), why: label, companyID: companyID)
    }
    public static func playerReceives(_ s: inout GameState, _ amount: Double, label: String, companyID: Int = 0) {
        Ledger.move(&s, jsRound(amount), why: label, companyID: companyID)
    }

    public static func liquid(_ s: GameState) -> Double { s.cash }

    public static func recordInvestment(_ s: inout GameState, companyID: Int, amount: Double) {
        guard let i = s.companyIndex(companyID) else { return }
        s.companies[i].ownerNetFlow += amount
        s.companies[i].injectedCapital += amount
    }

    public static func payoutRoom(_ s: GameState, _ co: Company, _ fc: FinanceContext) -> Double {
        let year = co.activityHistory.suffix(12).reduce(0) { $0 + $1.profit }
        return max(0, min(year, s.cash - fc.weeklyCost(co, s) * 2)).rounded(.down)
    }

    public enum DividendResult: Equatable, Sendable { case ok, notEnoughCash }

    public static func payDividend(_ s: inout GameState, companyID: Int, amount: Double, serverPaidPercent: Double = 0) -> DividendResult {
        guard amount.isFinite, let i = s.companyIndex(companyID) else { return .notEnoughCash }
        let co = s.companies[i]
        let outside = jsRound(amount * max(0, 1 - (co.ownership + serverPaidPercent) / 100))
        if outside <= 0 { return .ok }
        if s.cash - outside < 0 { return .notEnoughCash }
        AccountingLedger.note(category: "owner", label: "Dividend to other shareholders")
        Ledger.moveRaw(&s, -outside, businessID: companyID)
        return .ok
    }

    @discardableResult
    static func playerPaysLoanInstalment(_ s: inout GameState, interest: Double, principal: Double, loanName: String) -> Bool {
        let total = interest + principal
        Ledger.move(&s, -jsRound(total), why: "Loan payment: \(loanName)")
        s.stats.interestPaid += interest
        if s.cash < -s.overdraftLimit {
            s.credit = clamp(s.credit - missedInstalmentCreditDrop, 0, 100)
            s.note("You could not cover a loan payment in full.", tone: "bad")
            return false
        }
        return true
    }
}
