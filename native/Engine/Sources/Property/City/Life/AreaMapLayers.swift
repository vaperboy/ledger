public enum AreaLayer: String, CaseIterable, Sendable {
    case customers, prices, noise, free
}

public enum AreaRating: String, Equatable, Sendable {
    case good, neutral, bad
}

public struct AreaMapPlace: Equatable, Sendable {
    public var footfall: Int
    public var typicalFootfall: Int
    public var price: Int
    public var pricePerM2: Int
    public var typicalPricePerM2: Int
    public var noise: Int
    public var holder: String?
    public var suits: Bool

    public init(footfall: Int, typicalFootfall: Int, price: Int, pricePerM2: Int, typicalPricePerM2: Int, noise: Int, holder: String?, suits: Bool) {
        self.footfall = footfall
        self.typicalFootfall = typicalFootfall
        self.price = price
        self.pricePerM2 = pricePerM2
        self.typicalPricePerM2 = typicalPricePerM2
        self.noise = noise
        self.holder = holder
        self.suits = suits
    }
}

public struct AreaAsker: Equatable, Sendable {
    public var player: String
    public var money: Double
    public var noisyTrade: Bool

    public init(player: String, money: Double, noisyTrade: Bool = false) {
        self.player = player
        self.money = money
        self.noisyTrade = noisyTrade
    }
}

public enum AreaMapLayers {
    public static func rating(_ layer: AreaLayer, place: AreaMapPlace, asker: AreaAsker, tuning: AreaTuning = .bundled) -> AreaRating {
        let rules = tuning.map
        func percent(_ value: Int, _ typical: Int) -> Int { typical > 0 ? value * 100 / typical : 100 }
        switch layer {
        case .customers:
            let share = percent(place.footfall, place.typicalFootfall)
            return share >= rules.goodPercent ? .good : (share <= rules.badPercent ? .bad : .neutral)
        case .prices:
            let share = percent(place.pricePerM2, place.typicalPricePerM2)
            if place.holder != asker.player && Double(place.price) > asker.money { return .bad }
            return share <= rules.badPercent ? .good : (share >= rules.goodPercent ? .bad : .neutral)
        case .noise:
            if asker.noisyTrade { return place.noise >= rules.quietBelow ? .good : .neutral }
            return place.noise < rules.quietBelow ? .good : (place.noise > rules.loudAbove ? .bad : .neutral)
        case .free:
            if let holder = place.holder { return holder == asker.player ? .neutral : .bad }
            return place.suits && Double(place.price) <= asker.money ? .good : .neutral
        }
    }
}
