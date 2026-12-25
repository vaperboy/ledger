import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public enum BankAccountID: Hashable, Sendable, Identifiable {
    case personal, investments
    public var id: String {
        switch self {
        case .personal: return "personal"
        case .investments: return "investments"
        }
    }
}

public struct BankAccountRow: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case personal, investments }
    public var id: BankAccountID
    public var kind: Kind
    public var name: String
    public var detail: String
    public var balance: Double
    public var loanCount: Int
}

public struct BankAccounts: Equatable, Sendable {
    public var rows: [BankAccountRow]
    public var total: Double
    public var dueWithin30Days: Double
    public var isCovered: Bool
}

public struct BankLoan: Identifiable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var kind: String
    public var balance: Double
    public var originalAmount: Double
    public var monthlyPayment: Double
    public var yearlyRate: Double
    public var monthsLeft: Int?
}

public struct BankTransaction: Identifiable, Equatable, Sendable {
    public var id: String
    public var week: Int
    public var day: Int?
    public var dateText: String
    public var amount: Double
    public var label: String
    public var category: String
}

public struct BankStatementEntry: Identifiable, Equatable, Sendable {
    public var id: String { kind.rawValue }
    public var kind: ReportKind
    public var count: Int
    public var latestReportID: Int?
    public var latestTitle: String?
}

public struct BankStatement: Equatable, Sendable {
    public var kind: ReportKind
    public var reportID: Int
    public var title: String
    public var range: String
    public var opening: Double
    public var closing: Double
    public var lines: [BankTransaction]
    public var moneyIn: Double
    public var moneyOut: Double

    public var spending: [FinanceLine] { Self.spending(lines) }

    public static func spending(_ lines: [BankTransaction]) -> [FinanceLine] {
        var sums: [String: Double] = [:]
        for l in lines where l.amount < 0 {
            sums[l.label.components(separatedBy: " \u{00B7} ").first ?? l.label, default: 0] -= l.amount
        }
        let total = sums.values.reduce(0, +)
        return sums.map { FinanceLine(id: $0.key, label: $0.key, amount: $0.value, share: total > 0 ? $0.value / total : 0) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.id < $1.id }
    }
}

public struct BankAccountDetail: Equatable, Sendable {
    public var id: BankAccountID
    public var name: String
    public var detail: String
    public var balance: Double
    public var available: Double
    public var overdraftLimit: Double
    public var overdraftUsed: Double
    public var overdraftRate: Double?
    public var monthChange: Double?
    public var upcoming: [Obligation]
    public var recent: [BankTransaction]
    public var deposits: [DepositInfo]
    public var loans: [BankLoan]
    public var statements: [BankStatementEntry]
}

public extension GameEngine {

    func bankAccounts() -> BankAccounts {
        let s = state
        let rows: [BankAccountRow] = [
            BankAccountRow(id: .personal, kind: .personal, name: "Your account", detail: "", balance: s.accountBalance, loanCount: loans().count),
            BankAccountRow(id: .investments, kind: .investments, name: "Investments", detail: "Shares · crypto · funds", balance: investmentsValue, loanCount: 0),
        ]
        let fo = financeOverview()
        return BankAccounts(rows: rows, total: rows.reduce(0) { $0 + $1.balance }, dueWithin30Days: fo.dueWithin30Days, isCovered: fo.shortfall == 0)
    }

    func bankAccount(_ id: BankAccountID) -> BankAccountDetail? {
        let s = state
        let home = context.homeCountry(s)
        switch id {
        case .personal:
            let thisMonth = GameCalendar.monthIndex(week: s.week)
            let month = bankTransactions(.personal, limit: 4000).filter { GameCalendar.monthIndex(week: $0.week) == thisMonth }.reduce(0) { $0 + $1.amount }
            return BankAccountDetail(id: id, name: "Your account", detail: s.player.name, balance: s.accountBalance, available: max(0, s.cash + s.overdraftLimit),
                                     overdraftLimit: s.overdraftLimit, overdraftUsed: max(0, -s.cash),
                                     overdraftRate: Banking.overdraftRate(state: s, country: home, home: home, personal: true), monthChange: month,
                                     upcoming: financeOverview().upcoming, recent: bankTransactions(id, limit: 10),
                                     deposits: deposits, loans: loans(), statements: statementEntries())
        case .investments:
            return BankAccountDetail(id: id, name: "Investments", detail: "Shares · crypto · funds", balance: investmentsValue, available: investmentsValue,
                                     overdraftLimit: 0, overdraftUsed: 0, overdraftRate: nil, monthChange: nil, upcoming: [],
                                     recent: bankTransactions(id, limit: 10), deposits: [], loans: [], statements: [])
        }
    }

    func bankTransactions(_ id: BankAccountID, limit: Int = 40) -> [BankTransaction] {
        switch id {
        case .personal:
            return Array(accountLines(weeks: nil).prefix(limit))
        case .investments:
            let prefixes = ["Bought ", "Sold ", "Dividend ", "Fixed deposit", "Deposit matured"]
            return state.statement.enumerated().filter { l in !l.element.isBusinessFlow && prefixes.contains { l.element.label.hasPrefix($0) } }.prefix(limit).map { transaction($0.element, index: $0.offset) }
        }
    }

