import Foundation
import GameCore
import Events
import LateGame

public struct MuseumTrophy: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var shown: Bool
}

public struct MuseumTheme: Equatable, Sendable {
    public var word: String
    public var count: Int
    public var needed: Int
}

public struct MuseumRead: Equatable, Sendable {
    public var isOpen: Bool
    public var shownCount: Int
    public var theme: MuseumTheme?
    public var homeKey: String?
    public var homeTitle: String
    public var pieces: [HomeThing]
    public var cars: [String]
    public var trophies: [MuseumTrophy]
}

public extension GameEngine {
    static let museumTrophyLimit = 24
    static var museumPiecesToOpen: Int { LateTuning.bundled.museum.minPieces }

    var museumShownCount: Int {
        guard let key = museumHome else { return 0 }
        return homeThings().filter { $0.homeID == key }.count + parkedCars(in: key).count + museumTrophyThings().count
    }

    var museumIsOpen: Bool {
        guard let key = museumHome, let place = home(key), !place.isLet else { return false }
        return MuseumRules.canOpen(hasGallery: place.rooms.contains(.gallery), pieces: museumShownCount)
    }

    func museumShows(_ thingID: String) -> Bool {
        guard museumIsOpen else { return false }
        return homeThings().contains { $0.id == thingID && $0.homeID == museumHome }
    }

    private func museumTheme(_ pieces: [HomeThing], cars: Int, trophies: Int) -> MuseumTheme? {
        var counts: [(String, Int)] = [("car", cars), ("trophy", trophies)]
        for (kind, word) in [(HomeItemKind.art, "art"), (.watches, "watch"), (.wine, "wine"), (.yacht, "yacht"), (.object, "object")] {
            counts.append((word, pieces.filter { $0.kind == kind }.count))
        }
        guard let best = counts.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        return MuseumTheme(word: best.0, count: min(best.1, Self.museumPiecesToOpen), needed: Self.museumPiecesToOpen)
    }

    var museumHome: String? {
        state.homesRecord.museumHome.flatMap { key in home(key) == nil ? nil : key }
    }

    func museum() -> MuseumRead {
        let key = museumHome
        let shown = Set(state.homesRecord.museumTrophies)
        let trophies = Trophies.entries(state).filter { $0.reachedWeek != nil }
            .sorted { ($0.reachedWeek ?? 0, $1.id) > ($1.reachedWeek ?? 0, $0.id) }
            .map { MuseumTrophy(id: $0.id, name: $0.name, shown: shown.contains($0.id)) }
        let pieces: [HomeThing] = key.map { k in homeThings().filter { $0.homeID == k } } ?? []
        let cars: [String] = key.map { k in parkedCars(in: k).map(\.title) } ?? []
        return MuseumRead(isOpen: museumIsOpen, shownCount: museumShownCount, theme: museumTheme(pieces, cars: cars.count, trophies: trophies.filter(\.shown).count),
                          homeKey: key, homeTitle: key.flatMap { home($0)?.title } ?? "", pieces: pieces, cars: cars, trophies: trophies)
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
