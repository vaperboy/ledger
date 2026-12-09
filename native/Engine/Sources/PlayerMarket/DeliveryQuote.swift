public struct DeliveryQuote: Equatable, Sendable {
    public var days: Int
    public var shippingCost: Double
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
        tariff: ShippingTariff
    ) -> DeliveryQuote? {
        guard kind == .goods || kind == .equipmentOrVehicle else { return nil }
        if fromCountryCode == toCountryCode { return DeliveryQuote(days: domesticDays, shippingCost: 0) }
        let unitRate = kind == .goods ? tariff.perGoodsUnit : tariff.perEquipmentAsset
        var cost = unitRate * Double(units) * distance.shippingMultiplier
        var days = distance.transitDays
        if logistics.qualifies {
            cost *= tariff.logisticsCostFactor
            days = max(domesticDays, days - tariff.logisticsDaysSaved)
        }
        return DeliveryQuote(days: days, shippingCost: CentRounding.cents(cost))
    }
}
