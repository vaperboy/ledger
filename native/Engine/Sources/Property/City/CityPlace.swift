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

    public var usableM2: Int { floorM2 > 0 ? floorM2 : landM2 }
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
