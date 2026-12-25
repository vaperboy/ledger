import Foundation
import GameCore
import Businesses
import Property

public struct CityServiceJob: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var placeID: String
    public var address: String
    public var area: Int
    public var x: Int
    public var y: Int
    public var kind: String
    public var stage: String
    public var government: Bool
    public var market: Int
    public var trades: [String]
    public var openedAt: Double
    public var expiresAt: Double
    public var poster: String? = nil
    public var tradeMarkets: [String: Int]? = nil
    public var nobody: Bool? = nil

    public var freeToPost: Bool { nobody == true }

    public func market(for trade: String?) -> Int { trade.flatMap { tradeMarkets?[$0] } ?? market }

    public var mark: CityJobMark {
        CityJobMark(id: id, placeID: placeID, kind: kind, openedHour: Int(openedAt / 3600), dueHour: Int(expiresAt / 3600))
    }
}

public struct CityServiceOffer: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var sort: String
    public var jobID: String?
    public var fromID: String
    public var fromCompany: String?
    public var fromName: String?
    public var toID: String
    public var toCompany: String?
    public var kind: String?
    public var listingID: String?
    public var quantity: Int?
    public var price: Int
    public var status: String
    public var acceptedBy: String?
    public var expiresAt: Double
    public var fromTrade: String? = nil
    public var rating: Double? = nil
    public var ratings: Int? = nil

    public var managerApproved: Bool { status == "approved" && acceptedBy == "manager" }
}

public struct CityServiceMute: Codable, Equatable, Sendable {
    public var fromID: String
    public var company: String
}

public struct CityServiceInbox: Codable, Equatable, Sendable {
    public var jobs: [CityServiceJob]
    public var toAnswer: [CityServiceOffer]
    public var sent: [CityServiceOffer]
    public var muted: [CityServiceMute]
    public var authority: [String: Int]
    public var lapsed: [CityServiceJob]?
    public var now: Double?

    public var waiting: Int { jobs.filter { $0.stage == "waiting" }.count + toAnswer.filter { $0.status == "open" }.count }

    public var managerOrders: [CityServiceOffer] { toAnswer.filter(\.managerApproved) }
}

public extension GameEngine {
    func cityServiceAuthority(companyID: Int) -> Int {
        guard let co = state.company(companyID), co.managerID != nil else { return 0 }
        return Int(ManagerModel.serviceLimit(of: co))
    }

    mutating func setCityServiceAuthority(companyID: Int, amount: Double) {
        update { s, _, _ in ManagerModel.setServiceLimit(&s, companyID: companyID, amount: amount) }
    }

    mutating func applyCityServiceWear(_ jobs: [CityServiceJob], hour: Int) {
        update { s, _, _ in
            let old = (s.rest[StateKey.cityServices] ?? .null).object
            var seen: [String: JSONValue] = [:]
            for job in jobs {
                guard let record = s.cityRecord(placeID: job.placeID), let building = s.building(record.ref) else { continue }
                let mark = job.mark
                let from = max(mark.openedHour, old[job.id]?.int ?? mark.openedHour)
                let (worn, _) = CityServiceJobs.waited(mark, building: building, from: from, to: max(from, hour))
                if worn.condition < building.condition { s.writeBuilding(worn, value: s.buildingValue(record.ref)) }
                seen[job.id] = .number(Double(worn.condition < building.condition ? hour : from))
            }
            s.rest[StateKey.cityServices] = seen.isEmpty ? nil : .object(seen)
        }
    }
}
