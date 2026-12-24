import Foundation
import Countries

public enum CityArea: Int, Codable, CaseIterable, Sendable {
    case centre, oldTown, riverside, harbour, suburbs, countryside

    public func name(tuning: CityTuning = .bundled) -> String { tuning.area(self).name }

    public func district(tuning: CityTuning = .bundled) -> String { tuning.area(self).district }
}

public enum CityPlaceKind: String, Codable, CaseIterable, Sendable {
    case emptyPlot, shopBuilding, office, warehouse, farm, forest, house
}

public enum CityRole: String, Codable, CaseIterable, Sendable {
    case home, `public`, firm, ready, plot

    public var heldByState: Bool { self == .home || self == .public }
    public var used: Bool { heldByState || self == .firm }
}

public struct CityProfile: Equatable, Hashable, Sendable {
    public var countryCode: String
    public var cityID: String
    public var population: Int
    public var rentMille: Int

    public init(countryCode: String, cityID: String, population: Int, rentMille: Int) {
        self.countryCode = countryCode
        self.cityID = cityID
        self.population = population
        self.rentMille = rentMille
    }

    public init(countryCode: String, city: Country.City) {
        self.init(countryCode: countryCode, cityID: city.id, population: Int(city.population.rounded()), rentMille: Int((city.rent * 1000).rounded()))
    }
}

public struct CityUnit: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var placeID: String
    public var floor: Int
    public var floorM2: Int
    public var uses: [String]
}

public struct CityPlace: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var area: CityArea
    public var block: Int
    public var lot: Int
    public var x: Int
    public var y: Int
    public var address: String
    public var landM2: Int
    public var floorM2: Int
    public var floors: Int
    public var kind: CityPlaceKind
    public var uses: [String]
    public var footfall: Int
    public var basePrice: Int
    public var baseRent: Int
    public var starter: Bool
    public var style: String
    public var role: CityRole
    public var civic: String?

    public static let cellM2 = 144
    public static let maxSide = 10

    public static func side(landM2: Int) -> Int {
        var side = 1
        while side < maxSide && side * side * cellM2 * 120 < landM2 * 100 { side += 1 }
        return side
    }

    public var side: Int { CityPlace.side(landM2: landM2) }

    public var usableM2: Int { floorM2 > 0 ? floorM2 : landM2 }

    public var customerCapacity: Int { floorM2 / CityTuning.bundled.rules.customerM2 }

    public func landValue(in city: CityProfile, tuning: CityTuning = .bundled) -> Int {
        if isLandOnly { return basePrice }
        let rate = tuning.rates["land"]?.price ?? 0
        return min(basePrice, landM2 * rate * tuning.area(area).pricePercent * max(city.rentMille, 300) * tuning.area(area).landMille / 100_000_000)
    }

    public func buildingValue(in city: CityProfile, tuning: CityTuning = .bundled) -> Int { basePrice - landValue(in: city, tuning: tuning) }

    public func units() -> [CityUnit] {
        guard floorM2 > 0, floors > 0 else { return [] }
        let each = floorM2 / floors
        return (0..<floors).map { floor in
            CityUnit(id: "\(id).f\(floor).0", placeID: id, floor: floor, floorM2: floor == 0 ? floorM2 - each * (floors - 1) : each, uses: uses)
        }
    }

    public func residents(tuning: CityTuning = .bundled) -> Int { kind == .house ? floorM2 / tuning.rules.residentM2 : 0 }

    public func workers(tuning: CityTuning = .bundled) -> Int { kind == .house ? 0 : floorM2 / tuning.rules.workerM2 }

    public var isLandOnly: Bool { floorM2 == 0 }

    public func passing(hour: Int, tuning: CityTuning = .bundled) -> Int {
        let hours = tuning.area(area).hours
        let total = hours.reduce(0, +)
        guard total > 0, hours.indices.contains(hour) else { return 0 }
        return footfall * hours[hour] / total
    }

    public func hourlyProfile(tuning: CityTuning = .bundled) -> [Int] {
        (0..<24).map { passing(hour: $0, tuning: tuning) }
    }

    public func suits(trade: String, tuning: CityTuning = .bundled) -> Bool {
        guard let need = tuning.need(trade: trade), uses.contains(need.use) else { return false }
        let size = Double(usableM2), wanted = Double(need.m2)
        return size >= wanted * need.minSize * 0.8 && size <= wanted * need.maxSize * 1.35
    }
}
