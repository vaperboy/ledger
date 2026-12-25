import Foundation
import Countries

public enum CityPoints {
    private static let file: [String: [String: [Double]]] = {
        guard let url = Bundle.module.url(forResource: "city_points", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let found = try? JSONDecoder().decode([String: [String: [Double]]].self, from: data) else {
            fatalError("city_points.json missing or invalid")
        }
        return found
    }()

    public static func point(country: String, city: String) -> (lat: Double, lon: Double)? {
        guard let found = file[country]?[city], found.count == 2 else { return nil }
        return (found[0], found[1])
    }

    public static func kilometres(country: String, city: String, toCountry: String, toCity: String) -> Double? {
        guard let from = point(country: country, city: city), let to = point(country: toCountry, city: toCity) else { return nil }
        return CountryTraits.kilometres(from: from, to: to)
    }
}

public enum CityPortKind: String, Codable, Sendable {
    case harbour, airport
}

public struct CityPort: Equatable, Sendable {
    public var kind: CityPortKind
    public var countryCode: String
    public var cityID: String
    public var placeID: String?
}

public enum CityPorts {
    public static func place(_ city: CityProfile, _ area: CityArea, salt: Int = 0, tuning: CityTuning) -> CityPlace? {
        let places = CityLayout.places(city, area, blocks: 0..<CityLayout.initialBlocks(city, area, tuning: tuning), tuning: tuning)
        let works = places.filter { $0.kind == .warehouse || $0.kind == .farm }
        let kept = works.isEmpty ? places : works
        return kept.isEmpty ? nil : kept[salt % kept.count]
    }

    public static func importPort(for buyer: CityProfile, others: [CityProfile], tuning: CityTuning = .bundled) -> CityPort {
        let coastal = ([buyer] + others).filter { !CityZones.isInland(country: $0.countryCode, city: $0.cityID, tuning: tuning) && $0.countryCode == buyer.countryCode }
        func far(_ city: CityProfile) -> Double {
            CityPoints.kilometres(country: buyer.countryCode, city: buyer.cityID, toCountry: city.countryCode, toCity: city.cityID) ?? Double.greatestFiniteMagnitude
        }
        let port = coastal.first { $0.cityID == buyer.cityID } ?? coastal.min { (far($0), $0.cityID) < (far($1), $1.cityID) }
        guard let port else {
            return CityPort(kind: .airport, countryCode: buyer.countryCode, cityID: buyer.cityID, placeID: place(buyer, .countryside, tuning: tuning)?.id)
        }
        return CityPort(kind: .harbour, countryCode: port.countryCode, cityID: port.cityID, placeID: place(port, .harbour, tuning: tuning)?.id)
    }

    public static func firmPlace(seller: String, among cities: [CityProfile], tuning: CityTuning = .bundled) -> (city: CityProfile, place: CityPlace)? {
        guard !cities.isEmpty else { return nil }
        let draw = CityHash.mix(CityHash.text(seller), 11)
        let city = cities[draw % cities.count]
        let areas: [CityArea] = [.harbour, .countryside]
        return place(city, areas[CityHash.mix(draw, 23) % areas.count], salt: CityHash.mix(draw, 37), tuning: tuning).map { (city: city, place: $0) }
    }
}
