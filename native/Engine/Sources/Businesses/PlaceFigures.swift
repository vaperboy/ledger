import Foundation
import GameCore

public struct PlaceFigures: Equatable, Sendable {
    public var profit: Double?
    public var seats: Int?
    public var ready: Int
    public var steps: Int

    public static let seatingFloorShare = 0.5

    public static func seats(squareMetres: Double, extra: Int, _ bd: Trade) -> Int? {
        let spaceEach = PremisesLooks.catalogue.seatSpaceM2
        guard PremisesLooks.givesSeats(bd), spaceEach > 0, squareMetres > 0 else { return nil }
        return Int(saturating: (squareMetres * seatingFloorShare / spaceEach).rounded(.down)) + extra
    }

    public static func split(profit: Double, places: [(weight: Double, rent: Double)]) -> [Double] {
        let pool: Double = profit + places.reduce(0) { $0 + $1.rent }
        let total: Double = places.reduce(0) { $0 + max(0, $1.weight) }
        guard total > 0 else {
            return places.map { _ in places.isEmpty ? 0 : profit / Double(places.count) }
        }
        return places.map { pool * max(0, $0.weight) / total - $0.rent }
    }

    public static func all(_ s: GameState, companyID: Int, data: GameData) -> [Int: PlaceFigures] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return [:] }
        let lines = BusinessLocations.lines(s, businessID: companyID, data: data)
        let settling = Stores.settling(s, businessID: companyID)
        let ready = Stores.readiness(s, businessID: companyID, data: data)
        let weights: [(weight: Double, rent: Double)] = lines.map { line in
            let known: Double = settling.first { $0.building == line.building }?.known ?? 1
            return (weight: line.status == .trading ? line.squareMetres * known : 0, rent: line.monthlyRent)
        }
        let profits: [Double]? = co.activityHistory.last.map { split(profit: $0.profit, places: weights) }
        let extra: Int = PremisesLooks.built(s, businessID: companyID).reduce(0) { $0 + ($1.seats ?? 0) }
        var out: [Int: PlaceFigures] = [:]
        for (i, line) in lines.enumerated() {
            out[line.id] = PlaceFigures(profit: profits?[i], seats: seats(squareMetres: line.squareMetres, extra: line.isFlagship ? extra : 0, bd),
                                        ready: ready.first { $0.building == line.building }?.ready ?? Stores.readySteps, steps: Stores.readySteps)
        }
        return out
    }
}
