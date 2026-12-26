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
        case "company_sale", "company_stake_sale": return sold(&s, item, data: data, context: fc)
        case "company_purchase": return bought(&s, item, data: data, context: fc)
        case "company_stake_purchase": return boughtStake(&s, item, data: data, context: fc)
        case "company_bid_hold": return bid(&s, item, data: data, held: true)
        case "company_bid_release": return bid(&s, item, data: data, held: false)
        default: return false
        }
    }

    static func dropSold(_ s: inout GameState, _ row: ServerMyListing, data: GameData, context fc: FinanceContext) -> Bool {
        let held: BusinessHoldRecord? = BusinessHolds.record(s, key: row.key)
        guard let companyID = held?.companyID ?? BusinessHolds.companyID(anyStatusKey: row.key, s), let company = s.company(companyID),
              company.name == row.name, company.type == row.tradeID, company.status.isLive || company.isHeldForSale else { return false }
        if let held {
            s.restoreHold(held)
            BusinessHolds.drop(&s, listingID: held.listingID)
        }
        guard let i = s.companyIndex(companyID) else { return false }
        let co = s.companies[i]
        let gain = max(0, row.soldFor - max(0, co.injectedCapital) * co.ownership / 100)
        s.tax.gains += gain
        CompanyPackage.remove(&s, companyIndex: i)
        s.stats.companiesSold += 1
        removeListings(&s, companyID: companyID, whole: true)
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: co.name, buyer: "another player", percent: nil, price: row.soldFor, fee: 0, gain: gain, received: row.soldFor,
                                    buyerTransferTax: 0, context: fc)
        return true
    }

    private static func record(_ s: inout GameState, key: String, offer: String, _ value: JSONValue) {
        var online: JSONValue = s.rest[StateKey.onlineSettlements] ?? .null
        var table: [String: JSONValue] = online[key].object
        table[offer] = value
        online[key] = .object(table)
        s.rest[StateKey.onlineSettlements] = online
    }

    private static func sold(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let price: Double = item.meta["price"].double
        let fee: Double = item.meta["fee"].double
        let received: Double = item.meta["received"].isNull ? max(0, price - fee) : max(0, item.meta["received"].double)
        let transfer: Double = item.meta["transferTax"].double
        let buyer: String = item.meta["buyer"].string.isEmpty ? "another player" : item.meta["buyer"].string
        let name: String = item.meta["name"].string
        let share: Double = item.meta["share"].isNull ? 1 : item.meta["share"].double
        let key: String = item.meta["listingKey"].string
        let held: BusinessHoldRecord? = BusinessHolds.record(s, key: key)
        guard let companyID = held?.companyID ?? BusinessHolds.companyID(anyStatusKey: key, s), s.company(companyID) != nil else {
            s.addMessage(from: "Marketplace", title: "Sold \(name)", body: "Sold to \(buyer). \(received > 0 ? "The money is in your account." : "")", tone: "good")
            return true
        }
        if share >= 0.9999, held == nil, s.company(companyID)?.status == .sold {
            Payments.playerReceives(&s, received, label: "Sold \(name) (\(buyer))")
            OnlineSettlements.noteWalletMovement(&s, item, data: data)
            return true
        }
        let moved: Bool
        if share >= 0.9999 {
            moved = finishWhole(&s, companyID: companyID, held: held, packaged: item.meta["package"] == .bool(true), buyer: buyer, name: name, price: price, fee: fee, received: received,
                                transfer: transfer, data: data, context: fc)
        } else {
            moved = finishShare(&s, companyID: companyID, held: held, share: share, buyer: buyer, name: name, price: price, fee: fee, received: received, transfer: transfer, context: fc)
        }
        if moved { OnlineSettlements.noteWalletMovement(&s, item, data: data) }
        if let held { BusinessHolds.drop(&s, listingID: held.listingID) }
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

    private static func finishWhole(_ s: inout GameState, companyID: Int, held: BusinessHoldRecord?, packaged: Bool, buyer: String, name: String, price: Double, fee: Double, received: Double,
                                    transfer: Double, data: GameData, context fc: FinanceContext) -> Bool {
        if let held { s.restoreHold(held) }
        guard let i = s.companyIndex(companyID), s.companies[i].status.isLive else { return false }
        let co = s.companies[i]
        var gain = BusinessSaleNotice.sellerGain(s, co, received: received, percent: nil, data: data)
        var end = CompanyEnd(s, co, kind: .sold)
        end.price = price > 0 ? price : nil
        end.buyer = buyer
        if packaged {
            gain = max(0, received - max(0, co.injectedCapital) * co.ownership / 100)
            Payments.ownerReceivesSale(&s, from: co, amount: received, gain: gain, label: "Sold \(co.name) (\(buyer))")
            CompanyPackage.remove(&s, companyIndex: i)
            s.stats.companiesSold += 1
        } else if !CompanySale.completeServerSale(&s, companyID: companyID, price: received, buyer: buyer, data: data, context: fc) {
            Payments.ownerReceivesSale(&s, from: co, amount: received, gain: gain, label: "Sold \(co.name) (\(buyer))")
            s.companies[i].status = .sold
            s.stats.companiesSold += 1
        }
        if let done = s.companyIndex(companyID) { s.companies[done].end = end }
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: name.isEmpty ? co.name : name, buyer: buyer, percent: nil, price: price, fee: fee, gain: gain, received: received,
                                    buyerTransferTax: transfer, context: fc)
        return true
    }

    private static func finishShare(_ s: inout GameState, companyID: Int, held: BusinessHoldRecord?, share: Double, buyer: String, name: String, price: Double, fee: Double,
                                    received: Double, transfer: Double, context fc: FinanceContext) -> Bool {
        guard let i = s.companyIndex(companyID) else { return false }
        let total = CapTable.table(s.companies[i]).total
        let wanted: Int = held?.shares ?? Int(saturating: (Double(total) * share).rounded())
        guard let settled = CompanySale.settleServerShare(&s, companyID: companyID, heldBy: held == nil ? nil : BusinessHolds.holder, shares: wanted, to: buyer, price: price, received: received) else { return false }
        BusinessSaleNotice.postSale(&s, companyID: companyID, name: name.isEmpty ? s.companies[i].name : name, buyer: buyer, percent: settled.points, price: price, fee: fee, gain: settled.gain,
                                    received: received, buyerTransferTax: transfer, context: fc)
        return true
    }

    private static func bought(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, context fc: FinanceContext) -> Bool {
        let offer: String = item.meta["offerID"].string
        guard !offer.isEmpty, (s.rest[StateKey.onlineSettlements] ?? .null)["bought"][offer].isNull else { return true }
        let price: Double = item.meta["price"].double
        let tax: Double = item.meta["transferTax"].double
        let name: String = item.meta["name"].string
        guard price > 0 else { return failedBuy(&s, offer: offer, name: name) }
        let seller: String = item.meta["seller"].string
        let newID: Int
        let alreadyTaken: Double = item.accountAmount < 0 && s.cash < price + tax ? price + tax : 0
        var bought = name
        if item.meta["package"] != .null {
            var trial = s
            guard let id = CompanyPackage.add(&trial, package: item.meta["package"], keepTeam: true) else { return failedBuy(&s, offer: offer, name: name) }
            s = trial
            newID = id
            bought = s.company(id)?.name ?? name
            Payments.playerPays(&s, price, label: "Purchase of \(bought) from \(seller)", companyID: id)
        } else {
            let listing: PlayerDeals.CompanyListing = PlayerDeals.listing(fromSnapshot: item.meta["snapshot"], id: item.id, ownerID: "", ownerName: seller, profileCode: "",
                                                                          linkKey: "", isFriend: false, askPrice: price, expiresDay: 0, currencyCode: item.currency)
            guard item.meta["snapshot"] != .null else { return failedBuy(&s, offer: offer, name: name) }
            Ledger.moveRaw(&s, alreadyTaken)
            let result: PlayerDeals.BuyResult = PlayerDeals.bookPurchase(&s, listing: listing, paid: price, data: data, context: fc)
            Ledger.moveRaw(&s, -alreadyTaken)
            guard case .ok(let id) = result else { return failedBuy(&s, offer: offer, name: name) }
            newID = id
            bought = listing.companyName
            Dismissal.promiseTeam(&s, companyID: id)
        }
        record(&s, key: "bought", offer: offer, .number(Double(newID)))
        if tax > 0 { Payments.playerPays(&s, tax, label: "Transfer tax on \(bought)") }
        OnlineSettlements.noteWalletMovement(&s, item, data: data)
        BusinessSaleNotice.postPurchase(&s, name: bought, seller: seller, percent: nil, price: price, transferTax: tax, context: fc)
        return true
    }

    private static func bid(_ s: inout GameState, _ item: OnlineSettlement, data: GameData, held: Bool) -> Bool {
        let offer: String = item.meta["offerID"].string
        let amount: Double = max(0, item.meta["amount"].double)
        guard !offer.isEmpty, amount > 0 else { return true }
        var table: [String: JSONValue] = (s.rest[StateKey.companyBids] ?? .null).object
        if held {
            table[offer] = .number(amount)
            Payments.playerPays(&s, amount, label: "Money held for a bid")
        } else {
            table[offer] = nil
            Payments.playerReceives(&s, amount, label: "Bid money back")
        }
        s.rest[StateKey.companyBids] = table.isEmpty ? nil : .object(table)
        OnlineSettlements.noteWalletMovement(&s, item, data: data)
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
        let price: Double = item.meta["price"].double
        let tax: Double = item.meta["transferTax"].double
        let share: Double = item.meta["share"].double
        let name: String = item.meta["name"].string
        let seller: String = item.meta["seller"].string
        guard PlayerStakes.book(&s, id: item.meta["offerID"].string, company: name, seller: seller, share: share, paid: price, tax: tax) else { return true }
        OnlineSettlements.noteWalletMovement(&s, item, data: data)
        BusinessSaleNotice.postPurchase(&s, name: name, seller: seller, percent: share * 100, price: price, transferTax: tax, context: fc)
        return true
    }
}

public extension GameEngine {
    @discardableResult
    mutating func dropSoldCompanies(_ mine: [ServerMyListing]) -> Int {
        var dropped = 0
        for row in mine where row.status == "sold" && row.share >= 0.9999 {
            update { s, d, fc in
                if PlayerCompanyDeals.dropSold(&s, row, data: d, context: fc) { dropped += 1 }
            }
        }
        return dropped
    }
}
