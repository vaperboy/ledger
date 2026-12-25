import Foundation

public enum CityZones {
    public static let starterRefusal = "You already hold a starter place. Give it up first."

    public static func isInland(country: String, city: String, tuning: CityTuning = .bundled) -> Bool {
        tuning.inland[country]?.contains(city) == true
    }

    public static func zone(_ area: CityArea, tuning: CityTuning = .bundled) -> CityTuning.Zone { tuning.zones[area.rawValue] }

    public static func name(_ area: CityArea, country: String, city: String, tuning: CityTuning = .bundled) -> String {
        isInland(country: country, city: city, tuning: tuning) ? zone(area, tuning: tuning).inland : zone(area, tuning: tuning).name
    }

    public static func extraRule(country: String, city: String, tuning: CityTuning = .bundled) -> CityTuning.ExtraRule? {
        tuning.extraRules.isEmpty ? nil : tuning.extraRules[CityHash.text("\(country):\(city)") % tuning.extraRules.count]
    }

    public static func category(trade: String, tuning: CityTuning = .bundled) -> String? { tuning.need(trade: trade)?.category }

    public static func category(_ kind: BuildingKind, tuning: CityTuning = .bundled) -> String? { tuning.buildingCategories[kind.rawValue] }

    public static func label(_ category: String, tuning: CityTuning = .bundled) -> String { tuning.categories[category] ?? category }

    public static func allowed(_ area: CityArea, country: String, city: String, tuning: CityTuning = .bundled) -> [String] {
        let extra = extraRule(country: country, city: city, tuning: tuning)
        let zone = zone(area, tuning: tuning)
        return zone.rules.keys.filter { !($0 == "house" && zone.flatsFrom > 1) && !(extra?.area == area.rawValue && extra?.categories.contains($0) == true) }
            .map { label($0, tuning: tuning) }.sorted()
    }

    public static func check(_ category: String, area: CityArea, m2: Int, side: Int, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        let zone = zone(area, tuning: tuning), here = name(area, country: country, city: city, tuning: tuning), label = label(category, tuning: tuning)
        if zone.maxSide > 0 && side > zone.maxSide { return "\(here): no plot wider than \(zone.maxSide) squares." }
        guard let most = zone.rules[category] else { return "\(label): not allowed in \(here)." }
        if category == "house" && zone.flatsFrom > 1 { return "\(label): not allowed in \(here), only flats from floor \(zone.flatsFrom) above a business." }
        if let extra = extraRule(country: country, city: city, tuning: tuning), extra.area == area.rawValue, extra.categories.contains(category) {
            return "\(label): not allowed in \(here) of this town, \(extra.text)."
        }
        if most > 0 && m2 > most { return "\(label): at most \(most) m2 in \(here)." }
        return nil
    }

    public static func nearest(_ category: String, from area: CityArea, m2: Int, side: Int, country: String, city: String, tuning: CityTuning = .bundled) -> CityArea? {
        zone(area, tuning: tuning).near.compactMap(CityArea.init(rawValue:))
            .first { check(category, area: $0, m2: m2, side: side, country: country, city: city, tuning: tuning) == nil }
    }

    public static func refusal(_ category: String, area: CityArea, m2: Int, side: Int, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        guard let why = check(category, area: area, m2: m2, side: side, country: country, city: city, tuning: tuning) else { return nil }
        guard let other = nearest(category, from: area, m2: m2, side: side, country: country, city: city, tuning: tuning) else { return why }
        return why + " Try \(name(other, country: country, city: city, tuning: tuning))."
    }

    public static func blockPlaces(_ area: CityArea, block: Int, country: String, city: String, tuning: CityTuning = .bundled) -> [CityPlace] {
        let profile = CityProfile(countryCode: country, cityID: city, population: 0, rentMille: 1000)
        return CityLayout.places(profile, area, blocks: block..<(block + 1), tuning: tuning)
    }

    public static func noise(_ category: String, at place: CityPlace, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        guard tuning.noisy.contains(category), !(category == "nightclub" && isNightlife(place, country: country, city: city, tuning: tuning)), !(category == "factory" && place.area == .harbour), let reach = tuning.noiseReach[category],
              CityHomes.near(place, reach: reach, country: country, city: city, tuning: tuning) else { return nil }
        let how = reach > 2 ? "closer than \(reach) plots" : "next door"
        return "\(label(category, tuning: tuning)): needs distance to homes, and a home is \(how)."
    }

    public static func refusal(_ category: String, at place: CityPlace, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        refusal(category, area: place.area, m2: place.usableM2, side: place.side, country: country, city: city, tuning: tuning)
            ?? noise(category, at: place, country: country, city: city, tuning: tuning)
    }

    public static func refusal(trade: String, at place: CityPlace, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        category(trade: trade, tuning: tuning).flatMap { refusal($0, at: place, country: country, city: city, tuning: tuning) }
    }

    public static func maxFloors(_ area: CityArea, block: Int?, lot: Int?, country: String, city: String, tuning: CityTuning = .bundled) -> Int? {
        var most = zone(area, tuning: tuning).maxFloors
        if let extra = extraRule(country: country, city: city, tuning: tuning), extra.area == area.rawValue, extra.maxFloors > 0 {
            most = most > 0 ? min(most, extra.maxFloors) : extra.maxFloors
        }
        if area == .oldTown, let block, let lot {
            let tallest = blockPlaces(area, block: block, country: country, city: city, tuning: tuning).filter { $0.lot != lot }.map(\.floors).max() ?? 0
            let neighbours = max(tuning.area(area).floorsMin, tallest)
            most = most > 0 ? min(most, neighbours) : neighbours
        }
        return most > 0 ? most : nil
    }

    public static func flatsRefusal(_ kind: BuildingKind, floors: Int, area: CityArea, country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        let from = zone(area, tuning: tuning).flatsFrom
        guard let found = category(kind, tuning: tuning), found == "house" || found == "flats", floors < from else { return nil }
        return "Homes start on floor \(from) in \(name(area, country: country, city: city, tuning: tuning)): build at least \(from) floors."
    }
}
