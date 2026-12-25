import Foundation
import GameCore

public struct MatchingSet: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var items: [String]
}

public enum MatchingSets {
    public static let all: [MatchingSet] = ContentFile.load("cosmetics", "gold_cosmetics")["sets"].array.map { (e: JSONValue) -> MatchingSet in
        MatchingSet(id: e["id"].string, title: e["title"].string, items: e["items"].array.map { (v: JSONValue) -> String in v.string })
    }

    public static func set(_ id: String) -> MatchingSet? { all.first { $0.id == id } }
}

public struct ClubPiece: Equatable, Sendable {
    public var month: String
    public var item: GoldCosmetic
}

public enum SupporterClub {
    public static let products: [LedgerProduct] = [.plusMonthly, .plusYearly]

    public static let pieces: [ClubPiece] = ContentFile.load("cosmetics", "gold_cosmetics")["club"].array.compactMap { (e: JSONValue) -> ClubPiece? in
        GoldCosmetics.cosmetic(e["id"].string).map { (c: GoldCosmetic) -> ClubPiece in ClubPiece(month: e["month"].string, item: c) }
    }

    static func days(_ month: String) -> Range<Int>? {
        let parts: [Int] = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        let start: Int = SeasonCatalog.eraDay(year: parts[0], month: parts[1], day: 1)
        let end: Int = SeasonCatalog.eraDay(year: parts[1] == 12 ? parts[0] + 1 : parts[0], month: parts[1] == 12 ? 1 : parts[1] + 1, day: 1)
        return start < end ? start..<end : nil
    }

    public static func current(today: Int = SeasonCatalog.today()) -> ClubPiece? {
        pieces.first { (p: ClubPiece) -> Bool in days(p.month)?.contains(today) == true }
    }

    public static func next(today: Int = SeasonCatalog.today()) -> ClubPiece? {
        pieces.filter { (p: ClubPiece) -> Bool in (days(p.month)?.lowerBound ?? 0) > today }.min { (a: ClubPiece, b: ClubPiece) -> Bool in a.month < b.month }
    }
}

public enum StoreCollection: String, CaseIterable, Sendable {
    case home, garage, showroom, building

    public var title: String {
        switch self {
        case .home: return "Furniture sets"
        case .garage: return "Garage styles"
        case .showroom: return "Showroom interiors"
        case .building: return "Building styles"
        }
    }

    public var kind: String {
        switch self {
        case .home: return "homeStyle"
        case .garage: return "garageStyle"
        case .showroom: return "showroomInterior"
        case .building: return "buildingStyle"
        }
    }

    public static func items(kind: String, pool: [GoldCosmetic], owned: Set<String>) -> [GoldCosmetic] {
        pool.filter { (c: GoldCosmetic) -> Bool in c.item.kind.rawValue == kind && !owned.contains(c.id) }
    }
}
