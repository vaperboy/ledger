import GameCore
import Finance
import Businesses

enum AgencySettlements {
    static func book(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) -> Bool {
        guard item.kind.hasPrefix("agency_") else { return false }
        let amount: Double = max(0, item.meta["amount"].double)
        guard amount > 0 else { return true }
        let companyID: Int? = OnlineSettlements.companyID(fromKey: item.companyKey).flatMap { (id: Int) -> Int? in s.company(id) == nil ? nil : id }
        let name: String = item.meta["name"].string
        switch item.kind {
        case "agency_hold":
            if let companyID { Payments.companyPays(&s, companyID: companyID, amount: amount, category: "mkt", label: "Campaign by \(name)") }
            else { Payments.playerPays(&s, amount, label: "Campaign by \(name)") }
        case "agency_release":
            if let companyID {
                Payments.companyReceives(&s, companyID: companyID, amount: amount, category: nil, label: "Campaign money back")
                Payments.book(&s, companyID: companyID, category: "mkt", amount: -amount)
            } else { Payments.playerReceives(&s, amount, label: "Campaign money back") }
        case "agency_fee":
            if let companyID { Agencies.receiveFee(&s, agencyID: companyID, amount: amount, client: name) }
            else { Payments.playerReceives(&s, amount, label: "Marketing for \(name)") }
        default:
            return false
        }
        OnlineSettlements.noteWalletMovement(&s, item, data: data)
        return true
    }
}
