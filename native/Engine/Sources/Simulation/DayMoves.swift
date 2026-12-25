import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum DayMove: String, CaseIterable, Sendable {
    case priceCut, priceRise, flyers, extraStock, extraShift, openLate

    public var title: String {
        switch self {
        case .priceCut: return "Price cut"
        case .priceRise: return "Price rise"
        case .flyers: return "Flyers"
        case .extraStock: return "Extra stock"
        case .extraShift: return "Extra shift"
        case .openLate: return "Open late"
        }
    }

    var costCategory: String {
        switch self {
        case .flyers: return "mkt"
        case .extraStock: return "cogs"
        case .extraShift, .openLate: return "wages"
        default: return "oth"
        }
    }

    func mods(_ o: DayOutlook) -> DayMods {
        switch self {
        case .priceCut: return DayMods(arrivals: 0.1, priceFactor: 0.95)
        case .priceRise: return DayMods(arrivals: -0.06, priceFactor: 1.04)
        case .flyers: return DayMods(arrivals: 0.08)
        case .extraStock: return o.shelf != nil ? DayMods(shelfAdd: shelfUnits(o)) : DayMods(fillStock: true)
        case .extraShift: return DayMods(roomFactor: 1.15)
        case .openLate: return DayMods(roomFactor: 1.3)
        }
    }

    func shelfUnits(_ o: DayOutlook) -> Double { (o.arrivals * 0.6).rounded(.up) + 2 }

    var lasting: (awareness: Double, reputation: Double, quality: Double) {
        switch self {
        case .priceCut: return (0.04, 0, 0)
        case .priceRise: return (0, -0.04, 0)
        case .flyers: return (0.04, 0, 0)
        case .extraStock: return (0, 0, 0)
        case .extraShift: return (0, 0.02, 0.04)
        case .openLate: return (0.02, 0, -0.06)
        }
    }

    static let awarenessWorth = 1.2
    static let reputationWorth = 1.0
    static let qualityWorth = 0.5

    func lastingValue(_ o: DayOutlook) -> Double {
        let l = lasting
        return (l.awareness * Self.awarenessWorth + l.reputation * Self.reputationWorth + l.quality * Self.qualityWorth) * o.expectedRevenue
    }

    func leave(_ co: inout Company) {
        let l = lasting
        co.awareness = clamp(co.awareness + l.awareness, 0, 100)
        co.reputation = clamp(co.reputation + l.reputation, 0, 100)
        co.quality = clamp(co.quality + l.quality, 0, 100)
    }

    var lastingLine: String {
        switch self {
        case .priceCut: return " Some new faces come back."
        case .priceRise: return " Regulars notice the price."
        case .flyers: return " More people learn your name."
        case .extraStock: return " Unsold stock is written off."
        case .extraShift: return " Better service is remembered."
        case .openLate: return " Tired staff, a bit more buzz."
        }
    }

    func cost(_ o: DayOutlook) -> Double {
        let raw: Double
        switch self {
        case .flyers: raw = max(o.printFloor, 0.05 * o.expectedRevenue)
        case .extraShift: raw = 0.06 * o.expectedRevenue
        case .openLate: raw = 0.15 * o.expectedRevenue
        case .extraStock: raw = (o.shelf != nil ? shelfUnits(o) : o.arrivals * (1 - o.stockFactor)) * o.unitCost
        default: raw = 0
        }
        return raw > 0 ? max(1, jsRound(raw)) : 0
    }

    func offered(_ o: DayOutlook) -> Bool {
        switch self {
        case .extraStock: return o.goods
        case .extraShift, .openLate: return o.room != nil
        default: return true
        }
    }

    func detail(_ o: DayOutlook, _ cur: Currency) -> String {
        let c: Double = cost(o)
        let shift: DayMods = mods(o)
        let f = DayMoves.forecast(shift, cost: c, o)
        let idle = DayMoves.forecast(.none, cost: 0, o)
        let customers: Int = Int(saturating: (f.units - idle.units).rounded())
        let money: Double = jsRound(f.net - idle.net)
        var parts: [String] = []
        if customers != 0 { parts.append(DayMoves.customers(abs(customers), more: customers > 0)) }
        else if shift.arrivals != 0 { parts.append(DayMoves.share(shift.arrivals)) }
        if abs(money) >= 1 { parts.append(cur.change(money) + " profit") }
        if parts.isEmpty { parts.append("no change") }
        let priceLine: String = shift.priceFactor == 1 ? ""
            : " Prices \(Figures.percent(abs(shift.priceFactor - 1), decimals: 0)) " + (shift.priceFactor > 1 ? "higher." : "lower.")
        let costLine: String = c > 0 ? " Costs " + cur.amount(c) + "." : ""
        return "About " + parts.joined(separator: ", ") + " today." + priceLine + costLine + lastingLine
    }
}

