import GameCore

public enum VentureDecisions {
    public static func execute(venture: Venture, proposalID: Int) -> Result<VentureOutcome, VentureError> {
        guard let index = venture.proposals.firstIndex(where: { $0.id == proposalID }) else { return .failure(.unknownProposal) }
        let proposal = venture.proposals[index]
        guard !proposal.executed else { return .failure(.proposalAlreadyExecuted) }
        guard proposal.state(in: venture.capTable) == .approved else { return .failure(.proposalNotApproved) }
        if case .windUp = proposal.decision {} else if venture.status != .active { return .failure(.notActive) }

        let result: Result<VentureOutcome, VentureError>
        switch proposal.decision {
        case .dividend(let amount): result = VentureDividends.pay(venture: venture, amount: amount)
        case .sellAsset(let asset, let buyer, let price): result = sellAsset(venture: venture, asset: asset, buyer: buyer, price: price)
        case .takeLoan(let amount): result = VentureLoans.draw(venture: venture, amount: amount)
        case .moveBusinessIn(let business, let owner): result = VentureBusinessMoves.moveIn(venture: venture, business: business, from: owner)
        case .moveBusinessOut(let businessID, let owner, let price): result = VentureBusinessMoves.moveOut(venture: venture, businessID: businessID, to: owner, price: price)
        case .chooseDirector(let candidate): result = chooseDirector(venture: venture, candidate: candidate)
        case .windUp: result = beginWindUp(venture: venture)
        }
        guard case .success(var outcome) = result else { return result }
        outcome.venture.proposals[index].executed = true
        return .success(outcome)
    }

    private static func sellAsset(venture: Venture, asset: AssetRef, buyer: OwnerRef, price: Double) -> Result<VentureOutcome, VentureError> {
        guard let held = venture.holding(asset) else { return .failure(.unknownAsset) }
        let amount = VentureCents.rounded(price)
        guard amount >= VentureCents.rounded(held.bookValue) else { return .failure(.belowBookValue) }
        var updated = venture
        updated.holdings.removeAll { $0.ref == asset }
        updated.cash += amount
        let effects: [VentureEffect] = [
            .money(VentureMove(from: buyer, to: venture.owner, amount: amount, category: .assetSale)),
            .assetsTransferred(VentureAssetTransfer(assets: [asset], from: venture.owner, to: buyer)),
            .notice(VentureNotice(recipient: buyer, venture: venture.id, kind: .assetSold, amount: amount))
        ] + notifyHolders(of: venture, kind: .assetSold, amount: amount)
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    private static func chooseDirector(venture: Venture, candidate: OwnerRef) -> Result<VentureOutcome, VentureError> {
        guard venture.capTable.shares(of: candidate) > 0 else { return .failure(.notAHolder) }
        var updated = venture
        updated.director = candidate
        return .success(VentureOutcome(venture: updated, effects: notifyHolders(of: venture, kind: .directorChosen, amount: nil)))
    }

    private static func beginWindUp(venture: Venture) -> Result<VentureOutcome, VentureError> {
        guard venture.status == .active else { return .failure(.notActive) }
        guard venture.company == nil else { return .failure(.companyStillRun) }
        var updated = venture
        updated.status = .windingUp
        return .success(VentureOutcome(venture: updated, effects: notifyHolders(of: venture, kind: .windingUp, amount: nil)))
    }

    static func notifyHolders(of venture: Venture, kind: VentureNoticeKind, amount: Double?) -> [VentureEffect] {
        venture.capTable.holdings.map { .notice(VentureNotice(recipient: $0.owner, venture: venture.id, kind: kind, amount: amount)) }
    }
}
