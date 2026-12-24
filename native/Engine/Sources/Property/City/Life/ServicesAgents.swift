import Foundation

public enum CityAgentDealKind: String, Codable, Sendable {
    case sale, letting
}

public struct CityAgentDeal: Codable, Equatable, Sendable {
    public var agentCompanyID: Int
    public var agentOwnerID: String
    public var sellerOwnerID: String
    public var buyerOwnerID: String
    public var placeID: String
    public var area: CityArea
    public var week: Int

    public init(agentCompanyID: Int, agentOwnerID: String, sellerOwnerID: String, buyerOwnerID: String, placeID: String, area: CityArea, week: Int) {
        self.agentCompanyID = agentCompanyID
        self.agentOwnerID = agentOwnerID
        self.sellerOwnerID = sellerOwnerID
        self.buyerOwnerID = buyerOwnerID
        self.placeID = placeID
        self.area = area
        self.week = week
    }
}

public struct CityAgent: Equatable, Sendable {
    public var companyID: Int
    public var ownerID: String
    public var weeklyCapacity: Int

    public init(companyID: Int, ownerID: String, weeklyCapacity: Int) {
        self.companyID = companyID
        self.ownerID = ownerID
        self.weeklyCapacity = weeklyCapacity
    }
}

public struct CityListing: Equatable, Sendable {
    public var id: String
    public var area: CityArea
    public var ownerID: String

    public init(id: String, area: CityArea, ownerID: String) {
        self.id = id
        self.area = area
        self.ownerID = ownerID
    }
}

public enum CityEstateAgents {
    public static func reputation(_ deals: [CityAgentDeal], week: Int, links: CityOwnerLinks = CityOwnerLinks(),
                                  tuning: CityServicesTuning = .bundled) -> [Int: [CityArea: Int]] {
        var found: [Int: [CityArea: Int]] = [:]
        var counted: [String: Int] = [:]
        for deal in deals.sorted(by: { ($0.week, $0.placeID, $0.agentCompanyID) < ($1.week, $1.placeID, $1.agentCompanyID) }) {
            guard deal.week <= week, week - deal.week < tuning.agents.memoryWeeks else { continue }
            let parties = [deal.sellerOwnerID, deal.buyerOwnerID]
            if deal.sellerOwnerID == deal.buyerOwnerID || parties.contains(where: { $0 == deal.agentOwnerID || links.together($0, deal.agentOwnerID) })
                || links.together(deal.sellerOwnerID, deal.buyerOwnerID) { continue }
            if let last = counted[deal.placeID], deal.week - last < tuning.agents.repeatWeeks { continue }
            counted[deal.placeID] = deal.week
            let now = found[deal.agentCompanyID]?[deal.area] ?? 0
            found[deal.agentCompanyID, default: [:]][deal.area] = min(tuning.agents.reputationCap, now + 1)
        }
        return found
    }

    public static func weight(_ companyID: Int, area: CityArea, reputation: [Int: [CityArea: Int]], tuning: CityServicesTuning = .bundled) -> Int {
        tuning.agents.baseWeight + tuning.agents.dealWeight * (reputation[companyID]?[area] ?? 0)
    }

    public static func sharePercent(_ companyID: Int, area: CityArea, agents: [CityAgent], reputation: [Int: [CityArea: Int]],
                                    tuning: CityServicesTuning = .bundled) -> Int {
        let total = agents.reduce(0) { $0 + weight($1.companyID, area: area, reputation: reputation, tuning: tuning) }
        guard total > 0, agents.contains(where: { $0.companyID == companyID }) else { return 0 }
        return weight(companyID, area: area, reputation: reputation, tuning: tuning) * 100 / total
    }

    public static func assign(_ listings: [CityListing], agents: [CityAgent], reputation: [Int: [CityArea: Int]], week: Int,
                              tuning: CityServicesTuning = .bundled) -> [String: Int] {
        var left = Dictionary(agents.map { ($0.companyID, max(0, $0.weeklyCapacity)) }, uniquingKeysWith: { a, _ in a })
        let ordered = agents.sorted { $0.companyID < $1.companyID }
        var found: [String: Int] = [:]
        for listing in listings.sorted(by: { $0.id < $1.id }) {
            let free = ordered.filter { (left[$0.companyID] ?? 0) > 0 && $0.ownerID != listing.ownerID }
            let total = free.reduce(0) { $0 + weight($1.companyID, area: listing.area, reputation: reputation, tuning: tuning) }
            guard total > 0 else { continue }
            var draw = CityHash.mix(CityHash.text(listing.id), week) % total
            for agent in free {
                draw -= weight(agent.companyID, area: listing.area, reputation: reputation, tuning: tuning)
                if draw < 0 {
                    found[listing.id] = agent.companyID
                    left[agent.companyID, default: 0] -= 1
                    break
                }
            }
        }
        return found
    }

    public static func fee(_ kind: CityAgentDealKind, value: Double, askPercent: Int = 100, tuning: CityServicesTuning = .bundled) -> Double {
        let percent = min(max(askPercent, tuning.agents.feeMinPercent), tuning.agents.feeMaxPercent)
        let market = kind == .sale ? value * Double(tuning.agents.saleFeeMille) / 1000 : value * Double(tuning.agents.letFeeMonthPercent) / 100
        return (max(0, market) * Double(percent) / 100).rounded()
    }
}
