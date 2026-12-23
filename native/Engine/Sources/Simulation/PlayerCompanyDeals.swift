import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events
import PlayerMarket

enum PlayerCompanyDeals {
    static func book(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        switch item.kind {
        case "company_sale", "company_stake_sale":
            let handled: Bool = sold(&s, item, data: data, context: fc)
            if handled { leaveOnlineAccount(&s, item, data: data) }
            return handled
        case "company_purchase": return paidOnline(&s, item, data: data) { bought(&$0, item, data: data, context: fc) }
        case "company_stake_purchase": return paidOnline(&s, item, data: data) { boughtStake(&$0, item, data: data, context: fc) }
        default: return false
        }
    }

    private static func leaveOnlineAccount(_ s: inout GameState, _ item: OnlineSettlement, data: GameData) {
        guard item.meta["paidToAccount"].bool == true else { return }
        let received: Double = max(0, item.meta["received"].double * fx(item, s, data))
        if received > 0 { Ledger.move(&s, -received, why: "Kept in your online account") }
    }

    private static func paidOnline(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, _ booking: (inout GameState) -> Bool) -> Bool {
        guard item.meta["paidFromAccount"].bool == true else { return booking(&s) }
        let total: Double = max(0, (item.meta["price"].double + item.meta["transferTax"].double) * fx(item, s, data))
        let before: Double = s.cash
        Ledger.move(&s, total, why: "Paid from your online account")
        let handled: Bool = booking(&s)
        if total > 0, s.cash > before + total / 2 { Ledger.move(&s, -total, why: "Paid from your online account") }
        return handled
    }

    private static func fx(_ item: OnlineSettlement, _ s: GameState, _ data: GameData) -> Double { OnlineSettlements.rate(item.currency, s, data) }

    private static func record(_ s: inout GameState, key: String, offer: String, _ value: JSONValue) {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        var table: [String: JSONValue] = online[key].object
        table[offer] = value
        online[key] = .object(table)
        s.rest[StateKey.onlineSettlements] = online
    }

    private static func sold(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let fee: Double = item.meta["fee"].double * rate
        let received: Double = item.meta["received"].isNull ? max(0, price - fee) : max(0, item.meta["received"].double * rate)
        let transfer: Double = item.meta["transferTax"].double * rate
        let buyer: String = item.meta["buyer"].string.isEmpty ? "another player" : item.meta["buyer"].string
        let name: String = item.meta["name"].string
        let share: Double = item.meta["share"].isNull ? 1 : item.meta["share"].double
        let key: String = item.meta["listingKey"].string
        let held: BusinessHoldRecord? = BusinessHolds.record(s, key: key)
        guard let companyID = held?.companyID ?? BusinessHolds.companyID(anyStatusKey: key, s), s.company(companyID) != nil else {
            s.addMessage(from: "Marketplace", title: "Sold \(name)", body: "Sold to \(buyer). \(received > 0 ? "The money is in your account." : "")", tone: "good")
            return true
        }
        if share >= 0.9999 {
            finishWhole(&s, companyID: companyID, held: held, buyer: buyer, name: name, price: price, fee: fee, received: received, transfer: transfer, data: data, context: fc)
        } else {
            finishShare(&s, companyID: companyID, held: held, share: share, buyer: buyer, name: name, price: price, fee: fee, received: received, transfer: transfer, context: fc)
        }
        if let held {
            BusinessHolds.drop(&s, listingID: held.listingID)
            ComputerTakes.drop(&s, listingID: held.listingID)
        }
        removeListings(&s, companyID: companyID, whole: share >= 0.9999)
        return true
    }

    private static func removeListings(_ s: inout GameState, companyID: Int, whole: Bool) {
        var world = s.marketWorld
        let today = s.marketToday
        let ids: [Int] = world.market.listings.filter { listing in
            guard listing.seller == s.playerOwner, listing.isLive(on: today) else { return false }
            if whole { return listing.kind == .wholeBusiness && world.businessListings[listing.id] == companyID }
            return listing.kind == .businessShare && listing.bundle?.share?.companyID == companyID
        }.map(\.id)
        guard !ids.isEmpty else { return }
        world.market.listings.removeAll { ids.contains($0.id) }
        for id in ids { world.businessListings[id] = nil }
        s.marketWorld = world
    }

