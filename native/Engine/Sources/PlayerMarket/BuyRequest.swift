import GameCore

public struct BuyRequest: Equatable, Sendable {
    public var listingID: Int
    public var buyer: OwnerRef
    public var quantity: Int?
    public var buyerFunds: Double
    public var today: Int
    public var buyerCountryCode: String
    public var distance: DistanceGroup
    public var logistics: BuyerLogistics
    public var tariff: ShippingTariff
    public var basePrice: Double

    public init(listingID: Int, buyer: OwnerRef, quantity: Int? = nil, buyerFunds: Double, today: Int, buyerCountryCode: String, distance: DistanceGroup = .near, logistics: BuyerLogistics = BuyerLogistics(), tariff: ShippingTariff = ShippingTariff(), basePrice: Double) {
        self.listingID = listingID
        self.buyer = buyer
        self.quantity = quantity
        self.buyerFunds = buyerFunds
        self.today = today
        self.buyerCountryCode = buyerCountryCode
        self.distance = distance
        self.logistics = logistics
        self.tariff = tariff
        self.basePrice = basePrice
    }
}
