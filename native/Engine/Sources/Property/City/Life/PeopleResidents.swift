import Foundation

public struct PeopleNames: Equatable, Sendable {
    public var first: [String]
    public var last: [String]

    public init(first: [String], last: [String]) {
        self.first = first
        self.last = last
    }
}

public struct PeopleSurroundings: Equatable, Sendable {
    public var area: CityArea
    public var schoolDistance: Int?
    public var rentLevel: Double
    public var noisy: Bool
    public var busyness: Double

    public init(area: CityArea, schoolDistance: Int? = nil, rentLevel: Double = 1, noisy: Bool = false, busyness: Double = 1) {
        self.area = area
        self.schoolDistance = schoolDistance
        self.rentLevel = rentLevel
        self.noisy = noisy
        self.busyness = busyness
    }
}

public struct PeopleHome: Equatable, Sendable, Identifiable {
    public var placeID: String
    public var residents: Int
    public var rentPerPerson: Double
    public var distance: Int
    public var surroundings: PeopleSurroundings

    public var id: String { placeID }

    public init(placeID: String, residents: Int, rentPerPerson: Double = 0, distance: Int = 0, surroundings: PeopleSurroundings) {
        self.placeID = placeID
        self.residents = residents
        self.rentPerPerson = rentPerPerson
        self.distance = distance
        self.surroundings = surroundings
    }
}

public struct CityPerson: Equatable, Sendable, Identifiable {
    public var id: String
    public var homeID: String
    public var name: String
    public var age: Int
    public var stage: CityLifeStage
}

public struct CityHousehold: Equatable, Sendable, Identifiable {
    public var id: Int
    public var people: [CityPerson]

    public var surname: String {
        let words = people.first?.name.split(separator: " ").map(String.init) ?? []
        return words.count > 1 ? words.dropFirst().joined(separator: " ") : words.first ?? ""
    }

    public var title: String {
        if people.count < 2 { return surname }
        if let last = surname.last, "sxz".contains(last) { return "The \(surname) family" }
        return "The \(surname)s"
    }
}

public extension CityPlace {
    func homes(tuning: PeopleTuning = .bundled) -> Int {
        let each = max(1, tuning.residents.household)
        return (residents() + each - 1) / each
    }
}

public struct PeopleHomeDemand: Equatable, Sendable, Identifiable {
    public var stage: CityLifeStage
    public var home: String
    public var share: Double
    public var people: Int

    public var id: String { stage.rawValue }
}

public enum CityResidents {
    public static func shares(_ surroundings: PeopleSurroundings, tuning: PeopleTuning = .bundled) -> [CityLifeStage: Double] {
        let rules = tuning.residents
        let base = rules.baseShares[surroundings.area.rawValue]
        var found: [CityLifeStage: Double] = [:]
        for stage in CityLifeStage.allCases { found[stage] = base[stage.rawValue] ?? 0 }
        if let school = surroundings.schoolDistance, school <= rules.schoolReach { found[.family]! *= rules.schoolFamily }
        if surroundings.rentLevel < rules.cheapBelow { found[.student]! *= rules.cheapStudent }
        if surroundings.rentLevel > rules.dearAbove { found[.student]! *= rules.dearStudent }
        if surroundings.noisy {
            found[.family]! *= rules.noisyFamily
            found[.older]! *= rules.noisyOlder
            found[.student]! *= rules.noisyStudent
        } else if surroundings.busyness < rules.quietBelow {
            found[.older]! *= rules.quietOlder
        }
        let total = found.values.reduce(0, +)
        return total > 0 ? found.mapValues { $0 / total } : found
    }

    public static func person(home: PeopleHome, index: Int, names: PeopleNames, tuning: PeopleTuning = .bundled) -> CityPerson {
        person(home: home, index: index, names: names, shares: shares(home.surroundings, tuning: tuning), tuning: tuning)
    }

    static func person(home: PeopleHome, index: Int, names: PeopleNames, shares: [CityLifeStage: Double], tuning: PeopleTuning) -> CityPerson {
        let id = "\(home.placeID)#\(index)"
        let household = "\(home.placeID)#h\(index / max(1, tuning.residents.household))"
        var left = PeopleDraw.unit("stage|\(household)")
        var stage = CityLifeStage.worker
        for candidate in CityLifeStage.allCases {
            left -= shares[candidate] ?? 0
            if left < 0 {
                stage = candidate
                break
            }
        }
        let first = names.first.isEmpty ? "Alex" : names.first[PeopleDraw.index("first|\(id)", count: names.first.count)]
        let last = names.last.isEmpty ? "Berg" : names.last[PeopleDraw.index("last|\(household)", count: names.last.count)]
        return CityPerson(id: id, homeID: home.placeID, name: "\(first) \(last)", age: PeopleDraw.between("age|\(id)", tuning.stage(stage).ages), stage: stage)
    }

    public static func residents(of home: PeopleHome, names: PeopleNames, tuning: PeopleTuning = .bundled) -> [CityPerson] {
        let found = shares(home.surroundings, tuning: tuning)
        return (0..<max(0, home.residents)).map { person(home: home, index: $0, names: names, shares: found, tuning: tuning) }
    }

    public static func households(_ people: [CityPerson], tuning: PeopleTuning = .bundled) -> [CityHousehold] {
        let each = max(1, tuning.residents.household)
        return stride(from: 0, to: people.count, by: each).map { start in
            CityHousehold(id: start / each, people: Array(people[start..<min(start + each, people.count)]))
        }
    }

    public static func demand(_ homes: [PeopleHome], tuning: PeopleTuning = .bundled) -> [PeopleHomeDemand] {
        var people: [CityLifeStage: Double] = [:]
        for home in homes {
            for (stage, share) in shares(home.surroundings, tuning: tuning) { people[stage, default: 0] += share * Double(home.residents) }
        }
        let total = CityLifeStage.allCases.reduce(0.0) { $0 + (people[$1] ?? 0) }
        guard total > 0 else { return [] }
        return CityLifeStage.allCases.map { stage in
            PeopleHomeDemand(stage: stage, home: tuning.stage(stage).home, share: (people[stage] ?? 0) / total, people: Int((people[stage] ?? 0).rounded()))
        }.sorted { ($0.share, $1.id) > ($1.share, $0.id) }
    }
}
