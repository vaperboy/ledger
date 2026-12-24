public struct CityFunder: Codable, Equatable, Sendable {
    public var name: String?
    public var amount: Int
    public var mine: Bool
    public var state: Bool
}

public struct CityFunding: Codable, Equatable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable {
        case unstarted = "none"
        case open, funded, cancelled, expired
    }

    public var fundingID: String?
    public var kind: String
    public var label: String
    public var placeID: String?
    public var target: Int
    public var minPledge: Int
    public var raised: Int
    public var status: Status
    public var expiresAt: Double?
    public var readyAt: Double?
    public var funders: [CityFunder]
    public var stateShare: Int
    public var owned: Bool
    public var owner: String?
    public var mine: Bool
    public var audience: Audience
    public var ventureID: String?

    public enum Audience: String, Codable, Sendable {
        case open, friends
    }

    enum CodingKeys: String, CodingKey {
        case fundingID = "id"
        case kind, label, placeID, target, minPledge, raised, status, expiresAt, readyAt, funders
        case stateShare, owned, owner, mine, audience, ventureID
    }

    public var id: String { fundingID ?? kind }
    public var remaining: Int { max(0, target - max(raised, stateShare)) }
    public var smallestPledge: Int { min(minPledge, remaining) }
    public var myPledge: Int { funders.filter(\.mine).reduce(0) { $0 + $1.amount } }
    public var takesPledges: Bool { (status == .unstarted || status == .open) && remaining > 0 }
    public var canWithdraw: Bool { status == .open && myPledge > 0 }
    public var canInvite: Bool { owned && mine && status == .open }

    public func accepts(_ amount: Int) -> Bool {
        takesPledges && amount >= smallestPledge && amount <= remaining
    }

    public func shareMille(of amount: Int) -> Int {
        let total = funders.reduce(0) { $0 + $1.amount }
        guard total > 0, amount > 0 else { return 0 }
        return total.dividingFullWidth(min(amount, total).multipliedFullWidth(by: 1000)).quotient
    }
}

public struct CityFunderBadge: Codable, Equatable, Sendable {
    public enum Tier: String, Codable, Sendable, CaseIterable {
        case bronze, silver, gold
    }

    public var playerID: String
    public var tier: Tier?
    public var given: Int
    public var projects: Int
}