    func bankStatement(_ id: BankAccountID, kind: ReportKind, reportID: Int? = nil) -> BankStatement? {
        if id == .investments { return nil }
        let all = reports(kind)
        guard let r = reportID.map({ rid in all.first { $0.id == rid } }) ?? all.last else { return nil }
        let lines = accountLines(weeks: r.firstWeek...r.lastWeek)
        let opening = r.group.accountStart, closing = r.group.accountEnd
        return BankStatement(kind: kind, reportID: r.id, title: r.title, range: r.range, opening: opening, closing: closing, lines: lines,
                             moneyIn: lines.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }, moneyOut: -lines.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount })
    }

    private func statementEntries() -> [BankStatementEntry] {
        ReportKind.allCases.map { k in
            let r = reports(k)
            return BankStatementEntry(kind: k, count: r.count, latestReportID: r.last?.id, latestTitle: r.last?.title)
        }
    }

    private func accountLines(weeks: ClosedRange<Int>?) -> [BankTransaction] {
        state.statement.enumerated().filter { weeks?.contains($0.element.week) ?? true }.map { transaction($0.element, index: $0.offset) }
            .enumerated().sorted { a, b in a.element.week != b.element.week ? a.element.week > b.element.week : a.offset < b.offset }.map { $0.element }
    }

    private func transaction(_ l: StatementLine, index: Int) -> BankTransaction {
        BankTransaction(id: "me-\(index)", week: l.week, day: l.day, dateText: GameCalendar.dateString(week: l.week, dayOffset: l.day), amount: l.amount, label: l.label,
                        category: Self.movementKind(l.baseLabel).rawValue)
    }

    private func loans() -> [BankLoan] {
        state.loans.filter { $0.balance > 0 }.map { l in
            let p = loanPayoff(loanID: l.id)
            let inst = Banking.instalment(of: l, state: state, context: context)
            return BankLoan(id: l.id, name: l.name, kind: l.kind, balance: l.balance, originalAmount: l.originalAmount, monthlyPayment: l.kind == "start" ? l.monthlyPayment : inst.payment,
                            yearlyRate: p?.yearlyRate ?? Banking.rate(of: l, state: state), monthsLeft: loanMonthsLeft(loanID: l.id))
        }
    }

    private var investmentsValue: Double {
        [Brokerage.Kind.crypto, .fund].reduce(0) { sum, k in sum + quotes(k).reduce(0) { $0 + $1.value } }
    }
}

public struct BankTransactionDetail: Equatable, Sendable {
    public var transaction: BankTransaction
    public var who: String
    public var why: String
    public var balanceAfter: Double
}

extension GameEngine {
    public func bankTransactionDetail(id: String) -> BankTransactionDetail? {
        guard id.hasPrefix("me-"), let index = Int(id.dropFirst(3)), state.statement.indices.contains(index) else { return nil }
        let line = state.statement[index]
        let tx = transaction(line, index: index)
        let business = state.company(line.companyID)?.name
        return BankTransactionDetail(transaction: tx, who: Self.statementWho(line, business: business), why: Self.statementWhy(line, business: business),
                                     balanceAfter: line.balanceAfter)
    }

    static func statementWho(_ l: StatementLine, business: String?) -> String {
        let label = l.baseLabel
        if label.hasPrefix("Payroll") || label.hasPrefix("Back pay") { return "Your staff" }
        if label.hasPrefix("Income tax") || label.hasPrefix("Tax office") { return "The tax office" }
        if label.hasPrefix("Loan") || label.hasPrefix("Interest") || label.hasPrefix("Bank") { return "The bank" }
        if let business { return business }
        return l.amount >= 0 ? "Paid in to you" : "Paid out by you"
    }

    static func statementWhy(_ l: StatementLine, business: String?) -> String {
        let label = l.baseLabel
        let place = business.map { " at " + $0 } ?? ""
        if label.hasPrefix("Payroll") { return "Wages and pay-related costs for your staff\(place)." }
        if label.hasPrefix("Back pay") { return "Wages that were owed to your staff\(place)." }
        if label == "Rent" { return "Rent for the building\(place)." }
        if label.hasPrefix("Monthly bills") { return "Monthly bills for the business\(place): power, water and the like." }
        if label.hasPrefix("Suppliers and costs") { return "Stock and running costs for the business\(place)." }
        if label.hasPrefix("Tax office") { return "Personal tax." }
        if label.hasPrefix("Income tax") { return "Tax on your profit." }
        if label == "Dividend" { return "A share of a company's profit paid to its owners." }
        if label == "Share capital paid in" { return "Money you put into a company as its owner." }
        if label.hasPrefix("Bought ") { return "You bought this with money from your account." }
        if label.hasPrefix("Sold ") { return "You sold this and the money came into your account." }
        let clean = label.trimmingCharacters(in: .whitespaces)
        let name = clean.isEmpty ? "this payment" : clean
        return l.amount >= 0 ? "Money came into your account for \(name)\(place)." : "Money left your account for \(name)\(place)."
    }
}
