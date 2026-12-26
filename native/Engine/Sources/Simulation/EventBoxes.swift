import Foundation
import GameCore

public enum EventTier: String, CaseIterable, Sendable {
    case basic, premium, elite
    public var title: String { rawValue.capitalized }
    public var kind: BoxKind {
        switch self {
        case .basic: return .eventBasic
        case .premium: return .eventPremium
        case .elite: return .eventElite
        }
    }
}

public struct EventBox: Equatable, Sendable, Identifiable {
    public var id: String
    public var tier: EventTier
    public var setID: String
    public var setTitle: String
    public var art: String
    public var colors: [UInt32]
    public var items: [String]
    public var kind: BoxKind { tier.kind }
    public var title: String { tier.title }
    public var fullTitle: String { setTitle + " " + tier.title + " box" }
}

public struct EventSet: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var art: String
    public var colors: [UInt32]
    public var boxes: [EventBox]
    public var items: [String]
}

public enum EventBoxes {
    private static let file: JSONValue = ContentFile.load("boxes", "events")

    public static let rotationDays: Int = max(1, file["rotationDays"].int)
    public static let epochDay: Int = SeasonCatalog.eraDay(file["epoch"].string) ?? 0

    public static let sets: [EventSet] = file["sets"].array.map { (s: JSONValue) -> EventSet in
        let setID: String = s["id"].string
        let colors: [UInt32] = ContentFile.colors(s["colors"])
        var boxes: [EventBox] = []
        for tier in EventTier.allCases {
            guard let b = s["boxes"].array.first(where: { (b: JSONValue) -> Bool in b["tier"].string == tier.rawValue }) else { continue }
            boxes.append(EventBox(id: b["id"].string, tier: tier, setID: setID, setTitle: s["title"].string, art: s["art"].string, colors: colors,
                                  items: b["items"].array.map { (i: JSONValue) -> String in i.string }))
        }
        return EventSet(id: setID, title: s["title"].string, art: s["art"].string, colors: colors, boxes: boxes,
                        items: s["items"].array.map { (i: JSONValue) -> String in i["id"].string })
    }

    public static let cosmetics: [GoldCosmetic] = file["sets"].array.flatMap { (s: JSONValue) -> [GoldCosmetic] in
        s["items"].array.map { (e: JSONValue) -> GoldCosmetic in GoldCosmetics.parse(e, source: .event) }
    }

    public static func utcDay() -> Int {
        var cal: Calendar = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? cal.timeZone
        return cal.ordinality(of: .day, in: .era, for: TrustedClock.now()) ?? 0
    }

    public static func rotation(day: Int) -> Int {
        let d: Int = day - epochDay
        return d >= 0 ? d / rotationDays : -((-d + rotationDays - 1) / rotationDays)
    }

    public static func currentRotation(day: Int? = nil) -> Int {
        if day == nil, let r = ServerPriceBook.shared.value("events", "rotation") { return r }
        return rotation(day: day ?? utcDay())
    }

    public static func set(rotation r: Int) -> EventSet? {
        guard !sets.isEmpty else { return nil }
        return sets[((r % sets.count) + sets.count) % sets.count]
    }

    public static func currentSet(day: Int? = nil) -> EventSet? { set(rotation: currentRotation(day: day)) }

    public static func current(day: Int? = nil) -> [EventBox] { currentSet(day: day)?.boxes ?? [] }

    public static func box(_ kind: BoxKind, day: Int? = nil) -> EventBox? {
        guard let tier = kind.eventTier else { return nil }
        return current(day: day).first { $0.tier == tier }
    }

    public static func nextChangeDay(day: Int? = nil) -> Int { epochDay + (currentRotation(day: day) + 1) * rotationDays }

    public static func home(of itemID: String) -> EventSet? { sets.first { $0.items.contains(itemID) } }

    public static func firstTier(of itemID: String) -> EventTier? { home(of: itemID)?.boxes.first { $0.items.contains(itemID) }?.tier }

    public static func odds(of itemID: String, in kind: BoxKind, day: Int? = nil) -> (rarity: BoxRarity, percent: Double, among: Int)? {
        guard let b = box(kind, day: day), b.items.contains(itemID), let item = GoldCosmetics.cosmetic(itemID) else { return nil }
        let rarity: BoxRarity = item.rarity
        let weight: Int = BoxOdds.rows(kind).filter { (r: BoxRow) -> Bool in r.rarity == rarity && r.prize == .cosmetic }.reduce(0) { $0 + $1.weight }
        let among: Int = pool(kind, rarity, owned: [], day: day).count
        guard weight > 0, among > 0 else { return nil }
        return (rarity, Double(weight) * 100 / Double(BoxOdds.totalWeight), among)
    }

    public static func pool(_ kind: BoxKind, _ rarity: BoxRarity, owned: Set<String>, day: Int? = nil) -> [GoldCosmetic] {
        guard let b = box(kind, day: day) else { return [] }
        return cosmetics.filter { (c: GoldCosmetic) -> Bool in b.items.contains(c.id) && c.rarity == rarity && !owned.contains(c.id) && GoldCosmetics.isDrawn(c.id) }
    }
}
