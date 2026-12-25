import GameCore

public enum MoneyCategory: String, Codable, Sendable {
    case purchase, saleFee, shipping, rent
}

public struct MoneyMove: Equatable, Codable, Sendable {
    public var from: OwnerRef
    public var to: OwnerRef?
    public var amount: Double
    public var category: MoneyCategory
    public var goods: GoodID?

    public init(from: OwnerRef, to: OwnerRef?, amount: Double, category: MoneyCategory, goods: GoodID? = nil) {
        self.from = from
        self.to = to
        self.amount = amount
        self.category = category
        self.goods = goods
    }
}
