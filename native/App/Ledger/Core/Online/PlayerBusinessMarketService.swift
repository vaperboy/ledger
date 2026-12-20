import Foundation
import GameCore
import Simulation

@MainActor
final class PlayerBusinessMarketService {
    private let online: SupabaseOnlineService

    init(online: SupabaseOnlineService) {
        self.online = online
    }

    func read() async -> (listings: [ServerBusinessListing], mine: [(key: String, status: String)])? {
        guard let data: Data = try? await online.rpcData("company_market", read: true),
              let value: JSONValue = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let listings: [ServerBusinessListing] = value["listings"].array.compactMap { (row: JSONValue) -> ServerBusinessListing? in
            let id: String = row["id"].string
            guard !id.isEmpty else { return nil }
            return ServerBusinessListing(id: id, sellerName: row["ownerName"].string, name: row["name"].string, tradeID: row["trade"].string, countryCode: row["country"].string,
                                         currency: row["currency"].string, value: row["value"].double, ask: row["ask"].double, share: row["share"].double,
                                         daysLeft: max(1, row["daysLeft"].int), snapshot: row["snapshot"],
                                         transferTaxRate: row["transferTaxRate"].isNull ? 0.02 : row["transferTaxRate"].double,
                                         feeRate: row["feeRate"].isNull ? 0.03 : row["feeRate"].double)
        }
        let mine: [(key: String, status: String)] = value["mine"].array.map { (row: JSONValue) -> (key: String, status: String) in (row["key"].string, row["status"].string) }
        return (listings, mine)
    }

    func publish(_ offer: BusinessListingOffer) async -> Bool {
        guard offer.currency.count == 3 else { return false }
        let snapshot: Any = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(offer.snapshot))) ?? [String: Any]()
        let args: [String: Any] = [
            "p_company_key": offer.companyKey, "p_name": String(offer.name.prefix(60)), "p_trade": String(offer.tradeID.prefix(40)),
            "p_country": offer.countryCode.count == 2 ? offer.countryCode.uppercased() : "", "p_currency": offer.currency, "p_value": offer.value, "p_ask": offer.ask,
            "p_days": offer.days, "p_snapshot": snapshot, "p_share": offer.share, "p_ownership": offer.ownership,
        ]
        return (try? await online.rpcData("publish_company_listing", args)) != nil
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
