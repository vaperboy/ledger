public struct GoodsTariff: Equatable, Codable, Sendable {
    public struct Good: Equatable, Codable, Sendable {
        public var volume: Double
        public var priceClass: String

        public init(volume: Double, priceClass: String) {
            self.volume = volume
            self.priceClass = priceClass
        }
    }

    public var goods: [String: Good]
    public var freightPerCubicMetre: [String: Double]
    public var handling: Double
    public var duty: [String: Double]
    public var nearDutyFactor: Double
    public var days: [String: Int]

    public init(goods: [String: Good], freightPerCubicMetre: [String: Double], handling: Double, duty: [String: Double], nearDutyFactor: Double, days: [String: Int]) {
        self.goods = goods
        self.freightPerCubicMetre = freightPerCubicMetre
        self.handling = handling
        self.duty = duty
        self.nearDutyFactor = nearDutyFactor
        self.days = days
    }

    public func freight(volume: Double, price: Double, distance: String) -> Double {
        volume * (freightPerCubicMetre[distance] ?? 0) + price * handling
    }

    public func customs(priceClass: String, price: Double, distance: String) -> Double {
        price * (duty[priceClass] ?? 0) * (distance == "near" ? nearDutyFactor : 1)
    }
}

public struct ShippingTariff: Equatable, Codable, Sendable {
    public var perGoodsUnit: Double
    public var perEquipmentAsset: Double
    public var logisticsCostFactor: Double
    public var logisticsDaysSaved: Int
    public var table: GoodsTariff?

    public init(perGoodsUnit: Double = 1.0, perEquipmentAsset: Double = 200.0, logisticsCostFactor: Double = 0.7, logisticsDaysSaved: Int = 1, table: GoodsTariff? = nil) {
        self.perGoodsUnit = perGoodsUnit
        self.perEquipmentAsset = perEquipmentAsset
        self.logisticsCostFactor = logisticsCostFactor
        self.logisticsDaysSaved = logisticsDaysSaved
        self.table = table
    }
}
