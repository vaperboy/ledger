import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

/// Books the two sides of a company one player sold to another, as the server recorded it.
enum PlayerCompanyDeals {
    /// The company a server listing key names in this saved game; the key is the saved game's name and the company's number.
    static func companyID(listingKey key: String, _ s: GameState) -> Int? {
        let prefix: String = "seed" + String(s.seed) + ".C"
        guard key.hasPrefix(prefix), let id = Int(key.dropFirst(prefix.count)), s.company(id)?.status.isLive == true else { return nil }
        return id
    }

    /// True when the item was handled. A sale whose company is not in this saved game is left to the plain money booking; the saved game that holds the company
    /// lets it go when the server reports it sold.
    static func book(_ s: inout GameState, _ item: OnlineSettlement, amount: Double, data: GameData, context fc: FinanceContext) -> Bool {
        if item.kind == "company_sale" {
            guard amount > 0, let id = companyID(listingKey: item.meta["listingKey"].string, s) else { return false }
            return CompanySale.completeServerSale(&s, companyID: id, price: amount, buyer: item.meta["buyer"].string.isEmpty ? "another player" : item.meta["buyer"].string,
                                                  data: data, context: fc)
        }
        guard amount < 0, item.meta["snapshot"] != .null else { return false }
        // The price leaves as the server charged it; the transfer tax is part of that charge and is not the company's price.
        let fx: Double = item.amount != 0 ? amount / item.amount : 1
        let price: Double = item.meta["price"].double * fx
        let tax: Double = -amount - price
        let snap: JSONValue = item.meta["snapshot"]
        let l: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: snap, id: item.id, ownerID: "", ownerName: item.meta["seller"].string, profileCode: "", linkKey: "",
                                                                isFriend: false, askPrice: price, expiresDay: 0, currencyCode: item.currency)
        guard case .ok = PlayerDeals.bookPurchase(&s, listing: l, paid: price, data: data, context: fc) else {
            // Nothing is charged here; the offer is kept so the server can be asked to undo the deal.
            var online: JSONValue = s.rest["online"] ?? .null
            online["failedBuys"] = .array(online["failedBuys"].array + [.string(item.meta["offerID"].string)])
            s.rest["online"] = online
            s.note("\(l.companyName) could not be handed over to you, so the purchase is being undone.", tone: "warn")
            return true
        }
        if tax > 0 { Payments.playerPays(&s, tax, label: "Transfer tax on \(l.companyName)") }
        return true
    }
}
