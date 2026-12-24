import Foundation

public struct CityNeighbourhood: Sendable {
    public static let walkPerStep = CityPlan.cell

    public let plan: CityPlan
    public let places: [CityPlace]

    public init(countryCode: String, cityID: String, places: [CityPlace], tuning: CityTuning = .bundled) {
        self.places = places
        plan = CityPlan(countryCode: countryCode, cityID: cityID,
                        places: places.map { (id: $0.id, area: $0.area, block: $0.block, lot: $0.lot, landM2: $0.landM2) }, tuning: tuning)
    }

    private static func gap(_ a: CityPlanSpot, _ b: CityPlanSpot) -> (x: Int, y: Int) {
        let cell = CityPlan.cell
        return (max(0, max(b.x - a.x - a.side * cell, a.x - b.x - b.side * cell)),
                max(0, max(b.y - a.y - a.side * cell, a.y - b.y - b.side * cell)))
    }

    public func distance(_ a: String, _ b: String) -> Int? {
        guard let first = plan.spots[a], let second = plan.spots[b] else { return nil }
        let gap = Self.gap(first, second)
        guard plan.across(a, b) else { return gap.x + gap.y }
        let cell = CityPlan.cell
        func middle(_ spot: CityPlanSpot) -> (x: Int, y: Int) { (spot.x + spot.side * cell / 2, spot.y + spot.side * cell / 2) }
        let from = middle(first), to = middle(second)
        let walked = plan.crossings.map { abs(from.x - $0.x) + abs(from.y - $0.y) + abs(to.x - $0.x) + abs(to.y - $0.y) }.min()
        return walked.map { max(gap.x + gap.y, $0 - (first.side + second.side) * cell / 2) }
    }

    public func walkable(_ a: String, _ b: String, tuning: CityTuning = .bundled) -> Bool {
        a != b && distance(a, b).map { $0 <= tuning.rules.walkDistance * Self.walkPerStep } == true
    }

    public func nextTo(_ a: String, _ b: String) -> Bool {
        a != b && distance(a, b).map { $0 <= CityPlan.gap + 200 } == true
    }

    public func looks(variants: Int = 8) -> [String: Int] {
        var chosen: [String: Int] = [:]
        var rows: [Int: [CityPlace]] = [:]
        let band = CityPlace.maxSide * CityPlan.cell + CityPlan.gap
        for place in places.sorted(by: { $0.id < $1.id }) {
            guard let spot = plan.spots[place.id] else { continue }
            let row = spot.y / band
            let used = Set((row - 1...row + 1).flatMap { rows[$0] ?? [] }.filter { $0.style == place.style && nextTo($0.id, place.id) }.compactMap { chosen[$0.id] })
            let first = CityHash.text(place.id) % variants
            chosen[place.id] = (0..<variants).map { (first + $0) % variants }.first { !used.contains($0) } ?? first
            rows[row, default: []].append(place)
        }
        return chosen
    }
}
