import Foundation
import GameCore
import Countries

public enum TransportCost {
    public enum Mode: String, Sendable { case road, sea, air }

    public enum Cargo: String, Sendable, CaseIterable {
        case light, standard, bulky, perishable
    }

    public static let minimumKm = 120.0

    public static func distanceKm(from a: String, to b: String) -> Double {
        guard let p = CountryTraits.capital(a), let q = CountryTraits.capital(b) else { return a == b ? minimumKm : 8000 }
        return max(minimumKm, CountryTraits.kilometres(from: p, to: q))
    }

    public static func crossesBorder(from a: String, to b: String) -> Bool {
        guard a != b else { return false }
        guard CountryTraits.capital(a) != nil, CountryTraits.capital(b) != nil else { return true }
        return CountryTraits.customsZone(a) != CountryTraits.customsZone(b)
    }

    public static func mode(from a: String, to b: String, cargo: Cargo) -> Mode {
        if distanceKm(from: a, to: b) <= 4500 && sameRegion(a, b) { return .road }
        return cargo == .perishable ? .air : .sea
    }

    static func sameRegion(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        guard let r = CountryTraits.region(a) else { return false }
        return r == CountryTraits.region(b)
    }
}
