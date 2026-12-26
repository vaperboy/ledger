import GameCore

public struct DeliveryQuote: Equatable, Sendable {
    public var days: Int
    public var shippingCost: Double

    public init(days: Int, shippingCost: Double) {
        self.days = days
        self.shippingCost = shippingCost
    }
}

public enum DeliveryPlanner {
    public static let domesticDays = 1

    public static func quote(
        kind: ListingKind,
        units: Int,
        fromCountryCode: String,
        toCountryCode: String,
        distance: DistanceGroup,
        logistics: BuyerLogistics,
        tariff: ShippingTariff,
        good: GoodID? = nil,
        unitPrice: Double = 0
    ) -> DeliveryQuote? {
        guard kind == .goods || kind == .equipmentOrVehicle else { return nil }
        if fromCountryCode == toCountryCode { return DeliveryQuote(days: domesticDays, shippingCost: 0) }
        let unitRate = kind == .goods ? tariff.perGoodsUnit : tariff.perEquipmentAsset
        var cost = unitRate * Double(units) * distance.shippingMultiplier
        var days = distance.transitDays
        var customs = 0.0
        if kind == .goods, let good, let table = tariff.table, let row = table.goods[good.rawValue] {
            cost = table.freight(volume: row.volume, price: unitPrice, distance: distance.rawValue) * Double(units)
            customs = table.customs(priceClass: row.priceClass, price: unitPrice, distance: distance.rawValue) * Double(units)
            days = table.days[distance.rawValue] ?? days
        }
        if logistics.qualifies {
            cost *= tariff.logisticsCostFactor
            days = max(domesticDays, days - tariff.logisticsDaysSaved)
        }
        return DeliveryQuote(days: days, shippingCost: CentRounding.cents(cost + customs))
    }
}
