public struct ShippingTariff: Equatable, Codable, Sendable {
    public var perGoodsUnit: Double
    public var perEquipmentAsset: Double
    public var logisticsCostFactor: Double
    public var logisticsDaysSaved: Int

    public init(perGoodsUnit: Double = 1.0, perEquipmentAsset: Double = 200.0, logisticsCostFactor: Double = 0.7, logisticsDaysSaved: Int = 1) {
        self.perGoodsUnit = perGoodsUnit
        self.perEquipmentAsset = perEquipmentAsset
        self.logisticsCostFactor = logisticsCostFactor
        self.logisticsDaysSaved = logisticsDaysSaved
    }
}
