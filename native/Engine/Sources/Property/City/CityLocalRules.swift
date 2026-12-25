import Foundation
import Countries

enum CityHomes {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var found: [String: Set<Int>] = [:]
    private static let populations: [String: Int] = {
        guard let book = try? CountryBook.bundled() else { return [:] }
        var out: [String: Int] = [:]
        for country in book.countries {
            for city in country.cities { out["\(country.code):\(city.id)"] = CityProfile(countryCode: country.code, city: city).population }
        }
        return out
    }()

    private static func key(_ x: Int, _ y: Int) -> Int { x * 100_000 + y }

    static func homes(country: String, city: String, tuning: CityTuning) -> Set<Int> {
        let name = "\(country):\(city)"
        lock.lock()
        defer { lock.unlock() }
        if let known = found[name] { return known }
        let profile = CityProfile(countryCode: country, cityID: city, population: populations[name] ?? 0, rentMille: 1000)
        let seed = CityLayout.seed(profile, tuning: tuning)
        var out: Set<Int> = []
        for area in CityArea.allCases {
            let rules = tuning.area(area), lots = tuning.rules.lotsPerBlock
            let offset = CityHash.mix(seed, 100 + area.rawValue) % (rules.mix.count / lots) * lots
            for block in 0..<CityLayout.borderBlocks(profile, area, tuning: tuning) {
                let cell = CityLayout.cells[area.rawValue][block]
                for lot in 0..<lots where rules.mix[((block * lots + lot) * rules.step + offset) % rules.mix.count].kind == .house {
                    out.insert(key(cell.x * 2 + lot % 2, cell.y * 2 + lot / 2))
                }
            }
        }
        found[name] = out
        return out
    }

    static func near(_ place: CityPlace, reach: Int, country: String, city: String, tuning: CityTuning) -> Bool {
        let homes = homes(country: country, city: city, tuning: tuning)
        for dx in -reach...reach {
            for dy in -reach...reach where (dx != 0 || dy != 0) && homes.contains(key(place.x + dx, place.y + dy)) { return true }
        }
        return false
    }
}

public enum CityLocalRule: String, Codable, CaseIterable, Sendable {
    case woodenOldTown, calmOldTown, quietAfter23
}

public struct CityPlaceRules: Equatable, Sendable {
    public var closingHour: Int?
    public var quietReason: String?
    public var styles: [String]
    public var styleReason: String?
    public var colours: [String]
    public var colourReason: String?
}

public extension CityZones {
    static func localRule(country: String, city: String, tuning: CityTuning = .bundled) -> CityLocalRule {
        switch CityHash.text("local:\(country):\(city)") % 3 {
        case 0: return tuning.styles(country: country).contains { tuning.localRules.woodenStyles.contains($0.id) } ? .woodenOldTown : .calmOldTown
        case 1: return .calmOldTown
        default: return .quietAfter23
        }
    }

    static func closingHour(_ category: String, at place: CityPlace, country: String, city: String, tuning: CityTuning = .bundled) -> Int? {
        let rules = tuning.localRules
        guard rules.quietCategories.contains(category), localRule(country: country, city: city, tuning: tuning) == .quietAfter23,
              CityHomes.near(place, reach: rules.quietReach, country: country, city: city, tuning: tuning) else { return nil }
        return rules.quietHour
    }

    static func placeRules(trade: String?, at place: CityPlace, country: String, city: String, tuning: CityTuning = .bundled) -> CityPlaceRules {
        let rule = localRule(country: country, city: city, tuning: tuning)
        let hour = trade.flatMap { category(trade: $0, tuning: tuning) }.flatMap { closingHour($0, at: place, country: country, city: city, tuning: tuning) }
        var styles = CityLayout.styleChoices(country: country, area: place.area, tuning: tuning)
        let old = place.area == .oldTown
        if old && rule == .woodenOldTown { styles = tuning.styles(country: country).map(\.id).filter { tuning.localRules.woodenStyles.contains($0) }.sorted() }
        return CityPlaceRules(closingHour: hour, quietReason: hour.map { "Quiet after \($0): homes are close, so it closes at \($0)." },
                              styles: styles, styleReason: old && rule == .woodenOldTown ? "Old town: wooden houses only." : nil,
                              colours: old && rule == .calmOldTown ? tuning.localRules.calmColours : [],
                              colourReason: old && rule == .calmOldTown ? "Old town: calm colours only." : nil)
    }
}
