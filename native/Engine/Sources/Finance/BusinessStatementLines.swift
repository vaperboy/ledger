import Foundation
import GameCore

extension Ledger {
    static let mergeSearchDepth = 80
    static let salesLabels: Set<String> = ["Sales at the till", "Customer invoices paid", "Sales"]

    static func businessLineLabel(_ annotation: AccountingLedger.Annotation?, amount: Double) -> String {
        let label = annotation?.label ?? ""
        if amount > 0 && (annotation?.category == "rev" || salesLabels.contains(label)) { return "Sales" }
        if label.isEmpty || label == "Receipt" || label == "Payment" { return amount > 0 ? "Money in" : "Money out" }
        return label
    }

    static func addBusinessStatementLine(_ s: inout GameState, amount: Double, annotation: AccountingLedger.Annotation?, companyIndex i: Int) {
        let rounded = jsRound(amount)
        guard rounded != 0 else { return }
        let base = businessLineLabel(annotation, amount: amount)
        let label = "\(base) \u{00B7} \(s.companies[i].name)"
        let companyID = s.companies[i].id
        let sign = rounded > 0
        let search = min(mergeSearchDepth, s.statement.count)
        for k in 0..<search {
            let line = s.statement[k]
            if line.week != s.week || line.day != s.day { break }
            guard line.isBusinessFlow, line.companyID == companyID, line.label == label, (line.amount > 0) == sign else { continue }
            var merged = line
            merged.raw["a"] = .number(jsRound(line.amount + rounded))
            merged.raw["bal"] = .number(jsRound(s.cash))
            s.statement.remove(at: k)
            s.statement.insert(merged, at: 0)
            return
        }
        var line = StatementLine(week: s.week, day: s.day, amount: rounded, label: label, companyID: companyID, balanceAfter: jsRound(s.cash))
        line.raw["biz"] = .bool(true)
        line.raw["bl"] = .string(base)
        line.raw["cat"] = .string(annotation?.category ?? "-")
        s.statement.insert(line, at: 0)
        if s.statement.count > statementLimit { s.statement.removeLast(s.statement.count - statementLimit) }
    }
}
