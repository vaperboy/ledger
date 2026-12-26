import Foundation
import GameCore
import Countries
import Finance

public enum LevelFeature: String, CaseIterable, Sendable {
    case marketing, store, management, phone, auctions, suppliers, insurance, rivals, newCompany, group, rankings, research
    case marketplace, invest, weeklyPlan, exchange, bigTrades, chain, ventures, franchise, jointVentures, airStay, abroad, luxury
}

public enum LevelCurve {
    public static let maxLevel = 100

    public static func threshold(_ level: Int) -> Int { 25 * level * max(0, level - 1) }

    public static func level(forXP xp: Int) -> Int {
        var l = 1
        while l < maxLevel && threshold(l + 1) <= xp { l += 1 }
        return l
    }

    public static func xp(_ s: GameState) -> Int { max(0, s.rest["lvl"]?["xp"].int ?? 0) }
    public static func level(_ s: GameState) -> Int { level(forXP: xp(s)) }
}

public enum FeatureUnlocks {
    public struct Row: Equatable, Sendable {
        public var feature: LevelFeature
        public var level: Int
        public var title: String
        public var gives: String
        public var hint: String
    }

    public static let table: [Row] = [
        Row(feature: .store, level: 2, title: "Store", gives: "open boxes and spend gold on plans and looks", hint: "Open your boxes here."),
        Row(feature: .auctions, level: 3, title: "Auctions", gives: "sell your artifacts or bid on other players' pieces", hint: "List a piece or bid on one."),
        Row(feature: .rivals, level: 4, title: "Competing players", gives: "see the players who compete in your market and how they price", hint: "Open a competing player to see how they price."),
        Row(feature: .newCompany, level: 5, title: "More companies", gives: "start a second company", hint: "Pick a trade for your second company."),
        Row(feature: .chain, level: 6, title: "More locations", gives: "use several buildings for one business, one per location", hint: "Open the Locations list of a business."),
        Row(feature: .group, level: 7, title: "Group", gives: "see all your companies as one group", hint: "Find every company in Group."),
        Row(feature: .rankings, level: 9, title: "Rankings", gives: "see how your companies rank against other players", hint: "Climb the board to bring in customers."),
        Row(feature: .research, level: 11, title: "Market research", gives: "study a market before you spend on it", hint: "Research a market before you open in it."),
        Row(feature: .weeklyPlan, level: 14, title: "Weekly plan", gives: "pick one thing each company focuses on this week", hint: "Pick this week's focus for a company."),
        Row(feature: .bigTrades, level: 16, title: "Big trades", gives: "open big trades such as hotels, store chains and factories", hint: "Pick a big trade for a company."),
        Row(feature: .franchise, level: 18, title: "Franchise this company", gives: "let other owners open units under your name", hint: "Set the fee and open for owners."),
        Row(feature: .jointVentures, level: 19, title: "Joint ventures", gives: "start a company together with a friend", hint: "Pick a friend to start one with."),
        Row(feature: .abroad, level: 21, title: "Expand abroad", gives: "open a subsidiary in another country and open the largest trades such as airlines and oil and gas", hint: "Pick a country for your first subsidiary."),
        Row(feature: .luxury, level: 22, title: "Luxury", gives: "spend your wealth on cars, art, yachts and homes", hint: "Treat yourself to a first piece."),
    ]

    public static let laterRows: [LevelFeature: LaterFeature] = [.research: .marketResearch, .franchise: .franchise, .weeklyPlan: .weeklyPlan]

    public static var listed: [Row] {
        table.filter { (r: Row) -> Bool in laterRows[r.feature].map { LaterFeatures.offers($0) } ?? true }
    }

    public static let startingElements: [String] = ["Home", "Next day", "One company"]

