import Foundation
import GameCore

public enum Ledger {
    public static let statementLimit = 600

    nonisolated(unsafe) package static var observer: ((Double, Int?) -> Void)?
    nonisolated(unsafe) package static var cause: String?

    package static func moveRaw(_ s: inout GameState, _ amount: Double, businessID: Int? = nil, why: String? = nil) {
        guard amount.isFinite else { return }
        s.noteCashMove(name: why ?? AccountingLedger.pending?.label ?? "", companyID: businessID, amount: amount)
        if let o = observer { o(amount, businessID); cause = nil }
        s.cash += amount
        s.cashFlow["me", default: 0] += amount
        guard let id = businessID, let i = s.companyIndex(id) else { AccountingLedger.pending = nil; return }
        addBusinessStatementLine(&s, amount: amount, annotation: AccountingLedger.pending, companyIndex: i)
        AccountingLedger.record(&s, businessID: id, amount: amount)
    }

    package static func move(_ s: inout GameState, _ amount: Double, why: String? = nil, companyID: Int = 0) {
        moveRaw(&s, amount, why: why)
        guard amount != 0 else { return }
        ReportCounters.recordPersonal(&s, label: why, amount: amount)
        addStatementLine(&s, amount: amount, label: why ?? "Other", companyID: companyID)
    }

    package static func addStatementLine(_ s: inout GameState, amount: Double, label: String, companyID: Int) {
        let line = StatementLine(week: s.week, day: s.day, amount: (amount * 100).rounded() / 100, label: label, companyID: companyID, balanceAfter: jsRound(s.cash))
        s.statement.insert(line, at: 0)
        if s.statement.count > statementLimit { s.statement.removeLast(s.statement.count - statementLimit) }
    }

    package static func set(_ s: inout GameState, to value: Double) {
        let d = value - s.cash
        s.cash = value
        s.cashFlow["me", default: 0] += d
    }

    public static func gaps(_ s: GameState) -> [(holder: String, difference: Double)] {
        var out: [(String, Double)] = []
        let gap = s.cash - s.openingCash - s.cashFlow.sorted(by: { $0.key < $1.key }).reduce(0) { $0 + $1.value }
        if abs(gap) > 1 { out.append(("me", gap)) }
        return out
    }
}
