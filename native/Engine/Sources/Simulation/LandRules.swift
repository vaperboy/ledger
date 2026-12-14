import Foundation
import GameCore
import Property
import Countries

public enum LandRules {
    public static let squareMetresPerMillionPeople = 16_000.0
    public static let releasedShare = 0.30
    public static let minimumCountrySquareMetres = 160_000.0

    public static func released(countryCode: String, state: GameState) -> Double {
        let stored = state.rest[StateKey.landReleased]?[countryCode] ?? .null
        return stored.isNull ? releasedShare : min(max(stored.double, 0), 1)
    }

    public static func totalSquareMetres(populationMillions: Double) -> Double {
        max(populationMillions * squareMetresPerMillionPeople, minimumCountrySquareMetres)
    }
}

public struct LandRead: Equatable, Sendable {
    public var countryName: String
    public var totalM2: Double
    public var releasedM2: Double
    public var usedM2: Double

    public var leftM2: Double { max(releasedM2 - usedM2, 0) }
    public var share: Double { releasedM2 > 0 ? min(max(leftM2 / releasedM2, 0), 1) : 0 }
}

extension GameState {
    func landUsedM2(country code: String) -> Double {
        if let stored = rest[StateKey.landUsed] { return stored[code].double }
        return Self.landUsedByCountry(plots: plotsOwned(), buildings: buildingsOwned())[code] ?? 0
    }

    mutating func addLandUsed(country code: String, m2: Double) {
        var used = rest[StateKey.landUsed]?.object ?? Self.landUsedByCountry(plots: plotsOwned(), buildings: buildingsOwned()).mapValues { JSONValue($0) }
        used[code] = .number(max((used[code]?.double ?? 0) + m2, 0))
        rest[StateKey.landUsed] = .object(used)
    }

    private static func landUsedByCountry(plots: [Plot], buildings: [Building]) -> [String: Double] {
        var used: [String: Double] = [:]
        for plot in plots { used[plot.country, default: 0] += plot.sizeM2 }
        for building in buildings { used[building.plot.country, default: 0] += building.plot.sizeM2 }
        return used
    }
}

public extension GameEngine {
    func landRead(countryCode: String? = nil) -> LandRead? {
        let code = countryCode ?? state.homeCountryCode
        guard let country = data.countries[code] else { return nil }
        let total = LandRules.totalSquareMetres(populationMillions: country.populationMillions)
        let released = total * LandRules.released(countryCode: code, state: state)
        return LandRead(countryName: country.name, totalM2: total, releasedM2: released, usedM2: state.landUsedM2(country: code))
    }
}
