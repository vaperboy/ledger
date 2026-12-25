import Foundation
import GameCore
import OnlineLogic
import Simulation

@MainActor
final class PlayerBusinessMarketService {
    private let online: SupabaseOnlineService

    init(online: SupabaseOnlineService) {
        self.online = online
    }

    func read() async -> (listings: [ServerBusinessListing], mine: [ServerMyListing])? {
        guard let data: Data = try? await online.rpcData("company_market", read: true),
              let value: JSONValue = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let listings: [ServerBusinessListing] = value["listings"].array.compactMap { (row: JSONValue) -> ServerBusinessListing? in Self.listing(row) }
        return (listings, value["mine"].array.map { (row: JSONValue) -> ServerMyListing in Self.mine(row) })
    }

    private static func worth(_ row: JSONValue) -> CompanyWorthParts {
        CompanyWorthParts(earnings: row["earnings"].double, assets: row["assets"].double, debts: row["debts"].double)
    }

    private static func listing(_ row: JSONValue) -> ServerBusinessListing? {
        let id: String = row["id"].string
        guard !id.isEmpty else { return nil }
        let held: JSONValue = row["myBid"]
        let bid: ServerBid? = held["id"].string.isEmpty ? nil : ServerBid(id: held["id"].string, price: held["price"].double, keepsTeam: held["keep"].bool, counter: held["counter"].double,
                                                                         counterKeepsTeam: held["counterKeep"].bool, roundsLeft: held["roundsLeft"].int)
        return ServerBusinessListing(id: id, sellerName: row["ownerName"].string, name: row["name"].string, tradeID: row["trade"].string, countryCode: row["country"].string,
                                     currency: row["currency"].string, value: row["value"].double, ask: row["ask"].double, share: row["share"].double,
                                     daysLeft: max(1, row["daysLeft"].int), snapshot: row["snapshot"],
                                     transferTaxRate: row["transferTaxRate"].isNull ? 0.02 : row["transferTaxRate"].double,
                                     feeRate: row["feeRate"].isNull ? 0.03 : row["feeRate"].double,
                                     worth: worth(row), bidCount: row["bids"].int, myBid: bid)
    }

    private static func mine(_ row: JSONValue) -> ServerMyListing {
        let bids: [ServerBid] = row["bids"].array.map { (b: JSONValue) -> ServerBid in
            ServerBid(id: b["id"].string, name: b["name"].string, level: b["level"].int, price: b["price"].double, daysLeft: b["daysLeft"].int,
                      keepsTeam: b["keep"].bool, counter: b["counter"].double, counterKeepsTeam: b["counterKeep"].bool, roundsLeft: b["countersLeft"].int)
        }
        return ServerMyListing(id: row["id"].string, key: row["key"].string, status: row["status"].string, share: row["share"].isNull ? 1 : row["share"].double,
                               name: row["name"].string, tradeID: row["trade"].string, ask: row["ask"].double, soldFor: row["soldFor"].double,
                               worth: worth(row), value: row["value"].double,
                               transferTaxRate: row["transferTaxRate"].isNull ? 0.02 : row["transferTaxRate"].double,
                               feeRate: row["feeRate"].isNull ? 0.03 : row["feeRate"].double, bids: bids)
    }

    private static func wire(_ value: JSONValue) -> Any {
        (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(value), options: [.fragmentsAllowed])) ?? NSNull()
    }

    func publish(_ offer: BusinessListingOffer) async -> String? {
        guard offer.currency.count == 3 else { return "That company cannot be listed." }
        let args: [String: Any] = [
            "p_company_key": offer.companyKey, "p_company_id": offer.companyID, "p_name": String(offer.name.prefix(60)), "p_trade": String(offer.tradeID.prefix(40)),
            "p_country": offer.countryCode.count == 2 ? offer.countryCode.uppercased() : "", "p_currency": offer.currency, "p_ask": offer.ask,
            "p_days": offer.days, "p_snapshot": Self.wire(offer.snapshot), "p_share": offer.share, "p_ownership": offer.ownership, "p_package": Self.wire(offer.package),
        ]
        do {
            _ = try await online.rpcData("publish_company_listing", args)
            return nil
        } catch OnlineError.rejected(let why) {
            return why
        } catch OnlineError.notAvailable {
            return OnlineError.notAvailableLine
        } catch {
            return "The server did not accept the listing. Try again in a minute."
        }
    }

    func withdraw(key: String) async -> String? {
        await status(of: "withdraw_company_listing", ["p_company_key": key])
    }

    func renew(key: String, days: Int) async -> String? {
        await status(of: "renew_company_listing", ["p_company_key": key, "p_days": days])
    }

    private func status(of rpc: String, _ args: [String: Any]) async -> String? {
        guard let data: Data = try? await online.rpcData(rpc, args),
              let value: JSONValue = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let status: String = value["status"].string
        return status.isEmpty ? nil : status
    }
}
