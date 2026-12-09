import Foundation
import GameCore
import Property

enum BuildDistrictTemplates {
    static let all: [(name: String, baseline: Double)] = [("Centre", 1.5), ("Old Town", 1.2), ("Riverside", 1.0), ("Outskirts", 0.7)]

    static func id(country: String, city: String, name: String) -> String { "\(country):\(city):\(name)" }
}

extension GameState {
    public var districts: [District] {
        get { (rest[StateKey.districts] ?? .null).decoded(as: [District].self) ?? [] }
        set { rest[StateKey.districts] = newValue.isEmpty ? nil : JSONValue(encoding: newValue) }
    }

    public func districts(country: String, city: String) -> [District] {
        districts.filter { $0.country == country && $0.city == city }
    }

    public func district(country: String, city: String, name: String) -> District? {
        districts.first { $0.country == country && $0.city == city && $0.name == name }
    }

    public mutating func ensureDistricts(country: String, city: String) {
        var all = districts
        let known = Set(all.filter { $0.country == country && $0.city == city }.map(\.name))
        let missing = BuildDistrictTemplates.all.filter { !known.contains($0.name) }
        guard !missing.isEmpty else { return }
        for template in missing {
            all.append(District(id: BuildDistrictTemplates.id(country: country, city: city, name: template.name), country: country, city: city, name: template.name, valueIndex: template.baseline, baseline: template.baseline))
        }
        districts = all
    }

    public func districtIndex(country: String, city: String, name: String) -> Double {
        district(country: country, city: city, name: name)?.valueIndex ?? 1
    }
}