public enum DaySituation: String, Sendable {
    case quiet, busy, full, lowStock, strong, steady

    static let strongShare = 1.1
    static let quietShare = 0.9

    public static func of(_ o: DayOutlook) -> DaySituation {
        if let room = o.room, room < 1 { return .full }
        if let shelf = o.shelf, shelf < o.arrivals * 0.9 { return .lowStock }
        if o.goods && o.shelf == nil && o.stockFactor < 0.85 { return .lowStock }
        if let room = o.room, o.arrivals + o.carried > room * 1.05 { return .busy }
        if o.typical > 0 { return o.arrivals > o.typical * strongShare ? .strong : o.arrivals < o.typical * quietShare ? .quiet : .steady }
        if let room = o.room, o.arrivals + o.carried < room * 0.8 { return .quiet }
        return .steady
    }

    public var leads: [DayMove] {
        switch self {
        case .full: return [.openLate, .extraShift, .priceRise]
        case .busy: return [.extraShift, .openLate, .priceRise]
        case .lowStock: return [.extraStock, .priceRise]
        case .strong: return [.priceRise, .extraStock, .extraShift, .openLate]
        case .quiet: return [.flyers, .priceCut]
        case .steady: return [.flyers, .priceRise, .extraStock, .priceCut, .extraShift]
        }
    }
}

public enum DayMoves {
    public static let action = "dmove"
    static let managerActivity = 0.6
    static let kind = "dmove"

    public struct Pending: Equatable, Sendable {
        public var companyID: Int
        public var move: DayMove?
        public var by: String
        public var press: Bool
        public var options: [DayMove] = []
    }

    static func people(_ s: GameState, _ co: Company) -> String {
        co.managerID.flatMap { s.people[$0]?.name } ?? "Your manager"
    }

    static func ownerRun(_ s: GameState, _ co: Company, data: GameData) -> Bool { Delegation.topRank(s, co, data: data) == .owner }

    static func ownerDecides(_ s: GameState, _ co: Company, data: GameData) -> Bool {
        ownerRun(s, co, data: data) || (co.managerID != nil && ManagerModel.authority(of: co) == .asksFirst)
    }

    static func eligible(_ s: GameState, data: GameData) -> [(company: Company, trade: Trade, outlook: DayOutlook)] {
        var out: [(company: Company, trade: Trade, outlook: DayOutlook)] = []
        for co in s.companies where co.status == .open {
            guard let bd = data.catalog[co.type], let o = DailyTrade.outlook(s, co, bd, data: data, fromToday: false) else { continue }
            out.append((co, bd, o))
        }
        return out
    }

