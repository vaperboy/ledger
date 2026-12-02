import Foundation
import GameCore
import Finance
import Businesses

extension CompanySale {
    public struct PlayerBuyer: Equatable, Sendable {
        public var name: String
        public var profileCode: String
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

    @discardableResult
    public static func completeServerSale(_ s: inout GameState, companyID: Int, price: Double, buyer: String, data: GameData, context fc: FinanceContext) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive,
              complete(&s, companyIndex: i, buyer: buyer, price: price, data: data, context: fc) != nil else { return false }
        withdraw(&s, companyID: companyID)
        return true
    }

    @discardableResult
    public static func completeServerStakeSale(_ s: inout GameState, companyID: Int, price: Double, buyer: String, data: GameData, context fc: FinanceContext) -> Bool {
        guard price > 0, let l = listing(s, companyID: companyID), l.pct < 100, let i = s.companyIndex(companyID), s.companies[i].status.isLive else { return false }
        sellPart(&s, companyIndex: i, pct: Double(l.pct), amount: price, buyer: buyer, data: data, context: fc)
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
        guard price >= list[k]["res"].double, offers.count < 6, !offers.contains(where: { $0["pcode"].string == buyer.profileCode }) else { return false }
        let name = buyer.name + " (player)"
        let rounded = buyer.offerID.isEmpty ? (price / 1000).rounded() * 1000 : price
        var offer: [String: JSONValue] = ["id": .number(Double(s.makeID())), "k": .string("player"), "name": .string(name), "price": .number(rounded), "note": .string(notes["player"] ?? ""),
                                          "exp": .number(Double(s.week + 2)), "ctr": .number(0), "pcode": .string(buyer.profileCode)]
        if !buyer.offerID.isEmpty { offer["srv"] = .string(buyer.offerID) }
        offers.append(.object(offer))
        list[k]["offers"] = .array(offers)
        write(&s, list)
        let co = s.companies[i]
        let stake = !list[k]["pct"].isNull && list[k]["pct"].int < 100
        s.addMessage(from: name, title: "Offer for \(co.name)", body: "\(name) offers \(fc.currency(co.countryCode, s).display(stake ? rounded : rounded * co.ownership / 100)) for your stake. The offer stands for two weeks.",
                     companyID: co.id, tone: "good")
        return true
    }
}
