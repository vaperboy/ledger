import GameCore

public enum PlotUse: String, Codable, CaseIterable, Sendable {
    case parking, storageYard, grazing

    public var needsFarmLand: Bool { self == .grazing }
}

public struct Plot: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var country: String
    public var city: String
    public var district: String
    public var sizeM2: Double
    public var price: Double
    public var districtIndexAtPricing: Double
    public var zoned: Bool?
    public var compact: Bool?

    public init(id: Int, country: String, city: String, district: String, sizeM2: Double, price: Double, districtIndexAtPricing: Double = 1) {
        self.id = id
        self.country = country
        self.city = city
        self.district = district
        self.sizeM2 = sizeM2
        self.price = price
        self.districtIndexAtPricing = districtIndexAtPricing
    }

    public var assetRef: AssetRef { AssetRef(kind: .plot, id: id) }

    public func fits(_ kind: BuildingKind, tuning: PropertyTuning = .bundled) -> Bool {
        sizeM2 >= tuning.spec(for: kind).plotSizeM2
    }

    public func share(_ kind: BuildingKind, tuning: PropertyTuning = .bundled) -> Double {
        let needed = tuning.spec(for: kind).plotSizeM2
        guard compact == true, needed > 0 else { return 1 }
        return min(1, max(0, sizeM2) / needed)
    }

    public func scaled(_ capacity: Int, _ kind: BuildingKind, tuning: PropertyTuning = .bundled) -> Int {
        let part = share(kind, tuning: tuning)
        return part < 1 ? max(1, Int(saturating: (Double(capacity) * part).rounded())) : capacity
    }

    public func currentValue(districtIndex: Double) -> Double {
        price * districtIndex / max(districtIndexAtPricing, 0.01)
    }
}

public enum PlotPricing {
    public static func pricePerM2(cityPriceLevel: Double, districtIndex: Double, landPriceFactor: Double = 1, tuning: PropertyTuning = .bundled) -> Double {
        tuning.plot.basePricePerM2 * max(cityPriceLevel, tuning.plot.cityPriceFloor) * districtIndex * landPriceFactor
    }

    public static func plot(id: Int, country: String, city: String, district: District, sizeM2: Double, cityPriceLevel: Double, landPriceFactor: Double = 1, tuning: PropertyTuning = .bundled) -> Plot {
        let perM2 = pricePerM2(cityPriceLevel: cityPriceLevel, districtIndex: district.valueIndex, landPriceFactor: landPriceFactor, tuning: tuning)
        return Plot(id: id, country: country, city: city, district: district.name, sizeM2: sizeM2, price: (perM2 * sizeM2).rounded(), districtIndexAtPricing: district.valueIndex)
    }

    public static func purchase(_ plot: Plot) -> [PropertyEffect] {
        [.pay(plot.price, .plotPurchase)]
    }
}