    static func forecast(_ mods: DayMods, cost: Double, _ o: DayOutlook) -> (units: Double, net: Double) {
        let shelfOn: Bool = o.shelf != nil
        let base: Double = o.arrivals * (shelfOn ? 1 : o.stockFactor)
        var extra: Double = o.arrivals * mods.arrivals
        if mods.arrivals > 0 && o.arrivals > 0 { extra = max(extra, mods.minArrivals) }
        if mods.fillStock && !shelfOn { extra += o.arrivals * (1 - o.stockFactor) }
        let arrivals: Double = max(0, base + extra)
        let limit: Double = min(o.room(factor: mods.roomFactor) ?? .infinity, o.shelf.map { $0 + mods.shelfAdd } ?? .infinity)
        let units: Double = expectedServed(arrivals: arrivals, carried: o.carried, limit: limit)
        return (units, units * (o.price * mods.priceFactor - o.unitCost) - cost)
    }

    static func expectedServed(arrivals mu: Double, carried: Double, limit: Double) -> Double {
        let free: Double = limit - carried
        let sd: Double = (mu + 0.01 * mu * mu).squareRoot()
        guard limit.isFinite, sd > 0, free > 0 else { return max(0, min(mu + carried, limit)) }
        let z: Double = (free - mu) / sd
        let turnedAway: Double = sd * exp(-z * z / 2) / (2 * Double.pi).squareRoot() + (mu - free) * 0.5 * erfc(z / 2.0.squareRoot())
        return max(0, min(limit, mu + carried - turnedAway))
    }

    static func expected(_ mods: DayMods, cost: Double, _ o: DayOutlook) -> Double { forecast(mods, cost: cost, o).net }

    public static func expectedGross(_ m: DayMove, _ o: DayOutlook) -> Double { expected(m.mods(o), cost: m.cost(o), o) }

    public static func value(_ m: DayMove, _ o: DayOutlook) -> Double { gain(m, o) + m.lastingValue(o) }

    public static func gain(_ m: DayMove, _ o: DayOutlook) -> Double { expectedGross(m, o) - expected(.none, cost: 0, o) }

    public static func ranked(_ o: DayOutlook) -> [DayMove] {
        DayMove.allCases.filter { (m: DayMove) -> Bool in m.offered(o) && (abs(gain(m, o)) > 1e-6 || abs(value(m, o)) > 1e-6) }.sorted { (a: DayMove, b: DayMove) -> Bool in
            let x: Double = value(a, o), y: Double = value(b, o)
            return x != y ? x > y : a.rawValue < b.rawValue
        }
    }

    public static func paying(_ o: DayOutlook) -> [DayMove] {
        ranked(o).filter { (m: DayMove) -> Bool in value(m, o) > 1e-6 }
    }

    static let quietShare = 0.025
    static let bandShare = 0.02

    public static func customers(_ n: Int, more: Bool) -> String {
        "\(n) " + (more ? "more" : "fewer") + (n == 1 ? " customer" : " customers")
    }

    static func share(_ change: Double) -> String {
        "\(Int(saturating: (abs(change) * 100).rounded())) in 100 " + (change > 0 ? "more" : "fewer") + " customers"
    }

    public static func customers(_ n: Int) -> String { n == 1 ? "1 customer" : "\(n) customers" }

    public static func usable(_ o: DayOutlook, cash: Double) -> [DayMove] {
        let floor: Double = -bandShare * max(1, o.expectedRevenue)
        return ranked(o).filter { (m: DayMove) -> Bool in max(value(m, o), gain(m, o)) > floor && m.cost(o) <= max(0, cash) }
    }

    public static func servesSomeone(_ o: DayOutlook) -> Bool {
        let due: Double = forecast(.none, cost: 0, o).units
        return (o.typical > 0 ? min(o.typical, due) : due) >= 1
    }

    static func moneyAtStake(_ m: DayMove, _ o: DayOutlook) -> Double { max(abs(gain(m, o)), abs(value(m, o)), m.cost(o)) }

    public static func worthAsking(_ o: DayOutlook, cash: Double = .infinity) -> Bool {
        guard servesSomeone(o) else { return false }
        let list: [DayMove] = usable(o, cash: cash)
        guard list.count >= 2, let best = list.first else { return false }
        guard list.contains(where: { (m: DayMove) -> Bool in moneyAtStake(m, o) >= o.minStake }) else { return false }
        return value(best, o) >= quietShare * max(1, o.expectedRevenue)
    }

