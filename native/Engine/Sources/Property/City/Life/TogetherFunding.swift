import Countries
public struct CityFunder: Codable, Equatable, Sendable {
    public var name: String?
    public var amount: Int
    public var mine: Bool
    public var state: Bool
    public var computer: Bool?
    public var tier: CityFunderBadge.Tier?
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
    public var countryCode: String?
    public var cityID: String?
    public var address: String?
    public var cost: Int?
    public var builderFee: Int?
    public var landValue: Int?
    public var invitedBy: String?
    public var workDays: Int?
    public var liftPercent: Int?

    public enum Audience: String, Codable, Sendable {
        case open, friends
    }

    enum CodingKeys: String, CodingKey {
        case fundingID = "id"
        case kind, label, placeID, target, minPledge, raised, status, expiresAt, readyAt, funders
        case stateShare, owned, owner, mine, audience, ventureID
        case countryCode, cityID, address, cost, builderFee, landValue, invitedBy, workDays, liftPercent
    }

    public var id: String { ref }
    public var ref: String { !owned ? [kind, countryCode, cityID].compactMap { $0 }.joined(separator: ".") : (fundingID ?? kind) }
    public var remaining: Int { max(0, target - max(raised, stateShare)) }
    public var smallestPledge: Int { min(minPledge, remaining) }
    public var myPledge: Int { funders.filter(\.mine).reduce(0) { $0 + $1.amount } }
    public var takesPledges: Bool { (status == .unstarted || status == .open) && remaining > 0 }
    public var canWithdraw: Bool { status == .open && myPledge > 0 }
    public var canInvite: Bool { owned && mine && status == .open }

    public func accepts(_ amount: Int) -> Bool {
        takesPledges && amount >= smallestPledge && amount <= remaining
    }

    public var givers: Int { funders.filter { !$0.state }.count }

    public func saleExample() -> Int {
        let base = (landValue ?? 0) + target
        return Int(Currency.nicePrice(Double(base + base / 4)))
    }

    public func lenderReturn(lend: Int, sale: Int) -> Int {
        guard owned, target > 0, lend > 0 else { return 0 }
        let split = CityVentureSplit.of(net: sale, loan: target, landValue: landValue ?? 0, work: (builderFee ?? 0) > 0 ? (cost ?? 0) : 0)
        return target.dividingFullWidth(min(lend, target).multipliedFullWidth(by: split.lender)).quotient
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

    public struct Helped: Codable, Equatable, Sendable, Identifiable {
        public var kind: String
        public var label: String
        public var cityID: String
        public var address: String?
        public var placeID: String?
        public var amount: Int
        public var readyAt: Double?

        public var id: String { "\(kind).\(cityID).\(placeID ?? "").\(amount)" }
    }

    public var playerID: String
    public var name: String?
    public var tier: Tier?
    public var given: Int
    public var projects: Int
    public var bronze: Int?
    public var silver: Int?
    public var gold: Int?
    public var helped: [Helped]?

    public func threshold(_ tier: Tier) -> Int? {
        switch tier {
        case .bronze: return bronze
        case .silver: return silver
        case .gold: return gold
        }
    }

    public func tier(total: Int) -> Tier? {
        Tier.allCases.last { (t: Tier) -> Bool in threshold(t).map { total >= $0 } == true }
    }

    public var next: Tier? { Tier.allCases.first { (t: Tier) -> Bool in threshold(t).map { given < $0 } == true } }
}

public struct CityPlaque: Codable, Equatable, Sendable {
    public struct Name: Codable, Equatable, Sendable {
        public var name: String?
        public var shareMille: Int
        public var mine: Bool
        public var state: Bool
        public var computer: Bool
    }

    public var label: String
    public var kind: String
    public var address: String?
    public var readyAt: Double?
    public var total: Int
    public var funders: [Name]
}

public struct CityFriendState: Codable, Equatable, Sendable {
    public var playerID: String
    public var invited: Bool
    public var gave: Int
}
