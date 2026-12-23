import Foundation
import GameCore
import Finance
import Businesses

enum CitySettlements {
    static func book(_ s: inout GameState, _ item: OnlineSettlement, amount: Double) -> Bool {
        if amount.isFinite, amount != 0 {
            Ledger.move(&s, amount, why: item.label.isEmpty ? "City" : item.label)
        }
        let title = item.meta["title"].string
        if !title.isEmpty {
            _ = s.addMessage(from: "City", title: title, body: item.label,
                             tone: item.meta["tone"].string.isEmpty ? "n" : item.meta["tone"].string, sev: 1)
        }
        return true
    }
}