    public static func pair(_ o: DayOutlook, cash: Double = .infinity, last: Set<DayMove> = []) -> [DayMove] {
        guard worthAsking(o, cash: cash) else { return [] }
        let list: [DayMove] = usable(o, cash: cash)
        let situation: DaySituation = DaySituation.of(o)
        let lead: [DayMove] = situation.leads.filter { list.contains($0) }
        let order: [DayMove] = lead + list.filter { !lead.contains($0) }
        var pairs: [[DayMove]] = []
        for i in order.indices { for j in order.indices where j > i && max(moneyAtStake(order[i], o), moneyAtStake(order[j], o)) >= o.minStake { pairs.append([order[i], order[j]]) } }
        let fresh: [[DayMove]] = pairs.filter { Set($0) != last }
        if situation == .steady {
            return fresh.min { (a: [DayMove], b: [DayMove]) -> Bool in Set(a).intersection(last).count < Set(b).intersection(last).count } ?? []
        }
        return fresh.first ?? []
    }

    static func lastPair(_ s: GameState) -> Set<DayMove> {
        Set(DayLoop.store(s)["pair"].array.compactMap { (v: JSONValue) -> DayMove? in DayMove(rawValue: v.string) })
    }

    public static func openCard(_ s: GameState) -> Message? {
        s.messages.first { (m: Message) -> Bool in m.status == "open" && m.actionID == action }
    }

    public static func openCard(_ s: inout GameState, data: GameData) {
        WorldWeek.openMarkets(&s, data: data)
        guard Gates.ladderOn(s), !s.isGameOver, openCard(s) == nil else { return }
        s.messages.removeAll { (m: Message) -> Bool in m.actionID == action }
        let today: Int = s.week * 7 + s.day
        let last: Int? = s.rest[cadenceKey]?.int
        if let last, today - last < minGap { return }
        for co in s.companies where co.status == .open && ItemTradeGroups.food.contains(co.type) {
            FoodRecipes.apply(&s, companyID: co.id, data: data)
        }
        let mine = eligible(s, data: data).filter { (e: (company: Company, trade: Trade, outlook: DayOutlook)) -> Bool in
            ownerDecides(s, e.company, data: data) && worthAsking(e.outlook, cash: s.cash)
        }
        guard !mine.isEmpty else { return }
        let pick = mine[today % mine.count]
        let co: Company = pick.company
        let managed: Bool = !ownerRun(s, co, data: data)
        let o: DayOutlook = pick.outlook
        let situation: DaySituation = DaySituation.of(o)
        var h = HashedRandom("\(s.seed):dmove:\(s.week):\(s.day)")
        let cur: Currency = World(state: s, data: data).currency(co)
        let chosen: [DayMove] = pair(o, cash: s.cash, last: lastPair(s))
        guard chosen.count == 2 else { return }
        let moves: [DayMove] = h.shuffle(chosen)
        let expected: String = customers(Int(saturating: o.arrivals.rounded()))
        var title: String
        var body: String
        let name: String = co.name
        switch situation {
        case .quiet:
            title = h.pick(["Quiet day ahead at \(name)", "Slow start at \(name)", "Few customers due at \(name)"])
            body = "About \(expected) expected, room for \(Int(saturating: (o.room ?? 0).rounded()))."
        case .busy:
            title = h.pick(["Busy day ahead at \(name)", "Crowds due at \(name)", "Full house coming at \(name)"])
            body = "About \(expected) expected, room for \(Int(saturating: (o.room ?? 0).rounded()))."
        case .full:
            title = h.pick(["No room today at \(name)", "Doors full at \(name)"])
            body = "About \(expected) expected, nobody can be served."
        case .lowStock:
            title = h.pick(["Shelves running low at \(name)", "Stock is thin at \(name)", "Not much left to sell at \(name)"])
            body = "About \(expected) expected, \(Int(saturating: (o.shelf ?? o.arrivals * o.stockFactor).rounded())) units ready."
        case .strong:
            title = h.pick(["Strong demand at \(name)", "A good trading day due at \(name)", "Lots of interest at \(name)"])
            body = "About \(expected) expected, more than on a usual day."
        case .steady:
            title = h.pick(["Steady day ahead at \(name)", "Normal trade expected at \(name)", "Calm day at \(name)"])
            body = "About \(expected) expected."
        }
        if o.daysAhead > 0 { body += " Plays out in \(o.daysAhead + 1) days." }
        let options: [JSONValue] = moves.map { (m: DayMove) -> JSONValue in .option(m.title, m.detail(o, cur)) }
        let data: JSONValue = .object(["kind": .string(kind), "co": .number(Double(co.id)), "sit": .string(situation.rawValue),
                                       "moves": .array(moves.map { (m: DayMove) -> JSONValue in .string(m.rawValue) })])
        s.postEvent(kind: "ask", from: co.name, title: title, body: body, companyID: co.id, tone: "n", status: "open", options: options,
                     action: action, data: data, expiresWeek: nil)
        s.rest[cadenceKey] = .number(Double(today))
        if managed { DayLoop.clearPending(&s, companyID: co.id, keepPress: true) }
        DayLoop.edit(&s) { (v: inout JSONValue) -> Void in v["pair"] = .array(chosen.map { (m: DayMove) -> JSONValue in .string(m.rawValue) }) }
    }

