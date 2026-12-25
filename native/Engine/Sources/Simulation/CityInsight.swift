import Foundation
import Countries
import Property

public struct CityReason: Equatable, Sendable {
    public var good: Bool
    public var text: String

    public init(good: Bool, text: String) {
        self.good = good
        self.text = text
    }
}

public enum CityLayer: String, CaseIterable, Identifiable, Sendable {
    case customers, prices, traffic, noise, free

    public var id: String { rawValue }
}

public enum CityInsight {
    public static func reasons(for placeID: String, in read: CityMapRead, limit: Int = 3) -> [CityReason] {
        Array(CityAreaView(read: read).reasons(placeID).map { CityReason(good: $0.good, text: $0.text) }.prefix(limit))
    }

    public static func heat(_ layer: CityLayer, places: [CityPlaceRead], money: Double = .greatestFiniteMagnitude) -> [String: Double] {
        guard let first = places.first, let area = AreaLayer(rawValue: layer.rawValue) else { return [:] }
        let view = CityAreaView(read: CityMapRead(countryCode: first.countryCode, cityID: first.cityID, cityName: "", layoutVersion: 1, areas: [], places: places))
        var found: [String: Double] = [:]
        for place in places {
            switch view.rating(area, place.id, money: money) {
            case .good: found[place.id] = 1
            case .neutral: found[place.id] = 0.5
            case .bad: found[place.id] = 0
            }
        }
        return found
    }
}
