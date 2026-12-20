import Foundation
import GameCore
import Simulation

@MainActor
final class PlayerBusinessMarketService {
    private struct Sent {
        var ask: Double
        var days: Int
        var at: Date
    }

    private let online: SupabaseOnlineService
    private let clock: @MainActor () -> Date
    private var sent: [String: Sent] = [:]

    private static let heartbeat: TimeInterval = 6 * 3600

    init(online: SupabaseOnlineService, clock: @escaping @MainActor () -> Date = { Date() }) {
        self.online = online
        self.clock = clock
    }

    func read() async -> (listings: [ServerBusinessListing], mine: [(key: String, status: String)])? {
        guard let data: Data = try? await online.rpcData("company_market", read: true),
              let value: JSONValue = try? JSONDecoder().decode(JSONValue.self, from: data) else { return nil }
        let listings: [ServerBusinessListing] = value["listings"].array.compactMap { (row: JSONValue) -> ServerBusinessListing? in
            let id: String = row["id"].string
            guard !id.isEmpty else { return nil }
            return ServerBusinessListing(id: id, sellerName: row["ownerName"].string, name: row["name"].string, tradeID: row["trade"].string, countryCode: row["country"].string,
                                         currency: row["currency"].string, value: row["value"].double, ask: row["ask"].double, share: row["share"].double,
                                         daysLeft: max(1, row["daysLeft"].int), snapshot: row["snapshot"])
        }
        let mine: [(key: String, status: String)] = value["mine"].array.map { (row: JSONValue) -> (key: String, status: String) in (row["key"].string, row["status"].string) }
        return (listings, mine)
    }

    func publish(_ offers: [BusinessListingOffer], mine: [(key: String, status: String)]) async {
        let now: Date = clock()
        for offer in offers {
            let due: Bool = {
                guard let known = sent[offer.companyKey] else { return true }
                return known.days != offer.days || abs(known.ask - offer.ask) > 0.005 || now.timeIntervalSince(known.at) > Self.heartbeat
            }()
            guard due, offer.currency.count == 3 else { continue }
            let snapshot: Any = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(offer.snapshot))) ?? [String: Any]()
            let args: [String: Any] = [
                "p_company_key": offer.companyKey, "p_name": String(offer.name.prefix(60)), "p_trade": String(offer.tradeID.prefix(40)),
                "p_country": offer.countryCode.count == 2 ? offer.countryCode.uppercased() : "", "p_currency": offer.currency, "p_value": offer.value, "p_ask": offer.ask,
                "p_days": offer.days, "p_snapshot": snapshot, "p_share": offer.share, "p_ownership": offer.ownership,
            ]
            if (try? await online.rpcData("publish_company_listing", args)) != nil {
                sent[offer.companyKey] = Sent(ask: offer.ask, days: offer.days, at: now)
            }
        }
        let live: Set<String> = Set(offers.map(\.companyKey))
        for row in mine where row.status == "open" && !live.contains(row.key) {
            if (try? await online.rpcData("withdraw_company_listing", ["p_company_key": row.key])) != nil { sent[row.key] = nil }
        }
        sent = sent.filter { live.contains($0.key) }
    }
}
