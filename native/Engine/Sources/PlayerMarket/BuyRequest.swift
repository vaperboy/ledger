import GameCore

public struct BuyRequest: Equatable, Sendable {
    public var listingID: Int
    public var buyer: OwnerRef
    public var quantity: Int?
    public var buyerFunds: Double
    public var today: Int
    public var buyerCountryCode: String
    public var regions: RegionTable
    public var logistics: BuyerLogistics
    public var tariff: ShippingTariff
    public var basePrice: Double
    public var bandChecked: Bool

    public init(listingID: Int, buyer: OwnerRef, quantity: Int? = nil, buyerFunds: Double, today: Int, buyerCountryCode: String, regions: RegionTable, logistics: BuyerLogistics = BuyerLogistics(), tariff: ShippingTariff = ShippingTariff(), basePrice: Double, bandChecked: Bool = true) {
        self.listingID = listingID
        self.buyer = buyer
        self.quantity = quantity
        self.buyerFunds = buyerFunds
        self.today = today
        self.buyerCountryCode = buyerCountryCode
        self.regions = regions
        self.logistics = logistics
        self.tariff = tariff
        self.basePrice = basePrice
        self.bandChecked = bandChecked
    }
}
