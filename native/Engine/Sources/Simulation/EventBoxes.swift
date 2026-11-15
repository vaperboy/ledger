import Foundation
import GameCore

/// The three boxes of an event, mirroring the Basic, Premium and Elite boxes.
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

/// One box of an event: a tier of the set with the exclusive epic and legendary items it can drop.
public struct EventBox: Equatable, Sendable, Identifiable {
    public var id: String
    public var tier: EventTier
    public var setID: String
    public var setTitle: String
    /// The set's box picture (Content/art/<art>.png), shared by its three boxes; drawn as a plain box until the file exists.
    public var art: String
    public var colors: [UInt32]
    public var items: [String]
    public var kind: BoxKind { tier.kind }
    /// "Basic", "Premium" or "Elite".
    public var title: String { tier.title }
    /// The box with its event, as in "Neon Nights Elite box".
    public var fullTitle: String { setTitle + " " + tier.title + " box" }
}

public struct EventSet: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var art: String
    public var colors: [UInt32]
    /// Basic, Premium and Elite, in that order.
    public var boxes: [EventBox]
    /// Every exclusive item of the set.
    public var items: [String]
}

/// The event on sale: one set with three boxes, changing every rotationDays days from the epoch (UTC days). The server picks the same set
/// from the same file; its answer wins when it has sent one.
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

    /// Every event item as a cosmetic (source .event). Only event boxes give them.
    public static let cosmetics: [GoldCosmetic] = file["sets"].array.flatMap { (s: JSONValue) -> [GoldCosmetic] in
        s["items"].array.map { (e: JSONValue) -> GoldCosmetic in GoldCosmetics.parse(e, source: .event) }
    }

    /// Today as a UTC era day on the trusted clock, the day the server rotates by.
    public static func utcDay() -> Int {
        var cal: Calendar = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? cal.timeZone
        return cal.ordinality(of: .day, in: .era, for: TrustedClock.now()) ?? 0
    }

    /// The rotation number of a day (0 at the epoch).
    public static func rotation(day: Int) -> Int {
        let d: Int = day - epochDay
        return d >= 0 ? d / rotationDays : -((-d + rotationDays - 1) / rotationDays)
    }

    /// The rotation shown now: the server's when it has answered, else the one of today.
    public static func currentRotation(day: Int? = nil) -> Int {
        if day == nil, let r = ServerPriceBook.shared.value("events", "rotation") { return r }
        return rotation(day: day ?? utcDay())
    }

    public static func set(rotation r: Int) -> EventSet? {
        guard !sets.isEmpty else { return nil }
        return sets[((r % sets.count) + sets.count) % sets.count]
    }

    /// The event on sale.
    public static func currentSet(day: Int? = nil) -> EventSet? { set(rotation: currentRotation(day: day)) }

    /// The three boxes on sale: Basic, Premium, Elite.
    public static func current(day: Int? = nil) -> [EventBox] { currentSet(day: day)?.boxes ?? [] }

    public static func box(_ kind: BoxKind, day: Int? = nil) -> EventBox? {
        guard let tier = kind.eventTier else { return nil }
        return current(day: day).first { $0.tier == tier }
    }

    /// The first UTC day of the next rotation.
    public static func nextChangeDay(day: Int? = nil) -> Int { epochDay + (currentRotation(day: day) + 1) * rotationDays }

    /// The event an item belongs to.
    public static func home(of itemID: String) -> EventSet? { sets.first { $0.items.contains(itemID) } }

    /// The lowest tier of its event that drops an item.
    public static func firstTier(of itemID: String) -> EventTier? { home(of: itemID)?.boxes.first { $0.items.contains(itemID) }?.tier }

    /// Unowned exclusive items of one rarity in the box of a tier.
    public static func pool(_ kind: BoxKind, _ rarity: BoxRarity, owned: Set<String>, day: Int? = nil) -> [GoldCosmetic] {
        guard let b = box(kind, day: day) else { return [] }
        return cosmetics.filter { (c: GoldCosmetic) -> Bool in b.items.contains(c.id) && c.rarity == rarity && !owned.contains(c.id) }
    }
}
