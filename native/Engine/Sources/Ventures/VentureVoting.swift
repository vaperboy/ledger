import GameCore

public enum VentureVoting {
    public static func propose(venture: Venture, by proposer: OwnerRef, decision: VentureDecision) -> Result<VentureOutcome, VentureError> {
        guard venture.status != .closed else { return .failure(.notActive) }
        guard venture.capTable.shares(of: proposer) > 0 else { return .failure(.notAHolder) }
        if let invalid = validate(decision, in: venture, proposer: proposer) { return .failure(invalid) }
        var updated = venture
        let proposal = VentureProposal(id: venture.nextProposalID, decision: decision, proposer: proposer, yes: [proposer])
        updated.proposals.append(proposal)
        updated.nextProposalID += 1
        var effects: [VentureEffect] = venture.capTable.holdings.map {
            .notice(VentureNotice(recipient: $0.owner, venture: venture.id, kind: .proposalOpened))
        }
        effects += settlementNotices(for: proposal, in: updated, before: .open)
        return .success(VentureOutcome(venture: updated, effects: effects))
    }

    public static func vote(venture: Venture, proposalID: Int, voter: OwnerRef, approve: Bool) -> Result<VentureOutcome, VentureError> {
        guard let index = venture.proposals.firstIndex(where: { $0.id == proposalID }) else { return .failure(.unknownProposal) }
        guard venture.capTable.shares(of: voter) > 0 else { return .failure(.notAHolder) }
        var proposal = venture.proposals[index]
        guard !proposal.executed else { return .failure(.proposalAlreadyExecuted) }
        guard !proposal.yes.contains(voter), !proposal.no.contains(voter) else { return .failure(.alreadyVoted) }
        let before = proposal.state(in: venture.capTable)
        if approve { proposal.yes.append(voter) } else { proposal.no.append(voter) }
        var updated = venture
        updated.proposals[index] = proposal
        return .success(VentureOutcome(venture: updated, effects: settlementNotices(for: proposal, in: updated, before: before)))
    }

    static func validate(_ decision: VentureDecision, in venture: Venture, proposer: OwnerRef) -> VentureError? {
        switch decision {
        case .dividend(let amount):
            guard amount > 0 else { return .invalidAmount }
            guard venture.board == proposer else { return .notTheBoard }
        case .sellAsset(let asset, let buyer, let price):
            guard venture.holding(asset) != nil else { return .unknownAsset }
            guard price >= 0 else { return .invalidAmount }
            guard buyer != venture.owner else { return .selfDealing }
        case .takeLoan(let amount):
            guard amount > 0 else { return .invalidAmount }
        case .moveBusinessIn(let business, let owner):
            guard !business.assets.isEmpty, business.assets.allSatisfy({ $0.bookValue >= 0 }), business.bookValue > 0 else { return .invalidAmount }
            guard !venture.holdings.contains(where: { $0.businessID == business.id }) else { return .businessExists }
            guard owner != venture.owner else { return .selfDealing }
        case .moveBusinessOut(let businessID, let owner, let price):
            guard !venture.business(businessID).isEmpty else { return .unknownBusiness }
            guard price >= 0 else { return .invalidAmount }
            guard owner != venture.owner else { return .selfDealing }
        case .chooseDirector(let candidate):
            guard venture.capTable.shares(of: candidate) > 0 else { return .notAHolder }
        case .windUp:
            guard venture.status == .active else { return .notActive }
        }
        return nil
    }

    private static func settlementNotices(for proposal: VentureProposal, in venture: Venture, before: VentureProposalState) -> [VentureEffect] {
        let after = proposal.state(in: venture.capTable)
        guard after != before else { return [] }
        let kind: VentureNoticeKind
        switch after {
        case .approved: kind = .proposalApproved
        case .rejected: kind = .proposalRejected
        default: return []
        }
        return venture.capTable.holdings.map { .notice(VentureNotice(recipient: $0.owner, venture: venture.id, kind: kind)) }
    }
}
