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
    case residents(CityLifeStage)
    case workers(CityPlaceKind)
}

public struct CityPeopleGroup: Equatable, Sendable, Identifiable {
    public var kind: CityPeopleKind
    public var people: Int
    public var share: Double

    public var id: String {
        switch kind {
        case .residents(let stage): return "home.\(stage.rawValue)"
        case .workers(let place): return "work.\(place.rawValue)"
        }
    }
}

public enum CityPeople {
    public static func groups(_ places: [CityPlace], stages: [String: [CityLifeStage: Double]], tuning: CityTuning = .bundled) -> [CityPeopleGroup] {
        var living: [CityLifeStage: Double] = [:]
        var working: [CityPlaceKind: Int] = [:]
        var residents = 0
        for place in places {
            let home = place.residents(tuning: tuning)
            if home > 0 {
                residents += home
                let shares = stages[place.id] ?? [.worker: 1]
                for stage in CityLifeStage.allCases { living[stage, default: 0] += Double(home) * (shares[stage] ?? 0) }
            }
            working[place.kind, default: 0] += place.workers(tuning: tuning)
        }
        var whole = living.mapValues { Int($0) }
        let left = residents - whole.values.reduce(0, +)
        let order = living.keys.sorted { (-(living[$0]! - Double(whole[$0]!)), $0.rawValue) < (-(living[$1]! - Double(whole[$1]!)), $1.rawValue) }
        for stage in order.prefix(max(0, left)) { whole[stage]! += 1 }
        let found = whole.map { (kind: CityPeopleKind.residents($0.key), people: $0.value) } + working.map { (kind: CityPeopleKind.workers($0.key), people: $0.value) }
        let total = Double(max(1, found.reduce(0) { $0 + $1.people }))
        return found.filter { $0.people > 0 }.map { CityPeopleGroup(kind: $0.kind, people: $0.people, share: Double($0.people) / total) }
            .sorted { (-$0.people, $0.id) < (-$1.people, $1.id) }
    }
}
