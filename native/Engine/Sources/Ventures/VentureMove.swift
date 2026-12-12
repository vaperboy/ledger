import GameCore

public enum VentureMoneyCategory: String, Codable, Sendable {
    case capitalContribution, shareIssue, sharePurchase, dividend, loanDrawn, loanRepaid, assetSale, businessMoveOut, incomeTax, debtPayment, windUpPayout, setUpMoney, companySale
}

public struct VentureMove: Equatable, Codable, Sendable {
    public var from: OwnerRef?
    public var to: OwnerRef?
    public var amount: Double
    public var category: VentureMoneyCategory

    public init(from: OwnerRef?, to: OwnerRef?, amount: Double, category: VentureMoneyCategory) {
        self.from = from
        self.to = to
        self.amount = amount
        self.category = category
    }
}
