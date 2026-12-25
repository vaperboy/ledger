import Foundation
import GameCore

public struct StoreDeal: Equatable, Sendable, Identifiable {
    public var item: GoldCosmetic
    public var basePrice: Int
    public var percent: Int
    public var price: Int
    public var id: String { item.id }

    public init(item: GoldCosmetic, basePrice: Int, percent: Int, price: Int) {
        self.item = item
        self.basePrice = basePrice
        self.percent = percent
        self.price = price
    }
}

public struct SeasonPick: Equatable, Sendable, Identifiable {
    public var item: GoldCosmetic
    public var price: Int
    public var id: String { item.id }

    public init(item: GoldCosmetic, price: Int) {
        self.item = item
        self.price = price
    }
}

public struct ItemBundle: Equatable, Sendable, Identifiable {
    public var kind: SeasonReward.Kind
    public var items: [GoldCosmetic]
    public var singlesPrice: Int
    public var price: Int
    public var percent: Int
    public var setID: String
    public var name: String
    public var full: Int
    public var id: String { setID.isEmpty ? kind.rawValue : setID }
    public var title: String { name.isEmpty ? GoldDeals.bundleTitle(kind) : name }
    public var isMatching: Bool { !setID.isEmpty }

    public init(kind: SeasonReward.Kind, items: [GoldCosmetic], singlesPrice: Int, price: Int, percent: Int,
                setID: String = "", name: String = "", full: Int = GoldDeals.bundleSize) {
        self.setID = setID
        self.name = name
        self.full = full
        self.kind = kind
        self.items = items
        self.singlesPrice = singlesPrice
        self.price = price
        self.percent = percent
    }
}

public struct StarterPack: Equatable, Sendable {
    public var boxes: [(kind: BoxKind, count: Int)]
    public var singlesPrice: Int
    public var price: Int
    public var percent: Int

    public init(boxes: [(kind: BoxKind, count: Int)], singlesPrice: Int, price: Int, percent: Int) {
        self.boxes = boxes
        self.singlesPrice = singlesPrice
        self.price = price
        self.percent = percent
    }

    public static func == (a: StarterPack, b: StarterPack) -> Bool {
        a.singlesPrice == b.singlesPrice && a.price == b.price && a.percent == b.percent
            && a.boxes.map { "\($0.kind.rawValue)\($0.count)" } == b.boxes.map { "\($0.kind.rawValue)\($0.count)" }
    }
}

public enum GoldDeals {
    public static let dealCount = 3
    public static let seasonPickCount = 4
    public static let bundleSize = 4
    public static let bundlePercent = 25
    public static let starterPercent = 34
    public static let dealPercents: [Int] = [20, 25, 30, 40]
    public static let bundleKinds: [SeasonReward.Kind] = [.outfit, .backdrop, .richListFlair]
    public static let starterBoxes: [(kind: BoxKind, count: Int)] = [(.cabinet, 3), (.grand, 1)]

    public static func bundleTitle(_ kind: SeasonReward.Kind) -> String {
        switch kind {
        case .outfit: return "Outfit set"
        case .backdrop: return "Backdrop set"
        default: return "Flair set"
        }
    }

    public static func discounted(_ base: Int, percent: Int) -> Int { max(1, (base * (100 - percent) + 50) / 100) }

    public static func week(day: Int) -> Int { day / 7 }

    public static func seasonNumber(today: Int = SeasonCatalog.today()) -> Int { SeasonCatalog.number(onDay: today) ?? 1 }

    public static func seasonEndDay(season: Int) -> Int { (SeasonCatalog.startDay(of: season) ?? 0) + SeasonPass.seasonDays }

    public static func daysLeft(today: Int = SeasonCatalog.today()) -> Int { max(0, seasonEndDay(season: seasonNumber(today: today)) - today) }

