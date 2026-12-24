import Foundation
import GameCore
import Countries
import Finance

public enum PremisesLookSlot: String, Codable, CaseIterable, Sendable {
    case wall, roof, plants, lights
}

public enum PremisesScene: String, Codable, CaseIterable, Sendable {
    case day, evening, winter
}

public struct PremisesLookItem: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var slot: PremisesLookSlot
    public var name: String
    public var price: Double
    public var weeks: Int?
    public var art: String?
    public var family: String?
    public var tone: Int?
    public var seats: Int?
    public var powerCut: Double?
    public var special: Bool?
    public var countries: [String]?

    public var buildWeeks: Int { weeks ?? 0 }
    public var isSpecial: Bool { special ?? false }

    public func fits(country: String) -> Bool { countries?.contains(country) ?? true }
}

public struct PremisesLook: Codable, Equatable, Sendable {
    public var chosen: [String: String] = [:]
    public var before: [String: String] = [:]
    public var ready: [String: Int] = [:]
    public var owned: [String] = []
    public var scene: PremisesScene = .day
    public var autoLights = true
    public var followSeason = true

    public init() {}

    public func item(_ slot: PremisesLookSlot, week: Int) -> String? {
        guard let id = chosen[slot.rawValue] else { return nil }
        if let due = ready[id], due > week { return before[slot.rawValue] }
        return id
    }

    public func weeksLeft(_ id: String, week: Int) -> Int { max(0, (ready[id] ?? week) - week) }
}

public enum PremisesLooks {
    struct Catalogue: Decodable {
        var seatSpaceM2: Double
        var mostSeatGain: Double
        var items: [PremisesLookItem]
    }

    static let catalogue: Catalogue = {
        guard let url = Bundle.module.url(forResource: "building_looks", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let found = try? JSONDecoder().decode(Catalogue.self, from: data) else {
            return Catalogue(seatSpaceM2: 0, mostSeatGain: 0, items: [])
        }
        return found
    }()

    public static var items: [PremisesLookItem] { catalogue.items }

    public static func item(_ id: String) -> PremisesLookItem? { catalogue.items.first { $0.id == id } }

    public static func look(_ record: HoldingRecord) -> PremisesLook {
        record.detail[BuildingDetail.look]?.decoded(as: PremisesLook.self) ?? PremisesLook()
    }

    public static func look(_ s: GameState, businessID: Int) -> PremisesLook {
        s.premisesRecord(ofBusiness: businessID).map { look($0) } ?? PremisesLook()
    }

    static func built(_ s: GameState, businessID: Int) -> [PremisesLookItem] {
        guard let record = s.premisesRecord(ofBusiness: businessID), record.detail[BuildingDetail.look] != nil else { return [] }
        let kept = look(record)
        return PremisesLookSlot.allCases.compactMap { kept.item($0, week: s.week).flatMap(item) }
    }

    public static func givesSeats(_ bd: Trade) -> Bool { bd.family == "venue" }

    public static func spaceFactor(_ s: GameState, _ co: Company, _ bd: Trade, squareMetres: Double) -> Double {
        guard givesSeats(bd), squareMetres > 0 else { return 1 }
        let seats = built(s, businessID: co.id).reduce(0) { $0 + ($1.seats ?? 0) }
        return 1 + min(catalogue.mostSeatGain, Double(seats) * catalogue.seatSpaceM2 / squareMetres)
    }

    public static func powerFactor(_ s: GameState, businessID: Int) -> Double {
        built(s, businessID: businessID).reduce(1) { $0 * (1 - ($1.powerCut ?? 0)) }
    }

    public static func price(_ item: PremisesLookItem, squareMetres: Double, currency: Currency, inflation: Double) -> Double {
        let size = min(4, max(0.7, (max(0, squareMetres) / 100).squareRoot()))
        return currency.scaledPrice(item.price * size * inflation)
    }
}
