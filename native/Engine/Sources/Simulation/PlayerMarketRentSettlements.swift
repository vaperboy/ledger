import Foundation
import GameCore
import Finance
import Businesses

public enum PlayerMarketRentSettlements {
    public static let kinds: Set<String> = ["pm_rent", "pm_rent_paid", "pm_rent_missed", "pm_rent_short"]

    static func book(_ s: inout GameState, _ item: OnlineSettlement, amount: Double) -> Bool {
        guard kinds.contains(item.kind) else { return false }
        if amount.isFinite, amount != 0 {
            Ledger.move(&s, amount, why: amount > 0 ? "Rent received" : "Rent paid")
        }
        let title = item.meta["title"].string
        let tone = item.meta["tone"].string
        let received = amount > 0 || item.accountAmount > 0
        _ = s.addMessage(from: "Rent", title: title.isEmpty ? (received ? "Rent received" : "Rent") : title, body: item.label,
                         tone: tone.isEmpty ? "n" : tone, sev: tone == "bad" ? 2 : 1)
        return true
    }
}
