import GameCore

public enum MarketNoticeKind: String, Codable, Sendable {
    case sold, listingExpired, rentMissed, leaseNoticeGiven, leaseEnded, evicted, leaseTransferred
}

public struct MarketNotice: Equatable, Codable, Sendable {
    public var recipient: OwnerRef
    public var kind: MarketNoticeKind
    public var listingID: Int?
    public var leaseID: Int?
}