    static let cadenceKey = StateKey.dayMoveCadence
    static let minGap = 3

    public static func answer(_ s: inout GameState, message m: Message, option idx: Int) {
        let d: JSONValue = m.value("data")
        guard let id = d["moves"].array.indices.contains(idx) ? d["moves"].array[idx].string : nil, let move = DayMove(rawValue: id),
              let co = s.company(d["co"].int), co.status == .open else { return }
        DayLoop.setPending(&s, companyID: co.id) { (p: inout JSONValue) -> Void in
            p["mv"] = .string(move.rawValue)
            p["by"] = .string("")
            p["opts"] = .array(d["moves"].array)
        }
    }

    public static func queuedLine(_ m: Message, option idx: Int) -> String {
        let id: String = m.value("data")["moves"].array.indices.contains(idx) ? m.value("data")["moves"].array[idx].string : ""
        return (DayMove(rawValue: id)?.title ?? "Your move") + " is set. It plays out on Next day."
    }

    public static func assignManagers(_ s: inout GameState, data: GameData) {
        guard Gates.ladderOn(s), !s.isGameOver else { return }
        for e in eligible(s, data: data) where !ownerRun(s, e.company, data: data) {
            let co: Company = e.company
            var h = HashedRandom("\(s.seed):dmgr:\(s.week):\(s.day):\(co.id)")
            let moves: [DayMove] = paying(e.outlook)
            guard !moves.isEmpty else { continue }
            let skill: Double = co.managerID == nil ? 0.5 : min(0.95, max(0.2, ManagerModel.quality(co, e.trade, people: s.people)))
            guard h.next() < skill * managerActivity else { continue }
            let pick: DayMove = h.next() < skill ? moves[0] : moves[Int(h.next() * Double(moves.count)) % moves.count]
            let who: String = people(s, co)
            DayLoop.setPending(&s, companyID: co.id) { (p: inout JSONValue) -> Void in
                p["mv"] = .string(pick.rawValue)
                p["by"] = .string(who)
            }
        }
    }
}

extension HashedRandom {
    mutating func pick<T>(_ items: [T]) -> T { items[min(items.count - 1, Int(next() * Double(items.count)))] }

    mutating func shuffle<T>(_ items: [T]) -> [T] {
        var a: [T] = items
        var i: Int = a.count - 1
        while i > 0 {
            let j: Int = min(i, Int(next() * Double(i + 1)))
            a.swapAt(i, j)
            i -= 1
        }
        return a
    }
}
