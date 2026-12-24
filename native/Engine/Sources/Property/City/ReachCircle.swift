import Foundation

public extension CityNeighbourhood {
    static func metres(units: Int) -> Int {
        units * Int(Double(CityPlace.cellM2).squareRoot()) / CityPlan.cell
    }

    static func walkMetres(tuning: CityTuning = .bundled) -> Int {
        metres(units: tuning.rules.walkDistance * walkPerStep)
    }

    func metres(_ a: String, _ b: String) -> Int? {
        distance(a, b).map { Self.metres(units: $0) }
    }
}

public enum CityPeopleKind: Hashable, Sendable {
    case residents(CityArea)
    case workers(CityPlaceKind)
}

public struct CityPeopleGroup: Equatable, Sendable, Identifiable {
    public var kind: CityPeopleKind
    public var places: Int
    public var people: Int
    public var share: Double

    public var id: String {
        switch kind {
        case .residents(let area): return "home.\(area.rawValue)"
        case .workers(let place): return "work.\(place.rawValue)"
        }
    }
}

public enum CityPeople {
    public static func groups(_ places: [CityPlace], tuning: CityTuning = .bundled) -> [CityPeopleGroup] {
        var counts: [CityPeopleKind: (places: Int, people: Int)] = [:]
        func add(_ kind: CityPeopleKind, _ people: Int) {
            guard people > 0 else { return }
            let held = counts[kind] ?? (0, 0)
            counts[kind] = (held.places + 1, held.people + people)
        }
        for place in places {
            add(.residents(place.area), place.residents(tuning: tuning))
            add(.workers(place.kind), place.workers(tuning: tuning))
        }
        let total = max(1, counts.values.reduce(0) { $0 + $1.people })
        return counts.map { CityPeopleGroup(kind: $0.key, places: $0.value.places, people: $0.value.people, share: Double($0.value.people) / Double(total)) }
            .sorted { (-$0.people, $0.id) < (-$1.people, $1.id) }
    }
}
