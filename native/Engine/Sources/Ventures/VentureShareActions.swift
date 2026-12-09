import GameCore

public enum VentureShares {
    public static func issue(venture: Venture, investor: OwnerRef, shares: Int, pricePerShare: Double) -> Result<VentureOutcome, VentureError> {
        guard venture.status == .active else { return .failure(.notActive) }
        guard shares > 0 else { return .failure(.invalidShares) }
        guard investor != venture.owner else { return .failure(.selfDealing) }
        guard VentureShareRules.isPriceAllowed(pricePerShare, for: venture) else { return .failure(.priceOutsideBand) }
        let amount = VentureCents.rounded(Double(shares) * pricePerShare)
        var updated = venture
        updated.cash += amount
        updated.capTable.add(shares, to: investor)
        let effects: [VentureEffect] = [
            .money(VentureMove(from: investor, to: venture.owner, amount: amount, category: .shareIssue)),
            .sharesIssued(venture: venture.id, owner: investor, shares: shares, pricePerShare: pricePerShare),
            .notice(VentureNotice(recipient: investor, venture: venture.id, kind: .sharesBought, amount: amount))
        ]
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    public static func transfer(venture: Venture, seller: OwnerRef, buyer: OwnerRef, shares: Int, pricePerShare: Double) -> Result<VentureOutcome, VentureError> {
        guard venture.status == .active else { return .failure(.notActive) }
        guard shares > 0 else { return .failure(.invalidShares) }
        guard seller != buyer, buyer != venture.owner else { return .failure(.selfDealing) }
        guard venture.capTable.shares(of: seller) >= shares else { return .failure(.notEnoughShares) }
        guard VentureShareRules.isPriceAllowed(pricePerShare, for: venture) else { return .failure(.priceOutsideBand) }
        let amount = VentureCents.rounded(Double(shares) * pricePerShare)
        var updated = venture
        updated.capTable.remove(shares, from: seller)
        updated.capTable.add(shares, to: buyer)
        let effects: [VentureEffect] = [
            .money(VentureMove(from: buyer, to: seller, amount: amount, category: .sharePurchase)),
            .sharesTransferred(venture: venture.id, from: seller, to: buyer, shares: shares, pricePerShare: pricePerShare),
            .notice(VentureNotice(recipient: seller, venture: venture.id, kind: .sharesSold, amount: amount)),
            .notice(VentureNotice(recipient: buyer, venture: venture.id, kind: .sharesBought, amount: amount))
        ]
        return .success(VentureOutcome(venture: updated, effects: effects))
    }
}
