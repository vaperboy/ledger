public struct AreaWhyInput: Equatable, Sendable {
    public var neighbours: [AreaNeighbour]
    public var trade: String?
    public var footfallPercent: Int
    public var pricePercent: Int
    public var air: AreaAir
    public var risk: AreaRiskReading
    public var riseLevel: Int
    public var streetName: String?
    public var traffic: AreaTrafficReading
    public var plaque: Bool
    public var home: Bool

    public init(neighbours: [AreaNeighbour], trade: String? = nil, footfallPercent: Int = 100, pricePercent: Int = 100, air: AreaAir = AreaAir(), risk: AreaRiskReading = AreaRiskReading(), riseLevel: Int = 0, streetName: String? = nil, traffic: AreaTrafficReading = AreaTrafficReading(), plaque: Bool = false, home: Bool = false) {
        self.neighbours = neighbours
        self.trade = trade
        self.footfallPercent = footfallPercent
        self.pricePercent = pricePercent
        self.air = air
        self.risk = risk
        self.riseLevel = riseLevel
        self.streetName = streetName
        self.traffic = traffic
        self.plaque = plaque
        self.home = home
    }
}

public struct AreaReason: Equatable, Sendable {
    public var text: String
    public var good: Bool
    public var weight: Int
}

public enum AreaWhy {
    private static let sameTradeWords: [String: (one: String, many: String)] = [
        "cafe": ("café", "cafés"), "restaurant": ("restaurant", "restaurants"), "barber": ("hair salon", "hair salons"),
        "gym": ("gym", "gyms"), "bakery": ("bakery", "bakeries"), "nightclub": ("nightclub", "nightclubs"),
        "kiosk": ("kiosk", "kiosks"), "boutique": ("boutique", "boutiques"), "grocery": ("grocery", "groceries"), "hotel": ("hotel", "hotels")
    ]

    public static func reasons(_ input: AreaWhyInput, tuning: AreaTuning = .bundled) -> [AreaReason] {
        let rules = tuning.why
        let walk = input.neighbours.filter { $0.distance <= tuning.walk }
        func count(_ categories: Set<String>) -> Int { walk.filter { categories.contains($0.category) }.count }
        var found: [AreaReason] = []
        func add(_ text: String, _ good: Bool, _ weight: Int) { found.append(AreaReason(text: text, good: good, weight: weight)) }

        let offices = count(["office"])
        if offices >= rules.offices { add("Many offices nearby", true, min(60, 25 + offices * 3)) }
        let homes = count(AreaEnvironment.homeCategories)
        if homes >= rules.homes { add("Many homes nearby", true, min(55, 20 + homes * 2)) }
        if let trade = input.trade {
            let same = walk.filter { $0.trade == trade }.count
            if same > 0 {
                let word = sameTradeWords[trade] ?? ("company like yours", "companies like yours")
                let many = same == 1 ? "One \(word.one)" : (same == 2 ? "Two \(word.many)" : "Several \(word.many)")
                add("\(many) close by", false, min(70, 20 + same * 12))
            }
        }
        if count(["parking"]) == 0 { add(input.home ? "No car park nearby" : "No parking", false, 22) } else { add("Parking close by", true, 14) }
        if count(["leisure"]) > 0 { add("Event venue nearby", true, 30) }
        if input.neighbours.contains(where: { $0.category == "nightclub" && $0.distance <= tuning.nextDoor }) { add("Next to a nightclub", false, 45) }
        if input.air.smoke >= tuning.map.quietBelow { add("Factory smoke nearby", false, input.air.smoke + 20) }
        if input.air.noise >= tuning.map.quietBelow { add("Noisy street", false, input.air.noise + 10) }
        if input.air.noise < tuning.map.quietBelow && input.air.smoke < tuning.map.quietBelow { add("Quiet and clean", true, 12) }
        if input.air.green > 0 { add("Park close by", true, min(40, 15 + input.air.green)) }
        if input.risk.flood >= tuning.risk.high { add("Can flood here", false, input.risk.flood / 2 + 15) }
        if input.risk.breakIn >= tuning.risk.high { add("Break-ins are common", false, input.risk.breakIn / 2 + 15) }
        if AreaRise.isUpAndComing(level: input.riseLevel, tuning: tuning) { add("Up and coming", true, input.riseLevel / 2 + 20) }
        if let name = input.streetName { add("Part of \(name)", true, 42) }
        if input.traffic.roadworks { add("Roadworks on this street", false, 48) }
        if input.traffic.rail { add("Station close by", true, 26) }
        if input.traffic.bridge { add("By a bridge", true, 18) }
        if input.plaque { add("Street of the month", true, 75) }
        if input.footfallPercent >= rules.busyPercent { add("Busy street", true, min(80, input.footfallPercent - 85)) }
        if input.footfallPercent <= rules.quietPercent { add("Few people pass by", false, min(80, 115 - input.footfallPercent)) }
        if input.pricePercent <= rules.cheapPercent { add("Cheap for this city", true, min(70, 120 - input.pricePercent)) }
        if input.pricePercent >= rules.dearPercent { add("Expensive for this city", false, min(70, input.pricePercent - 90)) }
        if input.footfallPercent > rules.quietPercent && input.footfallPercent < rules.busyPercent { add("Steady passing trade", true, 2) }
        if input.pricePercent > rules.cheapPercent && input.pricePercent < rules.dearPercent { add("Usual price for this city", true, 1) }

        return Array(found.enumerated().sorted { ($1.element.weight, $0.offset) < ($0.element.weight, $1.offset) }.map(\.element).prefix(rules.lines))
    }

    public static func lines(_ input: AreaWhyInput, tuning: AreaTuning = .bundled) -> [String] {
        reasons(input, tuning: tuning).map(\.text)
    }
}
