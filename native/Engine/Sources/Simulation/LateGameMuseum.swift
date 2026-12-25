import Foundation
import GameCore
import LateGame

public struct MuseumPiece: Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: String
    public var title: String
    public var artItemID: String
}

public struct HomeMuseumRead: Equatable, Sendable {
    public var homeKey: String
    public var title: String
    public var pieces: [MuseumPiece]
    public var trophies: [String]
    public var themes: [String]
    public var piecesNeeded: Int
    public var canOpen: Bool
    public var isOpen: Bool
}

public extension GameEngine {
    func museum(_ key: String) -> HomeMuseumRead? {
        guard let home = home(key) else { return nil }
        var pieces = parkedCars(in: key).map { MuseumPiece(id: $0.id, kind: "car", title: $0.title, artItemID: $0.artItemID) }
        pieces += homeThings().filter { $0.homeID == key }.map { MuseumPiece(id: $0.id, kind: $0.kind.rawValue, title: $0.title, artItemID: $0.artItemID) }
        let hasGallery = home.rooms.contains(.gallery)
        return HomeMuseumRead(homeKey: key, title: home.title, pieces: pieces, trophies: state.homesRecord.plaques,
                          themes: MuseumRules.themes(kinds: pieces.map(\.kind)),
                          piecesNeeded: max(0, LateTuning.bundled.museum.minPieces - pieces.count),
                          canOpen: !home.isLet && MuseumRules.canOpen(hasGallery: hasGallery, pieces: pieces.count),
                          isOpen: state.homesRecord.museum == key)
    }

    @discardableResult
    mutating func openMuseum(_ key: String) -> Bool {
        guard museum(key)?.canOpen == true else { return false }
        update { s, _, _ in
            var record = s.homesRecord
            record.museum = key
            s.homesRecord = record
        }
        return true
    }

    mutating func closeMuseum() {
        update { s, _, _ in
            var record = s.homesRecord
            record.museum = nil
            s.homesRecord = record
        }
    }
}