    static let startingRows: [Row] = [
        opening(.invest, "Invest", "buy shares and follow the market", "Look at a company before you buy its shares."),
        opening(.exchange, "Exchange", "trade on the stock exchange", "Pick a company and buy a few shares."),
        opening(.ventures, "Ventures", "pitch and back new ventures", "Open a venture to see what it needs."),
        opening(.suppliers, "Suppliers", "choose who sells you stock", "Tap a need to compare suppliers."),
        opening(.phone, "Phone", "keep your inbox, news and apps in one place", "Every app lives here. Open the Inbox first."),
        opening(.marketing, "Marketing", "advertise to bring in more customers and see what they say about you", "Open a company's Marketing and run a small ad."),
        opening(.management, "Managers", "hire a manager to run a company day to day", "Open a company's Manage page to hire one."),
        opening(.insurance, "Insurance", "cover your companies against fire, theft and lawsuits", "Pick the cover a company needs."),
        opening(.marketplace, "Marketplace", "buy used items from private sellers and haggle", "Find a bargain and haggle."),
        opening(.airStay, "AirStay", "rent out rooms and homes to guests", "List a room and set its price."),
    ]

    public static let startingFeatures: [LevelFeature] = startingRows.map { (r: Row) -> LevelFeature in r.feature }

    private static func opening(_ f: LevelFeature, _ title: String, _ gives: String, _ hint: String) -> Row {
        Row(feature: f, level: 1, title: title, gives: gives, hint: hint)
    }

    public static func opensAtStart(_ f: LevelFeature) -> Bool { startingFeatures.contains(f) }

    public static func row(_ f: LevelFeature) -> Row {
        (table + startingRows).first { (r: Row) -> Bool in r.feature == f } ?? Row(feature: f, level: LevelCurve.maxLevel, title: f.rawValue, gives: "", hint: "")
    }

    public static func unlockLevel(_ f: LevelFeature) -> Int { row(f).level }

    public static func lockLine(_ f: LevelFeature) -> String { "Unlocks at level \(unlockLevel(f))" }

    public static func visibility(_ f: LevelFeature, _ s: GameState) -> GateVisibility {
        if isUnlocked(f, s) { return .open }
        return nextUnlock(s)?.feature == f ? .locked(lockLine(f)) : .hidden
    }

    public static func launcherVisibility(_ f: LevelFeature, _ s: GameState) -> GateVisibility {
        isUnlocked(f, s) ? .open : .locked(lockLine(f))
    }

    public static func canStartCompany(_ s: GameState) -> Bool {
        !s.companies.contains { (c: Company) -> Bool in c.status.isLive } || isUnlocked(.newCompany, s)
    }

    public static func isUnlocked(_ f: LevelFeature, _ s: GameState) -> Bool {
        guard s.rest["ldr"] != nil, s.rest[allOpenKey] == nil, !opensAtStart(f) else { return true }
        return LevelCurve.level(s) >= unlockLevel(f) || openedBefore(f, s)
    }

    public static let allOpenKey = "lvlAll"

    public static func allOpen(_ s: GameState) -> Bool { s.rest[allOpenKey] != nil }

    public static func setAllOpen(_ s: inout GameState, _ on: Bool) { s.rest[allOpenKey] = on ? .bool(true) : nil }

    public static func nextUnlock(_ s: GameState) -> Row? {
        listed.filter { (r: Row) -> Bool in !isUnlocked(r.feature, s) }.min { (a: Row, b: Row) -> Bool in a.level < b.level }
    }

    public static func unlocks(atLevel l: Int) -> [Row] { listed.filter { (r: Row) -> Bool in r.level == l } }

    public static var highestLevel: Int { listed.map { (r: Row) -> Int in r.level }.max() ?? 1 }

    public static func refusal(_ f: LevelFeature, _ s: GameState) -> String? {
        isUnlocked(f, s) ? nil : row(f).title + " " + lockLine(f).lowercased()
    }

    static func openedBefore(_ f: LevelFeature, _ s: GameState) -> Bool {
        let seen: [JSONValue] = s.rest["lvl"]?["seen"].array ?? []
        if seen.contains(where: { (v: JSONValue) -> Bool in v.string == "level." + f.rawValue }) { return true }
        let opened: JSONValue = s.rest[Unlocks.globalKey] ?? .null
        return Unlocks.defs.contains { (d: Unlocks.Def) -> Bool in d.feature == f && !opened[d.id].isNull }
    }
}

