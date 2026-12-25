import Foundation
import GameCore
import Businesses
import Countries
import Property

public struct CityBuiltExtra: Equatable, Sendable {
    public var category: String?
    public var measures: Set<AreaMeasure>

    public init(category: String? = nil, measures: Set<AreaMeasure> = []) {
        self.category = category
        self.measures = measures
    }
}

public struct CityAreaView: Sendable {
    public let read: CityMapRead
    let map: CityNeighbourhood
    let built: [String: CityBuiltExtra]
    let rise: [String: Int]
    let plaqueStreet: String?
    let week: Int
    let seed: Int
    let typicalFootfall: Int
    let typicalPricePerM2: Int
    private let typicalRentPerM2: Int
    private let typicalBuyPerM2: Int
    private let sources: [String]
    private let spots: [String: Int]

    public init(read: CityMapRead, map: CityNeighbourhood? = nil, built: [String: CityBuiltExtra] = [:], rise: [String: Int] = [:], plaqueStreet: String? = nil, week: Int = 0) {
        self.read = read
        self.map = map ?? read.neighbourhood()
        self.built = built
        self.rise = rise
        self.plaqueStreet = plaqueStreet
        self.week = week
        seed = CityHash.text(read.countryCode + ":" + read.cityID)
        func middle(_ values: [Int]) -> Int {
            let sorted = values.sorted()
            return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
        }
        typicalFootfall = middle(read.places.map(\.place.footfall))
        typicalPricePerM2 = middle(read.places.map { Self.pricePerM2($0) })
        typicalRentPerM2 = middle(read.places.filter { Self.rented($0) }.map { Self.asked($0) })
        typicalBuyPerM2 = middle(read.places.filter { !Self.rented($0) }.map { Self.asked($0) })
        let loud = Set(AreaTuning.bundled.environment.noise.keys).union(AreaTuning.bundled.environment.smoke.keys)
        sources = read.places.filter { found in Self.category(found, built[found.id]).map { loud.contains($0) } == true }.map(\.id)
        spots = Dictionary(read.places.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    private func held(_ id: String) -> CityPlaceRead? { spots[id].map { read.places[$0] } }

    static func pricePerM2(_ found: CityPlaceRead) -> Int { found.landValue / max(1, found.place.landM2) }

    static func rented(_ found: CityPlaceRead) -> Bool {
        if let offer = found.offer { return !offer.isSale }
        return found.place.floorM2 > 0 && found.place.kind != .house
    }

    static func cost(_ found: CityPlaceRead) -> Int { found.offer?.price ?? (rented(found) ? found.monthlyRent : found.price) }

    static func asked(_ found: CityPlaceRead) -> Int {
        let size: Int = found.place.floorM2 > 0 ? found.place.floorM2 : found.place.landM2
        return cost(found) * 100 / max(1, size)
    }

    static func category(_ found: CityPlaceRead, _ extra: CityBuiltExtra?) -> String? {
        if let trade = found.holder?.trade { return trade == "taxi" ? "taxi" : CityZones.category(trade: trade) ?? trade }
        if let category = extra?.category { return category }
        switch found.place.kind {
        case .house: return found.place.floors > 2 ? "flats" : "house"
        case .office: return "office"
        case .warehouse: return "warehouse"
        case .farm: return "farm"
        case .forest: return "nature"
        case .emptyPlot, .shopBuilding: return nil
        }
    }

    public static func street(_ address: String) -> String {
        address.split(separator: " ").filter { part in !part.contains { $0.isNumber } }.joined(separator: " ").trimmingCharacters(in: .punctuationCharacters)
    }

    private func neighbour(_ found: CityPlaceRead, distance: Int) -> AreaNeighbour? {
        let extra = built[found.id]
        guard let category = Self.category(found, extra) else { return nil }
        return AreaNeighbour(key: CityHash.text(found.id), category: category, trade: found.holder?.trade, distance: distance, m2: found.place.usableM2,
                             filtered: extra?.measures.contains(.filters) == true, solar: extra?.measures.contains(.solarRoof) == true)
    }

    private func centre(_ id: String) -> CityStreetPoint? {
        map.plan.spots[id].map { CityStreetPoint(x: $0.x + $0.side * CityPlan.cell / 2, y: $0.y + $0.side * CityPlan.cell / 2) }
    }

    private func away(_ from: CityStreetPoint, _ to: CityStreetPoint) -> Int { abs(from.x - to.x) + abs(from.y - to.y) }

    private func parks(near id: String) -> [AreaNeighbour] {
        guard let spot = centre(id) else { return [] }
        let reach = AreaTuning.bundled.environment.reach
        return map.plan.parks.enumerated().compactMap { (number: Int, rect: CityPlanRect) -> AreaNeighbour? in
            let dx = max(0, max(rect.x - spot.x, spot.x - rect.x - rect.width))
            let dy = max(0, max(rect.y - spot.y, spot.y - rect.y - rect.depth))
            return dx + dy <= reach ? AreaNeighbour(key: -1 - number, category: "park", distance: dx + dy) : nil
        }
    }

    public func neighbours(_ id: String) -> [AreaNeighbour] {
        let reach = AreaTuning.bundled.walk
        var found: [AreaNeighbour] = []
        for other in read.places where other.id != id {
            guard let distance = map.distance(id, other.id), distance <= reach, let near = neighbour(other, distance: distance) else { continue }
            found.append(near)
        }
        return found + parks(near: id)
    }

    public func air(_ id: String) -> AreaAir {
        let loud: [AreaNeighbour] = sources.compactMap { (source: String) -> AreaNeighbour? in
            guard source != id, let distance = map.distance(id, source), distance <= AreaTuning.bundled.environment.reach, let other = held(source) else { return nil }
            return neighbour(other, distance: distance)
        }
        return AreaEnvironment.air(loud + parks(near: id))
    }

    private func ground(_ kind: CityGroundKind, from id: String) -> Int? {
        guard let spot = centre(id) else { return nil }
        return map.plan.grounds.filter { $0.kind == kind }.flatMap(\.outline).map { away(spot, $0) }.min()
    }

    public func site(_ id: String) -> AreaSite? {
        guard let found = held(id) else { return nil }
        let place = found.place
        return AreaSite(key: CityHash.text(id), blockKey: CityHash.text("\(place.area.rawValue).\(place.block)"), area: place.area.rawValue,
                        category: Self.category(found, built[id]), landM2: place.landM2, waterDistance: ground(.water, from: id),
                        forestDistance: ground(.forest, from: id), hillDistance: ground(.hill, from: id))
    }

    public func risk(_ id: String, measures: Set<AreaMeasure>? = nil) -> AreaRiskReading {
        guard let here = site(id) else { return AreaRiskReading() }
        return AreaRisk.reading(here, neighbours: neighbours(id), measures: measures ?? built[id]?.measures ?? [], seed: seed)
    }

    public func traffic(_ id: String) -> AreaTrafficReading {
        guard let spot = centre(id), let place = held(id)?.place else { return AreaTrafficReading() }
        return AreaTraffic.reading(blockKey: CityHash.text("\(place.area.rawValue).\(place.block)"),
                                   bridgeDistance: map.plan.crossings.map { away(spot, $0) }.min(),
                                   railDistance: map.plan.rails.flatMap { $0 }.map { away(spot, $0) }.min(),
                                   week: week, seed: seed)
    }

    func shops(onStreetOf id: String) -> [AreaShop] {
        guard let here = held(id) else { return [] }
        let street = Self.street(here.place.address)
        return read.places.compactMap { (found: CityPlaceRead) -> AreaShop? in
            guard let trade = found.holder?.trade, Self.street(found.place.address) == street else { return nil }
            return AreaShop(trade: trade, owner: found.holder?.companyKey ?? found.id, openDays: AreaTuning.bundled.rise.minOpenDays,
                            weeklyCustomers: AreaTuning.bundled.rise.minWeeklyCustomers)
        }
    }

    public func streetName(_ id: String) -> String? {
        guard let here = held(id), let theme = AreaStreets.theme(shops(onStreetOf: id)) else { return nil }
        return "\(theme.name) on \(Self.street(here.place.address))"
    }

    public func riseLevel(_ id: String) -> Int {
        held(id).map { rise[Self.street($0.place.address)] ?? 0 } ?? 0
    }

    public func riseInput(street: String, renovated: Int) -> AreaRiseInput? {
        let along = read.places.filter { Self.street($0.place.address) == street }
        guard let first = along.first, typicalPricePerM2 > 0 else { return nil }
        let average = along.reduce(0) { $0 + Self.pricePerM2($1) } / along.count
        let cafes = along.filter { Self.category($0, built[$0.id]) == "food" }.map { $0.holder?.companyKey ?? $0.id }
        return AreaRiseInput(streetKey: CityHash.text(street), pricePercentOfCity: average * 100 / typicalPricePerM2, cafeOwners: cafes,
                             parks: parks(near: first.id).count, renovatedHomes: renovated)
    }

    public func footfallPercent(_ id: String, trade: String) -> Int {
        let category = trade == "taxi" ? "taxi" : CityZones.category(trade: trade) ?? trade
        let near = neighbours(id)
        let evening = (0..<7).reduce(0) { $0 + AreaCrowds.footfallPercent(near, day: week * 7 + $1, hour: 20, seed: seed) } / 7
        let crowd = AreaCrowds.earningsPercent(category, footfallPercent: evening)
        let shop = AreaShop(trade: trade, owner: id, openDays: AreaTuning.bundled.rise.minOpenDays, weeklyCustomers: AreaTuning.bundled.rise.minWeeklyCustomers)
        let lift = AreaStreets.liftPercent(shop, street: shops(onStreetOf: id))
        let rising = AreaRise.footfallPercent(level: riseLevel(id))
        let moving = AreaTraffic.footfallPercent(traffic(id))
        return min(140, max(85, crowd * lift / 100 * rising / 100 * moving / 100))
    }

    public func valuePercent(_ id: String) -> Int {
        guard let found = held(id) else { return 100 }
        let category = Self.category(found, built[id]) ?? ""
        return min(125, max(70, AreaEnvironment.valuePercent(category, air: air(id)) * AreaRise.valuePercent(level: riseLevel(id)) / 100))
    }

    public func loanPercent(_ id: String) -> Int {
        let footfall = typicalFootfall > 0 ? (held(id)?.place.footfall ?? typicalFootfall) * 100 / typicalFootfall : 100
        return AreaRisk.loanValuePercent(risk(id), footfallPercent: min(200, footfall), homeValuePercent: valuePercent(id))
    }

    public func reasons(_ id: String) -> [AreaReason] {
        guard let found = held(id) else { return [] }
        let footfall = typicalFootfall > 0 ? found.place.footfall * 100 / typicalFootfall : 100
        let price = typicalPricePerM2 > 0 ? Self.pricePerM2(found) * 100 / typicalPricePerM2 : 100
        let street = Self.street(found.place.address)
        return AreaWhy.reasons(AreaWhyInput(neighbours: neighbours(id), trade: found.holder?.trade, footfallPercent: footfall, pricePercent: price,
                                            air: air(id), risk: risk(id), riseLevel: riseLevel(id), streetName: streetName(id),
                                            traffic: traffic(id), plaque: plaqueStreet == street, home: found.place.kind == .house))
    }

    public func rating(_ layer: AreaLayer, _ id: String, money: Double) -> AreaRating {
        guard let found = held(id) else { return .neutral }
        let holder: String? = found.status == .free ? nil : found.status == .mine ? "me" : "other"
        let asked = layer == .prices
        let place = AreaMapPlace(footfall: found.place.footfall, typicalFootfall: typicalFootfall, price: asked ? Self.cost(found) : found.price,
                                 pricePerM2: asked ? Self.asked(found) : 0, typicalPricePerM2: asked ? (Self.rented(found) ? typicalRentPerM2 : typicalBuyPerM2) : 0,
                                 noise: layer == .noise ? air(id).noise : 0, holder: holder, suits: true)
        return AreaMapLayers.rating(layer, place: place, asker: AreaAsker(player: "me", money: money))
    }
}
