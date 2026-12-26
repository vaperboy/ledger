import Foundation
import Businesses

struct AgencyBidWire: Decodable, Equatable, Sendable {
    var id: String
    var agency: String
    var nerve: String
    var price: Double
    var quality: Double
    var rating: Double?
    var ratings: Int
    var jobs: Int?

    var bid: Agencies.Bid? {
        guard let n = Agencies.Nerve(rawValue: nerve), let jobs else { return nil }
        return Agencies.Bid(id: id, agency: agency, nerve: n, price: price, quality: quality, rating: rating, ratings: ratings, jobs: jobs)
    }
}

struct AgencyBriefWire: Decodable, Equatable, Sendable {
    var bids: [AgencyBidWire]
}

extension SupabaseOnlineService {
    func publishAgencies(_ list: [(key: String, name: String, quality: Double, listing: Agencies.Listing?)]) async throws {
        let rows: [[String: Any]] = list.prefix(10).map { (a: (key: String, name: String, quality: Double, listing: Agencies.Listing?)) -> [String: Any] in
            var row: [String: Any] = ["key": a.key, "name": String(a.name.prefix(60)), "quality": a.quality]
            if let l = a.listing {
                row["nerve"] = l.nerve.rawValue
                row["price"] = l.price
                row["jobs"] = l.jobs
            }
            return row
        }
        _ = try await rpcData("agency_publish", ["p_agencies": rows])
    }

    func postAgencyBrief(companyID: Int, companyName: String, brief: Agencies.Brief) async throws -> [Agencies.Bid] {
        let params: [String: Any] = ["p_request": UUID().uuidString, "p_company_key": "own.\(companyID)", "p_company_name": String(companyName.prefix(60)),
                                     "p_goal": brief.goal.rawValue, "p_crowd": brief.crowd.rawValue, "p_budget": brief.budget]
        return try decode(AgencyBriefWire.self, try await rpcData("agency_brief_post", params)).bids.compactMap(\.bid)
    }

    func rateAgency(orderID: String, stars: Int) async throws {
        _ = try await rpcData("agency_rate", ["p_order": orderID, "p_stars": stars])
    }
}