public enum TradeUnlocks {
    public static let starterIDs: [String] = ["cafe", "barber", "foodtruck", "cleaning", "handy", "webdev", "photo", "kiosk", "bakery", "boutique", "carclean", "tutor", "cons", "pets", "mktg", "webshop"]
    public static let secondCompanyIDs: Set<String> = ["gym"]
    public static let bigOpeningCost = 300_000.0
    public static let largestOpeningCost = 1_500_000.0

    public static func isStarter(_ tradeID: String) -> Bool { starterIDs.contains(tradeID) }

    public static func feature(for t: Trade) -> LevelFeature? {
        if isStarter(t.id) { return nil }
        if secondCompanyIDs.contains(t.id) { return .newCompany }
        if t.openingCost > largestOpeningCost { return .abroad }
        if t.openingCost >= bigOpeningCost { return .bigTrades }
        return nil
    }

    public static func refusal(_ t: Trade, _ s: GameState) -> String? {
        guard let f = feature(for: t), !FeatureUnlocks.isUnlocked(f, s) else { return nil }
        return t.name + " " + FeatureUnlocks.lockLine(f).lowercased()
    }
}

public struct UnlockItem: Equatable, Sendable {
    public var id: String
    public var companyID: Int
    public var title: String
    public var unlocked: Bool
    public var reason: String
    public var since: Int?
    public var hiddenUntilUnlocked: Bool
    public var silent: Bool
    public var target: String
}

public enum Unlocks {
    static let key = "unlk"
    static let globalKey = "unlkG"

    struct Def {
        var id: String
        var title: String
        var hidden: Bool
        var silent: Bool
        var target: String
        var feature: LevelFeature
    }

    static let defs: [Def] = [
        Def(id: "board", title: "Board", hidden: true, silent: false, target: "board", feature: .management),
        Def(id: "research", title: "Market research", hidden: false, silent: true, target: "research", feature: .research),
        Def(id: "marketplace", title: "Marketplace", hidden: false, silent: true, target: "marketplace", feature: .marketplace),
        Def(id: "focus", title: "Weekly plan", hidden: true, silent: true, target: "focus", feature: .weeklyPlan),
        Def(id: "rivals", title: "Competing players", hidden: true, silent: true, target: "rivals", feature: .rivals),
    ]

    static func playerHas(_ s: GameState, _ id: String) -> Bool {
        if case .some(let g) = s.rest[globalKey], !g[id].isNull { return true }
        guard case .some(let t) = s.rest[key] else { return false }
        for cid in t.object.keys where !t[cid][id].isNull { return true }
        return false
    }

    public static func unlockedFeatures(_ s: GameState) -> [String] {
        defs.map { (d: Def) -> String in d.id }.filter { (id: String) -> Bool in playerHas(s, id) }
    }

    public static func weeksTraded(_ s: GameState, _ co: Company) -> Int {
        guard let w = co.openedWeek else { return 0 }
        return max(0, s.week - w)
    }

    static func boardPossible(_ s: GameState, _ co: Company) -> Bool {
        co.managerID != nil
    }

    static func alreadyUses(_ id: String, _ s: GameState, _ co: Company) -> Bool {
        switch id {
        case "research": return !co.value("res27")["r"].array.isEmpty
        default: return false
        }
    }

    public static func isOpen(_ s: GameState, _ id: String) -> Bool {
        if playerHas(s, id) { return true }
        guard let d = defs.first(where: { (x: Def) -> Bool in x.id == id }), d.id != "board" else { return false }
        return FeatureUnlocks.isUnlocked(d.feature, s)
    }

    static func check(_ d: Def, _ s: GameState, _ co: Company, context: FinanceContext) -> (ok: Bool, reason: String) {
        guard FeatureUnlocks.isUnlocked(d.feature, s) || alreadyUses(d.id, s, co) else { return (false, FeatureUnlocks.lockLine(d.feature)) }
        if d.id == "board" { return (boardPossible(s, co), "Opens when a manager or candidate could take a seat") }
        return (true, "")
    }

    static func record(_ s: GameState, _ id: String) -> JSONValue? {
        guard let g: JSONValue = s.rest[globalKey] else { return Optional<JSONValue>.none }
        let r: JSONValue = g[id]
        if r.isNull { return Optional<JSONValue>.none }
        return Optional<JSONValue>.some(r)
    }

