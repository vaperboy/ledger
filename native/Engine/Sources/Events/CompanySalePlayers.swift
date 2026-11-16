import Foundation
import GameCore
import Finance
import Businesses

extension CompanySale {
    public struct PlayerBuyer: Equatable, Sendable {
        public var name: String
        public var profileCode: String
        /// The server's id for this offer when it comes from a real player; empty for an offer made on the device.
        public var offerID: String = ""
        public init(name: String, profileCode: String, offerID: String = "") { self.name = name; self.profileCode = profileCode; self.offerID = offerID }
    }

    @discardableResult
    public static func startPlayerListing(_ s: inout GameState, companyID: Int, days: Int) -> Bool {
        guard PlayerDeals.offerDays.contains(days) else { return false }
        if !SaleListings.isListed(s, companyID: companyID) {
            guard SaleListings.start(&s, companyID: companyID, route: "private", pct: 100) else { return false }
        }
        return PlayerDeals.showToPlayers(&s, companyID: companyID, days: days)
    }

    /// A sale the server recorded: the company leaves the seller's books and the price comes in, taxed on the gain like any sale. False when the company is not there to sell.
    @discardableResult
    public static func completeServerSale(_ s: inout GameState, companyID: Int, price: Double, buyer: String, data: GameData, context fc: FinanceContext) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive,
              complete(&s, companyIndex: i, buyer: buyer, price: price, data: data, context: fc) != nil else { return false }
        withdraw(&s, companyID: companyID)
        return true
    }

    @discardableResult
    public static func addPlayerOffer(_ s: inout GameState, companyID: Int, buyer: PlayerBuyer, price: Double, context fc: FinanceContext) -> Bool {
        guard price.isFinite, price > 0, !buyer.name.isEmpty, let until = PlayerDeals.playerListingUntil(s, companyID: companyID), until >= PlayerDeals.today(s),
              let i = s.companyIndex(companyID), s.companies[i].status.isLive else { return false }
        var list = s.rest["sales"]?.array ?? []
        guard let k = list.firstIndex(where: { $0["co"].int == companyID }) else { return false }
        var offers = list[k]["offers"].array.filter { s.week < $0["exp"].int }
        guard offers.count < 6, !offers.contains(where: { $0["pcode"].string == buyer.profileCode }) else { return false }
        let name = buyer.name + " (player)"
        // A server offer keeps its exact price, since that is what the buyer is charged.
        let rounded = buyer.offerID.isEmpty ? (price / 1000).rounded() * 1000 : price
        var offer: [String: JSONValue] = ["id": .number(Double(s.makeID())), "k": .string("player"), "name": .string(name), "price": .number(rounded), "note": .string(notes["player"] ?? ""),
                                          "exp": .number(Double(s.week + 2)), "ctr": .number(0), "pcode": .string(buyer.profileCode)]
        if !buyer.offerID.isEmpty { offer["srv"] = .string(buyer.offerID) }
        offers.append(.object(offer))
        list[k]["offers"] = .array(offers)
        write(&s, list)
        let co = s.companies[i]
        s.addMessage(from: name, title: "Offer for \(co.name)", body: "\(name) offers \(fc.currency(co.countryCode, s).display(rounded * co.ownership / 100)) for your stake. The offer stands for two weeks.",
                     companyID: co.id, tone: "good")
        return true
    }
}