    private static func finishWhole(_ s: inout GameState, companyID: Int, held: BusinessHoldRecord?, buyer: String, name: String, price: Double, fee: Double, received: Double,
                                    transfer: Double, data: GameData, context fc: FinanceContext) {
        if let held { s.restoreHold(held) }
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive else { return }
        let co = s.companies[i]
        let gain = BusinessSaleNotice.sellerGain(s, co, received: received, percent: nil, data: data)
        if !CompanySale.completeServerSale(&s, companyID: companyID, price: received, buyer: buyer, data: data, context: fc) {
            Payments.ownerReceivesSale(&s, from: co, amount: received, gain: gain, label: "Sold \(co.name) (\(buyer))")
            s.companies[i].status = .sold
            s.stats.companiesSold += 1
        }
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: name.isEmpty ? co.name : name, buyer: buyer, percent: nil, price: price, fee: fee, gain: gain, received: received,
                                    buyerTransferTax: transfer, context: fc)
    }

    private static func finishShare(_ s: inout GameState, companyID: Int, held: BusinessHoldRecord?, share: Double, buyer: String, name: String, price: Double, fee: Double,
                                    received: Double, transfer: Double, context fc: FinanceContext) {
        guard let i = s.companyIndex(companyID) else { return }
        let total = CapTable.table(s.companies[i]).total
        let wanted: Int = held?.shares ?? Int(saturating: (Double(total) * share).rounded())
        guard let settled = CompanySale.settleServerShare(&s, companyID: companyID, heldBy: held == nil ? nil : BusinessHolds.holder, shares: wanted, to: buyer, price: price, received: received) else { return }
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: name.isEmpty ? s.companies[i].name : name, buyer: buyer, percent: settled.points, price: price, fee: fee, gain: settled.gain,
                                    received: received, buyerTransferTax: transfer, context: fc)
    }

    private static func bought(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let offer: String = item.meta["offerID"].string
        guard !offer.isEmpty, (s.rest[StateKey.onlineSettlements] ?? .null)["bought"][offer].isNull else { return true }
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let tax: Double = item.meta["transferTax"].double * rate
        let name: String = item.meta["name"].string
        guard item.meta["snapshot"] != .null, price > 0 else { return failedBuy(&s, offer: offer, name: name) }
        let listing: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: item.meta["snapshot"], id: item.id, ownerID: "", ownerName: item.meta["seller"].string, profileCode: "",
                                                                      linkKey: "", isFriend: false, askPrice: price, expiresDay: 0, currencyCode: item.currency)
        guard case .ok(let newID) = PlayerDeals.bookPurchase(&s, listing: listing, paid: price, data: data, context: fc) else { return failedBuy(&s, offer: offer, name: listing.companyName) }
        record(&s, key: "bought", offer: offer, .number(Double(newID)))
        if tax > 0 { Payments.playerPays(&s, tax, label: "Transfer tax on \(listing.companyName)") }
        BusinessSaleNotice.postPurchase(&s, name: listing.companyName, seller: item.meta["seller"].string, percent: nil, price: price, transferTax: tax, context: fc)
        return true
    }

    private static func failedBuy(_ s: inout GameState, offer: String, name: String) -> Bool {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        online["failedBuys"] = .array(online["failedBuys"].array + [.string(offer)])
        s.rest[StateKey.onlineSettlements] = online
        s.addMessage(from: "Marketplace", title: "\(name) could not be set up", body: "The purchase went through on the server, but this game could not set up \(name). Tell support with the code \(offer).", tone: "warn")
        return true
    }

    private static func boughtStake(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let rate: Double = fx(item, s, data)
        let price: Double = item.meta["price"].double * rate
        let tax: Double = item.meta["transferTax"].double * rate
        let share: Double = item.meta["share"].double
        let name: String = item.meta["name"].string
        let seller: String = item.meta["seller"].string
        guard PlayerStakes.book(&s, id: item.meta["offerID"].string, company: name, seller: seller, share: share, paid: price, tax: tax) else { return true }
        BusinessSaleNotice.postPurchase(&s, name: name, seller: seller, percent: share * 100, price: price, transferTax: tax, context: fc)
        return true
    }
}

public extension GameEngine {
    @discardableResult
    mutating func bookServerBusinessPurchase(_ result: JSONValue) -> Bool {
        let share: Double = result["share"].isNull ? 1 : result["share"].double
        let kind: String = share >= 0.9999 ? "company_purchase" : "company_stake_purchase"
        let item = OnlineSettlement(id: "bought-" + result["offerID"].string, amount: 0, currency: result["currency"].string, kind: kind, label: "Bought a business",
                                    meta: .object(["offerID": result["offerID"], "price": result["price"], "transferTax": result["transferTax"], "seller": result["seller"],
                                                   "name": result["name"], "share": .number(share), "snapshot": result["snapshot"]]))
        var done = false
        update { s, d, fc in done = PlayerCompanyDeals.book(&s, item, data: d, context: fc) }
        return done
    }
}
