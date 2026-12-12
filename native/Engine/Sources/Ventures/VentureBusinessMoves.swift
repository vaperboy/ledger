import GameCore

public enum VentureBusinessMoves {
    static func moveIn(venture: Venture, business: VentureBusiness, from owner: OwnerRef) -> Result<VentureOutcome, VentureError> {
        guard !venture.holdings.contains(where: { $0.businessID == business.id }) else { return .failure(.businessExists) }
        guard !business.assets.contains(where: { venture.holding($0.ref) != nil }) else { return .failure(.duplicateAsset) }
        let value = VentureCents.rounded(business.bookValue)
        guard value > 0 else { return .failure(.invalidAmount) }
        let price = venture.priceAnchor
        let shares = Int(value / price)
        guard shares > 0 else { return .failure(.contributionTooSmall) }
        guard Double(shares) <= Double(venture.capTable.totalShares) * VentureShareRules.issueShareLimit else { return .failure(.issueTooLarge) }
        var updated = venture
        updated.holdings += business.assets.map { VentureAsset(ref: $0.ref, bookValue: $0.bookValue, businessID: business.id) }
        updated.capTable.add(shares, to: owner)
        let effects: [VentureEffect] = [
            .assetsTransferred(VentureAssetTransfer(assets: business.assets.map(\.ref), from: owner, to: venture.owner)),
            .sharesIssued(venture: venture.id, owner: owner, shares: shares, pricePerShare: price),
            .notice(VentureNotice(recipient: owner, venture: venture.id, kind: .businessMovedIn, amount: value))
        ]
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    static func moveOut(venture: Venture, businessID: Int, to owner: OwnerRef, price: Double) -> Result<VentureOutcome, VentureError> {
        let assets = venture.business(businessID)
        guard !assets.isEmpty else { return .failure(.unknownBusiness) }
        let amount = VentureCents.rounded(price)
        guard amount >= VentureCents.rounded(assets.reduce(0) { $0 + $1.bookValue }) else { return .failure(.belowBookValue) }
        var updated = venture
        updated.holdings.removeAll { $0.businessID == businessID }
        updated.cash += amount
        var effects: [VentureEffect] = []
        if amount > 0 {
            effects.append(.money(VentureMove(from: owner, to: venture.owner, amount: amount, category: .businessMoveOut)))
        }
        effects.append(.assetsTransferred(VentureAssetTransfer(assets: assets.map(\.ref), from: venture.owner, to: owner)))
        effects.append(.notice(VentureNotice(recipient: owner, venture: venture.id, kind: .businessMovedOut, amount: amount)))
        return .success(VentureOutcome(venture: updated, effects: effects))
    }
}
