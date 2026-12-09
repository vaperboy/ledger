import GameCore

public enum VentureDecision: Equatable, Codable, Sendable {
    case dividend(amount: Double)
    case sellAsset(asset: AssetRef, buyer: OwnerRef, price: Double)
    case takeLoan(amount: Double)
    case moveBusinessIn(business: VentureBusiness, from: OwnerRef)
    case moveBusinessOut(businessID: Int, to: OwnerRef, price: Double)
    case chooseDirector(OwnerRef)
    case windUp
}

public enum VentureProposalState: String, Codable, Sendable {
    case open, approved, rejected, executed
}

public struct VentureTally: Equatable, Sendable {
    public var yesShares: Int
    public var noShares: Int
    public var totalShares: Int

    public var isApproved: Bool { yesShares * 2 > totalShares }
    public var isRejected: Bool { noShares * 2 >= totalShares }
}

public struct VentureProposal: Equatable, Codable, Sendable {
    public var id: Int
    public var decision: VentureDecision
    public var proposer: OwnerRef
    public var yes: [OwnerRef]
    public var no: [OwnerRef]
    public var executed: Bool

    public init(id: Int, decision: VentureDecision, proposer: OwnerRef, yes: [OwnerRef] = [], no: [OwnerRef] = [], executed: Bool = false) {
        self.id = id
        self.decision = decision
        self.proposer = proposer
        self.yes = yes
        self.no = no
        self.executed = executed
    }

    public func tally(in table: VentureCapTable) -> VentureTally {
        VentureTally(yesShares: yes.reduce(0) { $0 + table.shares(of: $1) }, noShares: no.reduce(0) { $0 + table.shares(of: $1) }, totalShares: table.totalShares)
    }

    public func state(in table: VentureCapTable) -> VentureProposalState {
        if executed { return .executed }
        let tally = tally(in: table)
        if tally.isApproved { return .approved }
        if tally.isRejected { return .rejected }
        return .open
    }
}
