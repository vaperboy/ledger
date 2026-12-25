import Foundation

public enum CityOpening {
    public struct Firm: Equatable, Sendable {
        public var placeID: String
        public var trade: String
    }

    public static func fits(_ need: CityTuning.Need, _ place: CityPlace) -> Bool {
        let size = Double(place.usableM2), wanted = Double(need.m2)
        return size >= wanted * need.minSize * 0.8 && size <= wanted * need.maxSize * 1.35
    }

    public static func trade(for place: CityPlace, counts: [String: Int], country: String, city: String, tuning: CityTuning = .bundled) -> String? {
        let open = tuning.needs.filter { place.uses.contains($0.use) && CityZones.refusal($0.category, at: place, country: country, city: city, tuning: tuning) == nil }
        return open.min { a, b in
            (fits(a, place) ? 0 : 1, counts[a.trade] ?? 0, CityHash.text(place.id + a.trade), a.trade)
                < (fits(b, place) ? 0 : 1, counts[b.trade] ?? 0, CityHash.text(place.id + b.trade), b.trade)
        }?.trade
    }

    public static func firms(_ city: CityProfile, openBlocks: [CityArea: Int] = [:], tuning: CityTuning = .bundled) -> [Firm] {
        var counts: [String: Int] = [:]
        var out: [Firm] = []
        for area in CityArea.allCases {
            let blocks = max(openBlocks[area] ?? 0, CityLayout.initialBlocks(city, area, tuning: tuning))
            let places = CityLayout.places(city, area, blocks: 0..<blocks, tuning: tuning).filter { $0.role == .firm }
            for place in places.sorted(by: { (CityHash.text($0.id), $0.id) < (CityHash.text($1.id), $1.id) }) {
                guard let trade = trade(for: place, counts: counts, country: city.countryCode, city: city.cityID, tuning: tuning) else { continue }
                counts[trade, default: 0] += 1
                out.append(Firm(placeID: place.id, trade: trade))
            }
        }
        return out
    }
}
