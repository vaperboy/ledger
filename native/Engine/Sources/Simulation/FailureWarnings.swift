import Foundation
import GameCore
import Finance
import Businesses

public extension Failure {
    /// With `trades`, a warning is only given while what is owed is more than the companies are worth (otherwise nothing can be forced).
    static func warn(_ s: inout GameState, context: FinanceContext, trades: (any TradeCatalogProviding)? = nil) {
        if let trades, Valuation.canCoverDebts(s, trades: trades) { return }
        for i in s.companies.indices {
            let c = s.companies[i]
            guard c.status == .open || c.status == .closed, !s.isBranch(c) else { continue }
            var left: Int? = nil
            var why = ""
            let call = c.int("loanCall")
            if call > 0 && call - s.week <= 3 {
                left = min(left ?? 99, max(0, call - s.week))
                why = "the bank has called its loan and it has not caught up"
            }
            guard let weeks = left else { continue }
            let last = c.int("warnW")
            if last != 0 && s.week + 1 - last < 4 { continue }
            s.companies[i].set("warnW", s.week + 1)
            let when = weeks <= 1 ? "this week or next" : "in about \(weeks) weeks"
            let id = s.addMessage(from: "Creditors", title: "\(c.name) is about to be sold",
                                  body: "Unless something changes, its creditors will force a sale \(when): \(why). You only go bankrupt if what you owe is more than your companies are worth. Put money in, cut costs or talk to the bank now.",
                                  companyID: c.id, tone: "bad")
            if let k = s.inbox.firstIndex(where: { $0.id == id }) { s.inbox[k].isAlert = true }
        }
    }
}
