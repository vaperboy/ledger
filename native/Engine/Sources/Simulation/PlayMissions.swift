import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum PlayMissions {
    public enum Period: String, CaseIterable, Sendable {
        case day, week

        public var days: Int { self == .day ? 1 : 7 }
        public var easyCount: Int { 2 }
        public var hardCount: Int { 1 }
        var storeKey: String { self == .day ? "d" : "w" }
        public func secondsLeft(from now: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> Double {
            let today: Int = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
            let ahead: Int = (today / days + 1) * days - today
            let turns: Date = calendar.date(byAdding: .day, value: ahead, to: calendar.startOfDay(for: now)) ?? now
            return max(0, turns.timeIntervalSince(now))
        }
        public func resetWords(from now: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
            "Resets in " + RealTimeWords.wait(secondsLeft(from: now, calendar: calendar))
        }
        var poolKey: String { self == .day ? "daily" : "weekly" }
        public var label: String { self == .day ? "Today" : "This week" }
        static let carryLimit = 12
    }

    public enum Tier: String, Sendable { case easy, hard }

    struct Def: Equatable {
        var id: String
        var tier: Tier
        var metric: String
        var scope: String
        var target: Double
        var days: Double
        var title: String
        var trades: [String]
        var families: [String]
        var features: [String]
        var states: [String]
    }

    static let file: JSONValue = ContentFile.load("season", "mission_pool")

    static func parse(_ e: JSONValue) -> Def? {
        guard let tier = Tier(rawValue: e["tier"].string), !e["id"].string.isEmpty else { return nil }
        func list(_ k: String) -> [String] { e["needs"][k].array.map { (v: JSONValue) -> String in v.string } }
        return Def(id: e["id"].string, tier: tier, metric: e["metric"].string, scope: e["scope"].string.isEmpty ? "all" : e["scope"].string,
                   target: e["target"].double, days: e["days"].double, title: e["title"].string,
                   trades: list("trade"), families: list("family"), features: list("feature"), states: list("state"))
    }

    static let pools: [Period: [Def]] = {
        var out: [Period: [Def]] = [:]
        for p in Period.allCases { out[p] = file[p.poolKey].array.compactMap { (e: JSONValue) -> Def? in PlayMissions.parse(e) } }
        return out
    }()

    static func pool(_ p: Period) -> [Def] { pools[p] ?? [] }

    public static func rewardXP(_ p: Period, _ tier: Tier) -> Int {
        switch (p, tier) {
        case (.day, .easy): return 12
        case (.day, .hard): return 30
        case (.week, .easy): return 40
        case (.week, .hard): return 100
        }
    }

    public static func rewardGold(_ p: Period, _ tier: Tier) -> Int {
        switch (p, tier) {
        case (.day, .easy): return 1
        case (.day, .hard): return 2
        case (.week, .easy): return 2
        case (.week, .hard): return 4
        }
    }

    static let moneyMetrics: Set<String> = ["rev", "profit", "mkt", "nw"]
    static let downMetrics: Set<String> = ["loans", "recv", "cmp"]

    static func openCompanies(_ s: GameState) -> [Company] { s.companies.filter { (c: Company) -> Bool in c.status == .open } }

    static func scoped(_ s: GameState, _ data: GameData, _ scope: String) -> [Company] {
        let all: [Company] = openCompanies(s)
        if scope.hasPrefix("trade:") {
            let id: String = String(scope.dropFirst(6))
            return all.filter { (c: Company) -> Bool in c.type == id }
        }
        if scope.hasPrefix("family:") {
            let f: String = String(scope.dropFirst(7))
            return all.filter { (c: Company) -> Bool in data.catalog[c.type]?.family == f }
        }
        return all
    }

    static func daysTrading(_ s: GameState, _ c: Company) -> Double {
        let from: Int = c.openedWeek ?? c.foundedWeek
        return Double(max(0, s.week - from) * 7 + s.day)
    }

    static func takingsSoFar(_ s: GameState, _ c: Company) -> Double {
        DayAccrual.point(c, week: s.week, day: s.day)[DayAccrual.pointSales] ?? 0
    }

    static func measuredDay(_ s: GameState, _ data: GameData, _ c: Company) -> Double {
        let booked: Double = c.activity.total["rev"] ?? 0
        let unbooked: Double = max(0, takingsSoFar(s, c) - booked)
        let average: Double = booked / max(7, daysTrading(s, c))
        if c.lastWeek.revenue > 0 { return average > 0 ? min(c.lastWeek.revenue / 7, average) : c.lastWeek.revenue / 7 }
        if average > 0 { return average }
        if unbooked > 0 { return unbooked / 7 }
        guard daysTrading(s, c) < 1, let bd = data.catalog[c.type], DailyTrade.tradesDaily(c, bd) else { return 0 }
        return bd.ticket * 6
    }

    static func dailyTakings(_ s: GameState, _ data: GameData, _ scope: String) -> Double {
        scoped(s, data, scope).reduce(0) { (n: Double, c: Company) -> Double in n + measuredDay(s, data, c) }
    }

    static func dailyProfit(_ s: GameState, _ data: GameData, _ scope: String) -> Double {
        var sum: Double = 0
        for c in scoped(s, data, scope) {
            let d: Double = daysTrading(s, c)
            guard d >= 7 else { continue }
            let average: Double = PeriodTotals.profit(c.activity.total) / d
            let recent: Double = DayAccrual.lastSevenDays(c) / Double(DayAccrual.windowDays)
            sum += DayAccrual.dayProfits(c).isEmpty ? average : min(average, recent)
        }
        return sum
    }

    static func reading(_ key: String, _ s: GameState, _ data: GameData, booked: Bool = false) -> Double {
        let parts: [String] = key.split(separator: "|", maxSplits: 1).map { (p: Substring) -> String in String(p) }
        let metric: String = parts.first ?? ""
        let scope: String = parts.count > 1 ? parts[1] : "all"
        switch metric {
        case "rev": return scoped(s, data, scope).reduce(0) { (n: Double, c: Company) -> Double in n + (booked ? c.activity.total["rev"] ?? 0 : takingsSoFar(s, c)) }
        case "profit": return scoped(s, data, scope).reduce(0) { (n: Double, c: Company) -> Double in n + (booked ? PeriodTotals.profit(c.activity.total) : DayAccrual.profitSoFar(c)) }
        case "mkt": return scoped(s, data, scope).reduce(0) { (n: Double, c: Company) -> Double in n + (c.activity.total["mkt"] ?? 0) }
        case "hire": return Double(scoped(s, data, scope).reduce(0) { (n: Int, c: Company) -> Int in n + s.staff(of: c).count })
        case "mgr": return Double(openCompanies(s).filter { (c: Company) -> Bool in c.managerID != nil }.count)
        case "cos": return Double(openCompanies(s).count)
        case "loans": return Double(s.loans.count)
        case "recv": return Double(openCompanies(s).reduce(0) { (n: Int, c: Company) -> Int in n + s.bills.receivables(of: c.id).count })
        case "cmp": return Double(PlayerGoals.openComplaints(s))
        case "nw": return Valuation.netWorth(s, trades: data.catalog).total
        default: return 0
        }
    }

    static func fits(_ d: Def, _ s: GameState, _ data: GameData, live: [Company], days: Int) -> Bool {
        if live.isEmpty { return false }
        if d.metric == "rev", dailyTakings(s, data, d.scope) <= 0 { return false }
        if d.metric == "nw", Valuation.netWorth(s, trades: data.catalog).total * d.target / 100 > dailyProfit(s, data, "all") * Double(days) { return false }
        if !d.trades.isEmpty, !live.contains(where: { (c: Company) -> Bool in d.trades.contains(c.type) }) { return false }
        if !d.families.isEmpty, !live.contains(where: { (c: Company) -> Bool in d.families.contains(data.catalog[c.type]?.family ?? "") }) { return false }
        for f in d.features {
            guard let feature = LevelFeature(rawValue: f), FeatureUnlocks.isUnlocked(feature, s) else { return false }
        }
        for st in d.states {
            switch st {
            case "profit": if dailyProfit(s, data, d.scope) <= 0 { return false }
            case "cmp": if PlayerGoals.openComplaints(s) == 0 { return false }
            case "recv": if reading("recv", s, data) == 0 { return false }
            case "loans": if s.loans.isEmpty { return false }
            case "nw": if Valuation.netWorth(s, trades: data.catalog).total <= 0 { return false }
            default: return false
            }
        }
        return true
    }

    static func available(_ p: Period, _ s: GameState, _ data: GameData) -> [Def] {
        let live: [Company] = openCompanies(s)
        return pool(p).filter { (d: Def) -> Bool in fits(d, s, data, live: live, days: p.days) && isWorthAsking(d, s, data) }
    }

    static let smallestAmount: Double = 50

    static func isWorthAsking(_ d: Def, _ s: GameState, _ data: GameData) -> Bool {
        switch d.metric {
        case "rev": return d.days * dailyTakings(s, data, d.scope) * headroom(d) >= smallestAmount
        case "profit": return d.days * dailyProfit(s, data, d.scope) * 0.6 >= smallestAmount
        case "nw": return Valuation.netWorth(s, trades: data.catalog).total * d.target / 100 >= smallestAmount
        default: return true
        }
    }

    struct Rng {
        var x: UInt64
        init(_ text: String) {
            var h: UInt64 = 0xcbf29ce484222325
            for b in text.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
            x = h
        }
        mutating func next() -> UInt64 {
            x = x &+ 0x9e3779b97f4a7c15
            var z: UInt64 = x
            z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
            z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
            return z ^ (z >> 31)
        }
        mutating func below(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }
    }

    static func shuffled(_ list: [Def], _ rng: inout Rng) -> [Def] {
        var a: [Def] = list.sorted { (x: Def, y: Def) -> Bool in x.id < y.id }
        if a.count > 1 {
            for i in stride(from: a.count - 1, to: 0, by: -1) { a.swapAt(i, rng.below(i + 1)) }
        }
        return a
    }

    static func draw(_ p: Period, _ s: GameState, _ data: GameData, index: Int, key: String, excluding held: Set<String> = []) -> [Def] {
        var rng = Rng("\(key)|\(p.rawValue)|\(index)")
        let avail: [Def] = available(p, s, data).filter { (d: Def) -> Bool in !held.contains(d.id) }
        var chosen: [Def] = []
        func take(_ tier: Tier, _ count: Int) {
            let list: [Def] = shuffled(avail.filter { (d: Def) -> Bool in d.tier == tier }, &rng)
            var used: Set<String> = Set(chosen.map { (d: Def) -> String in d.metric })
            var got: Int = 0
            for d in list where got < count && !used.contains(d.metric) {
                chosen.append(d); used.insert(d.metric); got += 1
            }
            for d in list where got < count && !chosen.contains(d) {
                chosen.append(d); got += 1
            }
        }
        take(.easy, p.easyCount)
        take(.hard, p.hardCount)
        return chosen
    }

    static func tidy(_ x: Double) -> Double {
        guard x.isFinite, x > 0 else { return 1 }
        let p: Double = pow(10, floor(log10(x)) - 1)
        return max(1, (x / p).rounded() * p)
    }

    static func headroom(_ d: Def) -> Double { d.days < Double(Period.week.days) ? 0.8 : 1 }

    static func entry(_ d: Def, _ s: GameState, _ data: GameData, _ cur: Currency) -> JSONValue {
        let rk: String = d.metric + "|" + d.scope
        var target: Double = d.target
        var title: String = d.title
        switch d.metric {
        case "rev": target = tidy(d.days * dailyTakings(s, data, d.scope) * headroom(d))
        case "profit": target = tidy(d.days * dailyProfit(s, data, d.scope) * 0.6)
        case "nw": target = tidy(max(0, Valuation.netWorth(s, trades: data.catalog).total) * d.target / 100)
        default: break
        }
        if title.contains("{amt}") { title = title.replacingOccurrences(of: "{amt}", with: cur.amount(target)) }
        return .object(["id": .string(d.id), "t": .string(d.tier.rawValue), "rk": .string(rk), "n": .number(target), "x": .number(0),
                        "b": .number(reading(rk, s, data)), "ti": .string(title), "c": .number(0), "s": .number(1)])
    }

    public static let storeKey = "msn"

    static func isDone(_ e: JSONValue) -> Bool { e["n"].double > 0 && e["x"].double >= e["n"].double }

    public static func sync(_ s: inout GameState, data: GameData, currency cur: Currency, today: Int, key: String? = nil) {
        guard Tutorial.isComplete(s), !openCompanies(s).isEmpty else { return }
        var root: JSONValue = s.rest[storeKey] ?? .object([:])
        let who: String = key ?? (root["pk"].string.isEmpty ? String(s.seed) : root["pk"].string)
        if root["pk"].string != who { root["pk"] = .string(who) }
        for p in Period.allCases {
            let idx: Int = today / p.days
            var set: JSONValue = root[p.storeKey]
            if set.isNull || set["i"].int != idx {
                let old: [JSONValue] = set["l"].array + set["k"].array
                let carry: [JSONValue] = old.filter { (e: JSONValue) -> Bool in isDone(e) && e["c"].int == 0 }.suffix(Period.carryLimit).map { (e: JSONValue) -> JSONValue in e }
                let held: Set<String> = Set(carry.map { (e: JSONValue) -> String in e["id"].string })
                let picked: [JSONValue] = draw(p, s, data, index: idx, key: who, excluding: held).map { (d: Def) -> JSONValue in entry(d, s, data, cur) }
                set = .object(["i": .number(Double(idx)), "l": .array(picked), "k": .array(carry)])
            }
            var list: [JSONValue] = set["l"].array
            if list.count < p.easyCount + p.hardCount, !list.contains(where: { (e: JSONValue) -> Bool in e["c"].int != 0 }) {
                let held: Set<String> = Set(set["k"].array.map { (e: JSONValue) -> String in e["id"].string })
                let fresh: [Def] = draw(p, s, data, index: idx, key: who, excluding: held)
                if fresh.count > list.count { list = fresh.map { (d: Def) -> JSONValue in entry(d, s, data, cur) } }
            }
            for i in list.indices where !isDone(list[i]) {
                let rk: String = list[i]["rk"].string
                let r: Double = reading(rk, s, data, booked: list[i]["s"].int == 0)
                let metric: String = String(rk.split(separator: "|").first ?? "")
                let delta: Double = downMetrics.contains(metric) ? list[i]["b"].double - r : r - list[i]["b"].double
                let n: Double = list[i]["n"].double
                list[i]["x"] = .number(min(n, max(list[i]["x"].double, delta)))
            }
            set["l"] = .array(list)
            root[p.storeKey] = set
        }
        if s.rest[storeKey] != root { s.rest[storeKey] = root }
    }

    public struct Entry: Equatable, Sendable, Identifiable {
        public var period: Period
        public var missionID: String
        public var tier: Tier
        public var title: String
        public var progress: Double
        public var target: Double
        public var claimed: Bool
        public var carried: Bool
        public var xp: Int
        public var gold: Int
        public var money: Bool
        public var id: String { period.rawValue + ":" + (carried ? "carried:" : "") + missionID }
        public var done: Bool { target > 0 && progress >= target }
        public var ready: Bool { done && !claimed }
        public var fraction: Double { target > 0 ? min(1, max(0, progress / target)) : 0 }
    }

    static func view(_ e: JSONValue, _ p: Period, carried: Bool) -> Entry {
        let tier: Tier = Tier(rawValue: e["t"].string) ?? .easy
        return Entry(period: p, missionID: e["id"].string, tier: tier, title: e["ti"].string,
                     progress: e["x"].double, target: e["n"].double, claimed: e["c"].int != 0, carried: carried,
                     xp: rewardXP(p, tier), gold: rewardGold(p, tier),
                     money: moneyMetrics.contains(String(e["rk"].string.split(separator: "|").first ?? "")))
    }

    public static func entries(_ s: GameState, _ p: Period, today: Int) -> [Entry] {
        let set: JSONValue = (s.rest[storeKey] ?? .null)[p.storeKey]
        guard !set.isNull else { return [] }
        let carried: [Entry] = set["k"].array.filter { (e: JSONValue) -> Bool in e["c"].int == 0 }.map { (e: JSONValue) -> Entry in view(e, p, carried: true) }
        guard set["i"].int == today / p.days else { return carried }
        return carried + set["l"].array.map { (e: JSONValue) -> Entry in view(e, p, carried: false) }
    }

    public static func ready(_ s: GameState, today: Int) -> [Entry] {
        Period.allCases.flatMap { (p: Period) -> [Entry] in entries(s, p, today: today).filter { (e: Entry) -> Bool in e.ready } }
    }

    public enum Result: Equatable, Sendable {
        case claimed(title: String, xp: Int, gold: Int)
        case notReady
    }

    @discardableResult
    public static func claim(_ s: inout GameState, period p: Period, id: String) -> Result {
        var root: JSONValue = s.rest[storeKey] ?? .null
        var set: JSONValue = root[p.storeKey]
        for field in ["k", "l"] {
            var list: [JSONValue] = set[field].array
            guard let i = list.firstIndex(where: { (e: JSONValue) -> Bool in e["id"].string == id && isDone(e) && e["c"].int == 0 }) else { continue }
            let tier: Tier = Tier(rawValue: list[i]["t"].string) ?? .easy
            let title: String = list[i]["ti"].string
            list[i]["c"] = .number(1)
            set[field] = .array(list)
            root[p.storeKey] = set
            s.rest[storeKey] = root
            let xp: Int = rewardXP(p, tier)
            let key: String = "\(p.storeKey)|\(set["i"].int)|\(id)"
            guard let paid = Rewards.grant(&s, source: .mission, key: key, xp: xp, gold: rewardGold(p, tier)) else { return .notReady }
            return .claimed(title: title, xp: paid.xp, gold: paid.gold)
        }
        return .notReady
    }
}

public extension GameEngine {
    mutating func syncMissions(key: String? = nil) {
        let day: Int = TrustedClock.today()
        update { s, d, ctx in
            PlayMissions.sync(&s, data: d, currency: ctx.homeCurrency(s), today: day, key: key)
            FirstSteps.payLeftovers(&s)
            FirstSteps.sync(&s)
        }
    }

    func missionEntries(_ p: PlayMissions.Period) -> [PlayMissions.Entry] {
        PlayMissions.entries(state, p, today: TrustedClock.today())
    }

    var missionsReady: [PlayMissions.Entry] { PlayMissions.ready(state, today: TrustedClock.today()) }

    @discardableResult
    mutating func claimMission(_ p: PlayMissions.Period, id: String) -> PlayMissions.Result {
        var r: PlayMissions.Result = .notReady
        update { s, _, _ in r = PlayMissions.claim(&s, period: p, id: id) }
        return r
    }
}
