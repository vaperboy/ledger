import GameCore

public struct VentureContribution: Equatable, Sendable {
    public var owner: OwnerRef
    public var cash: Double
    public var assets: [VentureAsset]
    public var businessID: Int?

    public init(owner: OwnerRef, cash: Double = 0, assets: [VentureAsset] = [], businessID: Int? = nil) {
        self.owner = owner
        self.cash = cash
        self.assets = assets
        self.businessID = businessID
    }

    public var value: Double { cash + assets.reduce(0) { $0 + $1.bookValue } }
}

public enum VentureFounding {
    public static let defaultShareCount = 1_000_000

    public static func found(id: VentureID, name: String, homeCountry: String, week: Int, contributions: [VentureContribution], totalShares: Int = defaultShareCount) -> Result<VentureOutcome, VentureError> {
        guard !name.isEmpty else { return .failure(.emptyName) }
        guard !contributions.isEmpty, totalShares > 0 else { return .failure(.noContributions) }
        let venture = id
        let ventureOwner = OwnerRef.venture(id.rawValue)
        var owners: Set<OwnerRef> = []
        var refs: Set<AssetRef> = []
        for contribution in contributions {
            guard contribution.owner != ventureOwner else { return .failure(.selfDealing) }
            guard owners.insert(contribution.owner).inserted else { return .failure(.duplicateOwner) }
            guard contribution.cash >= 0, contribution.assets.allSatisfy({ $0.bookValue >= 0 }), contribution.value > 0 else { return .failure(.invalidAmount) }
            for asset in contribution.assets where !refs.insert(asset.ref).inserted { return .failure(.duplicateAsset) }
        }
        let weights = contributions.map { VentureCents.cents($0.value) }
        let shareCounts = VentureCents.split(total: totalShares, weights: weights)
        guard shareCounts.allSatisfy({ $0 > 0 }) else { return .failure(.contributionTooSmall) }

        var table = VentureCapTable()
        var holdings: [VentureAsset] = []
        var cash = 0.0
        var effects: [VentureEffect] = []
        for (contribution, shares) in zip(contributions, shareCounts) {
            table.add(shares, to: contribution.owner)
            cash += VentureCents.rounded(contribution.cash)
            if contribution.cash > 0 {
                effects.append(.money(VentureMove(from: contribution.owner, to: ventureOwner, amount: VentureCents.rounded(contribution.cash), category: .capitalContribution)))
            }
            if !contribution.assets.isEmpty {
                holdings += contribution.assets.map { VentureAsset(ref: $0.ref, bookValue: $0.bookValue, businessID: contribution.businessID ?? $0.businessID) }
                effects.append(.assetsTransferred(VentureAssetTransfer(assets: contribution.assets.map(\.ref), from: contribution.owner, to: ventureOwner)))
            }
            effects.append(.sharesIssued(venture: venture, owner: contribution.owner, shares: shares, pricePerShare: contribution.value / Double(shares)))
            effects.append(.notice(VentureNotice(recipient: contribution.owner, venture: venture, kind: .founded, amount: contribution.value)))
        }
        let founded = Venture(id: id, name: name, homeCountry: homeCountry, cash: cash, capTable: table, foundedWeek: week, holdings: holdings)
        return .success(VentureOutcome(venture: founded, effects: effects))
    }
}
