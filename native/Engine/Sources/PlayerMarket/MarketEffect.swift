import GameCore

public enum MarketEffect: Equatable, Sendable {
    case money(MoneyMove)
    case goodsTransferred(GoodsTransfer)
    case assetsTransferred(AssetsTransfer)
    case deliveryScheduled(Delivery)
    case leaseStarted(Lease)
    case leaseChanged(Lease)
    case leaseEnded(Lease, LeaseEndReason)
    case loansRetained(owner: OwnerRef, loanIDs: [Int])
    case notice(MarketNotice)
}
