import Foundation
import GameCore
import Events

public struct MuseumTrophy: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var shown: Bool
}

public struct MuseumRead: Equatable, Sendable {
    public var homeKey: String?
    public var homeTitle: String
    public var pieces: [HomeThing]
    public var cars: [String]
    public var trophies: [MuseumTrophy]
}

public extension GameEngine {
    static let museumTrophyLimit = 24

    var museumHome: String? {
        state.homesRecord.museumHome.flatMap { key in home(key) == nil ? nil : key }
    }

    func museum() -> MuseumRead {
        let key = museumHome
        let shown = Set(state.homesRecord.museumTrophies)
        let trophies = Trophies.entries(state).filter { $0.reachedWeek != nil }
            .sorted { ($0.reachedWeek ?? 0, $1.id) > ($1.reachedWeek ?? 0, $0.id) }
            .map { MuseumTrophy(id: $0.id, name: $0.name, shown: shown.contains($0.id)) }
        return MuseumRead(homeKey: key, homeTitle: key.flatMap { home($0)?.title } ?? "",
                          pieces: key.map { k in homeThings().filter { $0.homeID == k } } ?? [],
                          cars: key.map { k in parkedCars(in: k).map(\.title) } ?? [], trophies: trophies)
    }

    func museumTrophyThings() -> [HomeVisit.Thing] {
        let chosen = state.homesRecord.museumTrophies
        guard !chosen.isEmpty else { return [] }
        let names = Dictionary(Trophies.entries(state).filter { $0.reachedWeek != nil }.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return chosen.prefix(Self.museumTrophyLimit).compactMap { id in names[id].map { HomeVisit.Thing(title: $0, kind: "trophy", artItemID: id, room: "") } }
    }

    @discardableResult
    mutating func setMuseumHome(_ key: String?) -> Bool {
        if let key, home(key) == nil { return false }
        update { s, _, _ in
            var record = s.homesRecord
            record.museumHome = key
            s.homesRecord = record
        }
        return true
    }

    @discardableResult
    mutating func setMuseumTrophy(_ id: String, shown: Bool) -> Bool {
        var chosen = state.homesRecord.museumTrophies.filter { $0 != id }
        if shown {
            guard Trophies.entries(state).contains(where: { $0.id == id && $0.reachedWeek != nil }), chosen.count < Self.museumTrophyLimit else { return false }
            chosen.append(id)
        }
        update { s, _, _ in
            var record = s.homesRecord
            record.museumTrophies = chosen
            s.homesRecord = record
        }
        return true
    }
}