    static func hasRecord(_ s: GameState, _ id: String) -> Bool {
        if case .some = record(s, id) { return true }
        return false
    }

    static func put(_ s: inout GameState, _ id: String, week: Int, shown: Bool, company: Int) {
        var g: JSONValue = s.rest[globalKey] ?? .object([:])
        g[id] = .object(["w": .number(Double(week)), "shown": .number(shown ? 1 : 0), "c": .number(Double(company))])
        s.rest[globalKey] = g
    }

    public static func migrate(_ s: inout GameState) {
        if case .some = s.rest[globalKey] { return }
        guard case .some(let t) = s.rest[key] else { return }
        var g: JSONValue = .object([:])
        for cid in t.object.keys.sorted() {
            for id in t[cid].object.keys.sorted() {
                let r: JSONValue = t[cid][id]
                let w: Int = r["w"].int
                let shown: Bool = r["shown"].int != 0
                let comp: Double = Double(Int(cid) ?? 0)
                let old: JSONValue = g[id]
                if old.isNull {
                    g[id] = .object(["w": .number(Double(w)), "shown": .number(shown ? 1 : 0), "c": .number(comp)])
                } else {
                    let earlier: Bool = w < old["w"].int
                    g[id] = .object(["w": .number(Double(min(w, old["w"].int))), "shown": .number(shown && old["shown"].int != 0 ? 1 : 0),
                                     "c": earlier ? .number(comp) : old["c"]])
                }
            }
        }
        s.rest[globalKey] = g
    }

    public static func state(_ s: GameState, companyID: Int, context: FinanceContext) -> [UnlockItem] {
        guard let co = s.company(companyID) else { return [] }
        var out: [UnlockItem] = []
        for d in defs {
            let c = check(d, s, co, context: context)
            let ok: Bool = c.ok || playerHas(s, d.id)
            out.append(UnlockItem(id: d.id, companyID: companyID, title: d.title, unlocked: ok, reason: ok ? "Open" : c.reason,
                                  since: record(s, d.id)?["w"].int, hiddenUntilUnlocked: d.hidden, silent: d.silent, target: d.target))
        }
        return out
    }

    public static func pending(_ s: GameState, context: FinanceContext) -> [UnlockItem] {
        guard case .some(let g) = s.rest[globalKey] else { return [] }
        let live: [Company] = s.companies.filter { (c: Company) -> Bool in c.status.isLive }
        var out: [UnlockItem] = []
        for d in defs where !d.silent {
            let r: JSONValue = g[d.id]
            if r.isNull || r["shown"].int != 0 { continue }
            guard let co = live.first(where: { (c: Company) -> Bool in c.id == r["c"].int }) ?? live.first else { continue }
            if let it = state(s, companyID: co.id, context: context).first(where: { (u: UnlockItem) -> Bool in u.id == d.id }) { out.append(it) }
        }
        return out.sorted { (a: UnlockItem, b: UnlockItem) -> Bool in
            let wa: Int = a.since ?? 0
            let wb: Int = b.since ?? 0
            if wa != wb { return wa < wb }
            return a.id < b.id
        }
    }

    public static func markShown(_ s: inout GameState, id: String, companyID: Int) {
        guard let r = record(s, id) else { return }
        put(&s, id, week: r["w"].int, shown: true, company: r["c"].int)
    }

    public static func weekly(_ s: inout GameState, context: FinanceContext) {
        migrate(&s)
        var first: Bool = true
        if case .some = s.rest[globalKey] { first = false } else { s.rest[globalKey] = .object([:]) }
        let ids: [Int] = s.companies.filter { (c: Company) -> Bool in (first ? c.status.isLive : (c.status == .open || c.status == .closed)) }.map { (c: Company) -> Int in c.id }
        for id in ids {
            for it in state(s, companyID: id, context: context) where it.unlocked && !hasRecord(s, it.id) {
                put(&s, it.id, week: s.week, shown: first || it.silent, company: id)
            }
        }
    }
}