    static func key(_ id: String, _ salt: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in (salt + ":" + id).utf8 {
            h ^= UInt64(b)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }

    static func ranked(_ pool: [GoldCosmetic], salt: String) -> [GoldCosmetic] {
        pool.map { (c: GoldCosmetic) -> (c: GoldCosmetic, k: UInt64) in (c, key(c.id, salt)) }
            .sorted { (a: (c: GoldCosmetic, k: UInt64), b: (c: GoldCosmetic, k: UInt64)) -> Bool in a.k == b.k ? a.c.id < b.c.id : a.k < b.k }
            .map { (x: (c: GoldCosmetic, k: UInt64)) -> GoldCosmetic in x.c }
    }

    public static func seasonPicks(season: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> [SeasonPick] {
        ranked(StoreRotation.eligible(today: today), salt: "season:\(season)").prefix(seasonPickCount).compactMap { (c: GoldCosmetic) -> SeasonPick? in
            guard !owned.contains(c.id), let price = StoreRotation.price(c) else { return nil }
            return SeasonPick(item: c, price: price)
        }
    }

    public static func percent(for id: String, day: Int) -> Int {
        dealPercents[Int(key(id, "percent:\(day)") % UInt64(dealPercents.count))]
    }

    public static func daily(day: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> [StoreDeal] {
        let held: Set<String> = Set(seasonPicks(season: seasonNumber(today: today), today: today).map { (p: SeasonPick) -> String in p.id })
        let pool: [GoldCosmetic] = StoreRotation.eligible(today: today).filter { !held.contains($0.id) }
        return ranked(pool, salt: "deal:\(day)").prefix(dealCount).compactMap { (c: GoldCosmetic) -> StoreDeal? in
            guard !owned.contains(c.id), let base = StoreRotation.price(c) else { return nil }
            let cut: Int = percent(for: c.id, day: day)
            return StoreDeal(item: c, basePrice: base, percent: cut, price: discounted(base, percent: cut))
        }
    }

    public static func dealPrice(id: String, day: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> Int? {
        daily(day: day, today: today, owned: owned).first { $0.id == id }?.price
    }

    public static func limitedPrice(id: String, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> Int? {
        seasonPicks(season: seasonNumber(today: today), today: today, owned: owned).first { $0.id == id }?.price
    }

    public static func itemBundle(_ kind: SeasonReward.Kind, day: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> ItemBundle? {
        guard bundleKinds.contains(kind) else { return nil }
        let pool: [GoldCosmetic] = StoreRotation.eligible(today: today).filter { $0.item.kind == kind }
        let set: [GoldCosmetic] = Array(ranked(pool, salt: "set:\(kind.rawValue):\(week(day: day))").prefix(bundleSize))
        let open: [GoldCosmetic] = set.filter { !owned.contains($0.id) }
        guard open.count >= 2 else { return nil }
        let singles: Int = open.reduce(0) { (sum: Int, c: GoldCosmetic) -> Int in sum + (StoreRotation.price(c) ?? 0) }
        return ItemBundle(kind: kind, items: open, singlesPrice: singles, price: discounted(singles, percent: bundlePercent), percent: bundlePercent)
    }

    public static func itemBundles(day: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> [ItemBundle] {
        bundleKinds.compactMap { (k: SeasonReward.Kind) -> ItemBundle? in itemBundle(k, day: day, today: today, owned: owned) }
            + MatchingSets.all.compactMap { (s: MatchingSet) -> ItemBundle? in matchingBundle(s, today: today, owned: owned) }
    }

    public static func matchingBundle(_ set: MatchingSet, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> ItemBundle? {
        let pool: [String: GoldCosmetic] = Dictionary(StoreRotation.eligible(today: today).map { (c: GoldCosmetic) -> (String, GoldCosmetic) in (c.id, c) },
                                                      uniquingKeysWith: { (a: GoldCosmetic, _: GoldCosmetic) -> GoldCosmetic in a })
        let open: [GoldCosmetic] = set.items.compactMap { (id: String) -> GoldCosmetic? in owned.contains(id) ? nil : pool[id] }
        guard open.count >= 2 else { return nil }
        let singles: Int = open.reduce(0) { (sum: Int, c: GoldCosmetic) -> Int in sum + (StoreRotation.price(c) ?? 0) }
        return ItemBundle(kind: .theme, items: open, singlesPrice: singles, price: discounted(singles, percent: bundlePercent), percent: bundlePercent,
                          setID: set.id, name: set.title, full: set.items.count)
    }

    public static func itemBundle(id: String, day: Int, today: Int = SeasonCatalog.today(), owned: Set<String> = []) -> ItemBundle? {
        if let set = MatchingSets.set(id) { return matchingBundle(set, today: today, owned: owned) }
        return SeasonReward.Kind(rawValue: id).flatMap { (k: SeasonReward.Kind) -> ItemBundle? in itemBundle(k, day: day, today: today, owned: owned) }
    }

    public static var starter: StarterPack {
        let singles: Int = starterBoxes.reduce(0) { (sum: Int, b: (kind: BoxKind, count: Int)) -> Int in sum + b.kind.price * b.count }
        return StarterPack(boxes: starterBoxes, singlesPrice: singles, price: discounted(singles, percent: starterPercent), percent: starterPercent)
    }
}
