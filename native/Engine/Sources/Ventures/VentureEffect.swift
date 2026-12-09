import GameCore

public struct VentureAssetTransfer: Equatable, Codable, Sendable {
    public var assets: [AssetRef]
    public var from: OwnerRef
    public var to: OwnerRef

    public init(assets: [AssetRef], from: OwnerRef, to: OwnerRef) {
        self.assets = assets
        self.from = from
        self.to = to
    }
}

public enum VentureNoticeKind: String, Codable, Sendable {
    case founded, sharesIssued, sharesBought, sharesSold, proposalOpened, proposalApproved, proposalRejected, dividendPaid, loanTaken, assetSold, businessMovedIn, businessMovedOut, directorChosen, taxSettled, taxArrears, debtsUnpaid, windingUp, closed
}

public struct VentureNotice: Equatable, Codable, Sendable {
    public var recipient: OwnerRef
    public var venture: VentureID
    public var kind: VentureNoticeKind
    public var amount: Double?

    public init(recipient: OwnerRef, venture: VentureID, kind: VentureNoticeKind, amount: Double? = nil) {
        self.recipient = recipient
        self.venture = venture
        self.kind = kind
        self.amount = amount
    }
}

public enum VentureEffect: Equatable, Sendable {
    case money(VentureMove)
    case assetsTransferred(VentureAssetTransfer)
    case sharesIssued(venture: VentureID, owner: OwnerRef, shares: Int, pricePerShare: Double)
    case sharesTransferred(venture: VentureID, from: OwnerRef, to: OwnerRef, shares: Int, pricePerShare: Double)
    case notice(VentureNotice)
}

public struct VentureOutcome: Equatable, Sendable {
    public var venture: Venture
    public var effects: [VentureEffect]

    public init(venture: Venture, effects: [VentureEffect]) {
        self.venture = venture
        self.effects = effects
    }
}
