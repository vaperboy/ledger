import Foundation
import GameCore
import Countries
import Finance
import Businesses

public struct DayEffect: Equatable, Sendable {
    public var companyID: Int
    public var company: String
    public var move: String
    public var by: String
    public var customers: Int
    public var money: Double
    public var soldOutAvoided: Bool
    public var line: String

    public init(companyID: Int, company: String, move: String, by: String, customers: Int, money: Double, soldOutAvoided: Bool, line: String) {
        self.companyID = companyID
        self.company = company
        self.move = move
        self.by = by
        self.customers = customers
        self.money = money
        self.soldOutAvoided = soldOutAvoided
        self.line = line
    }

    public var good: Bool { soldOutAvoided || money >= 1 || (money > -1 && customers >= 0) }
}

public struct DayLoopResult: Equatable, Sendable {
    public var week: Int
    public var day: Int
    public var played: Bool
    public var customers: Int
    public var revenue: Double
    public var profit: Double
    public var effects: [DayEffect]
    public var quality: Double
    public var xp: Int
    public var drops: [DayDrop]

    public var offer: DayOffer? {
        for d in drops { if case .offer(let o) = d { return o } }
        return nil
    }

    public var visit: DayVisit? {
        for d in drops { if case .customer(let v) = d { return v } }
        return nil
    }
}

public struct DayClaim: Equatable, Sendable {
    public var boxes: [BoxKind]
    public var gold: Int

    public var isEmpty: Bool { boxes.isEmpty && gold == 0 }
}

public enum DayLoop {
    public static let dayXP = 20
    static let key = StateKey.dayLoop

    struct Applied {
        var move: DayMove?
        var by: String
        var cost: Double
        var outlook: DayOutlook
        var optionCosts: [String: Double]
    }

    static func store(_ s: GameState) -> JSONValue { s.rest[key] ?? .object([:]) }

    static func edit(_ s: inout GameState, _ body: (inout JSONValue) -> Void) {
        var v: JSONValue = store(s)
        body(&v)
        s.rest[key] = v
    }

    public static func pending(_ s: GameState) -> [Int: DayMoves.Pending] {
        var out: [Int: DayMoves.Pending] = [:]
        for (k, v) in store(s)["pend"].object {
            guard let id = Int(k) else { continue }
            out[id] = DayMoves.Pending(companyID: id, move: DayMove(rawValue: v["mv"].string), by: v["by"].string, press: v["press"].bool,
                                       options: v["opts"].array.compactMap { (x: JSONValue) -> DayMove? in DayMove(rawValue: x.string) })
        }
        return out
    }

    static func setPending(_ s: inout GameState, companyID: Int, _ change: (inout JSONValue) -> Void) {
        edit(&s) { (v: inout JSONValue) -> Void in
            var all: [String: JSONValue] = v["pend"].object
            var one: JSONValue = all[String(companyID)] ?? .object([:])
            change(&one)
            all[String(companyID)] = one
            v["pend"] = .object(all)
        }
    }

    static func clearPending(_ s: inout GameState, companyID: Int, keepPress: Bool = false) {
        edit(&s) { (v: inout JSONValue) -> Void in
            var all: [String: JSONValue] = v["pend"].object
            let press: Bool = keepPress && all[String(companyID)]?["press"].bool == true
            all[String(companyID)] = press ? .object(["press": .bool(true)]) : nil
            v["pend"] = .object(all)
        }
    }

    public static func quality(skill: Double, fill: Double) -> Double {
        DayDrops.clamped(0.7 * DayDrops.clamped(skill) + 0.3 * DayDrops.clamped(fill))
    }

    static func line(move: String, by: String, customers: Int, money: Double, soldOutAvoided: Bool, currency cur: Currency) -> String {
        var parts: [String] = []
        if soldOutAvoided { parts.append("no sell-out") }
        else if customers != 0 { parts.append((customers > 0 ? "+" : "−") + DayMoves.customers(abs(customers))) }
        if abs(money) >= 1 { parts.append(cur.change(money)) }
        if parts.isEmpty { parts.append("no change") }
        let head: String = by.isEmpty ? move : by + " ran " + move.lowercased()
        return head + ": " + parts.joined(separator: ", ")
    }

    static func play(_ s: inout GameState, day d: Int, data: GameData, context: FinanceContext) -> [Int: Double] {
        DayOffers.expire(&s)
        let pend: [Int: DayMoves.Pending] = pending(s)
        var plans: [Int: DayPlan] = [:]
        var applied: [Int: Applied] = [:]
        var press: Set<Int> = []
        var trade: [Int: Trade] = [:]
        for co in s.companies where co.status == .open {
            guard let bd = data.catalog[co.type], let p = pend[co.id] ?? (Gates.ladderOn(s) ? DayMoves.Pending(companyID: co.id, move: nil, by: "", press: false) : nil), let o = DailyTrade.outlook(s, co, bd, data: data, fromToday: true), o.daysAhead == 0 else { continue }
            trade[co.id] = bd
            var move: DayMods = .none
            var options: [DayOptionMods] = []
            var costs: [String: Double] = [:]
            var cost = 0.0
            if let m = p.move {
                let offered: [DayMove] = p.options.isEmpty ? Array(DayMoves.ranked(o).prefix(2)) : p.options
                let list: [DayMove] = Array(Set(offered + [m])).sorted { (a: DayMove, b: DayMove) -> Bool in a.rawValue < b.rawValue }
                for x in list {
                    options.append(DayOptionMods(id: x.rawValue, mods: x.mods(o)))
                    costs[x.rawValue] = x.cost(o)
                }
                move = m.mods(o)
                cost = m.cost(o)
            }
            if p.press { press.insert(co.id) }
            plans[co.id] = DayPlan(move: move, visit: p.press ? DayVisitKind.press.mods : .none, options: options)
            applied[co.id] = Applied(move: p.move, by: p.by, cost: cost, outlook: o, optionCosts: costs)
        }
        var rng = HashedRandom("\(s.seed):dvisit:\(s.week):\(s.day)")
        var visits: [Int: DayVisitKind] = [:]
        for id in press { visits[id] = .press }
        let walkIns: [Int] = plans.keys.filter { (id: Int) -> Bool in !press.contains(id) }.sorted()
        if !walkIns.isEmpty, let kind = DayDrops.rollVisit(&rng) {
            let id: Int = walkIns[Int(rng.next() * Double(walkIns.count)) % walkIns.count]
            visits[id] = kind
            plans[id]?.visit = kind.mods
        }
        for (id, a) in applied where a.cost > 0 {
            if let m = a.move { Payments.companyPays(&s, companyID: id, amount: a.cost, category: m.costCategory, label: m.title) }
        }
        let td: TradeDay = DailyTrade.runDay(&s, day: d, data: data, plans: plans)
        for (id, a) in applied {
            clearPending(&s, companyID: id)
            if let m = a.move, let i = s.companyIndex(id) { m.leave(&s.companies[i]) }
        }
        var effects: [DayEffect] = []
        var qualities: [Double] = []
        var customerDrop: DayVisit?
        for id in applied.keys.sorted() {
            guard let a = applied[id], let report = td.reports[id], let co = s.company(id) else { continue }
            let cur: Currency = World(state: s, data: data).currency(co)
            if let m = a.move {
                let delta: Int = Int(saturating: (report.withMove.units - report.base.units).rounded())
                let money: Double = jsRound(report.withMove.gross - report.base.gross - a.cost)
                let saved: Bool = m == .extraStock && report.base.lost >= 1 && report.withMove.lost < 1
                effects.append(DayEffect(companyID: id, company: co.name, move: m.title, by: a.by, customers: delta, money: money, soldOutAvoided: saved,
                                         line: line(move: m.title, by: a.by, customers: delta, money: money, soldOutAvoided: saved, currency: cur)))
                var nets: [Double] = []
                for (oid, f) in report.options { nets.append(f.gross - (a.optionCosts[oid] ?? 0)) }
                let chosen: Double = report.withMove.gross - a.cost
                let low: Double = nets.min() ?? chosen
                let high: Double = nets.max() ?? chosen
                let skill: Double = high - low > 1e-9 ? (chosen - low) / (high - low) : 0.5
                let fill: Double = min(1, report.actual.revenue / max(1, a.outlook.expectedRevenue))
                qualities.append(quality(skill: skill, fill: fill))
            }
            if let kind = visits[id] {
                let delta: Int = Int(saturating: (report.actual.units - report.withMove.units).rounded())
                let money: Double = jsRound(report.actual.gross - report.withMove.gross)
                let text: String = line(move: kind.title, by: "", customers: delta, money: money, soldOutAvoided: false, currency: cur)
                let v = DayVisit(kind: kind, companyID: id, company: co.name, customers: delta, money: money, line: text)
                if customerDrop == nil || kind != .press { customerDrop = v }
            }
        }
        let customers: Int = Int(saturating: td.figures.values.reduce(0) { (a: Double, f: DayFigures) -> Double in a + f.units }.rounded())
        let revenue: Double = td.figures.values.reduce(0) { (a: Double, f: DayFigures) -> Double in a + f.revenue }
        let played: Bool = applied.values.contains { (a: Applied) -> Bool in a.move != nil }
        let q: Double = qualities.isEmpty ? 0.5 : qualities.reduce(0, +) / Double(qualities.count)
        var result = DayLoopResult(week: s.week, day: s.day, played: played, customers: customers, revenue: revenue, profit: 0, effects: effects, quality: q, xp: 0, drops: [])
        if played || customers > 0 {
            result.xp = dayXP
            Rewards.grant(&s, source: .day, key: "\(s.week)|\(s.day)", xp: dayXP, play: true)
            if let v = customerDrop { result.drops.append(.customer(v)) }
            var drops = HashedRandom("\(s.seed):ddrop:\(s.week):\(s.day)")
            var kind: DayDropKind = DayDrops.rollKind(quality: q, &drops)
            if kind == .offer && offer(s) != nil { kind = .nothing }
            if (kind == .gold || kind == .box) && !DayDrops.rewardsPaid(s) { kind = .nothing }
            switch kind {
            case .nothing: break
            case .box:
                let box: BoxKind = DayDrops.rollBox(quality: q, &drops)
                result.drops.append(.box(box))
                edit(&s) { (v: inout JSONValue) -> Void in
                    var boxes: [String: JSONValue] = v["claim"]["box"].object
                    boxes[box.rawValue] = .number(Double((boxes[box.rawValue]?.int ?? 0) + 1))
                    var claim: JSONValue = v["claim"].isNull ? .object([:]) : v["claim"]
                    claim["box"] = .object(boxes)
                    v["claim"] = claim
                }
            case .gold:
                let g = DayDrops.rollGold(&drops)
                result.drops.append(.gold(g.amount, jackpot: g.jackpot))
                edit(&s) { (v: inout JSONValue) -> Void in
                    var claim: JSONValue = v["claim"].isNull ? .object([:]) : v["claim"]
                    claim["gold"] = .number(Double(claim["gold"].int + g.amount))
                    v["claim"] = claim
                }
            case .offer:
                if LaterFeatures.offers(.inventedDayOffers), let o = DayOffers.make(&s, data: data, figures: td.figures, random: &drops) {
                    result.drops.append(.offer(o))
                    edit(&s) { (v: inout JSONValue) -> Void in v["offer"] = DayOffers.json(o) }
                }
            }
        }
        save(&s, result)
        return td.figures.mapValues { (f: DayFigures) -> Double in f.gross }
    }

    static func settle(_ s: inout GameState, profit: Double) {
        edit(&s) { (v: inout JSONValue) -> Void in
            guard !v["res"].isNull else { return }
            var r: JSONValue = v["res"]
            r["pf"] = .number(profit)
            v["res"] = r
        }
    }

    static func save(_ s: inout GameState, _ r: DayLoopResult) {
        edit(&s) { (v: inout JSONValue) -> Void in
            v["res"] = json(r)
            v["n"] = .number(Double(v["n"].int + (r.played ? 1 : 0)))
        }
    }

    public static func daysPlayed(_ s: GameState) -> Int { store(s)["n"].int }

    public static func result(_ s: GameState) -> DayLoopResult? {
        let v: JSONValue = store(s)["res"]
        guard !v.isNull else { return nil }
        return DayLoopResult(week: v["w"].int, day: v["d"].int, played: v["p"].bool, customers: v["c"].int, revenue: v["r"].double, profit: v["pf"].double,
                         effects: v["fx"].array.map { (e: JSONValue) -> DayEffect in
                             DayEffect(companyID: e["co"].int, company: e["cn"].string, move: e["m"].string, by: e["by"].string, customers: e["c"].int,
                                       money: e["$"].double, soldOutAvoided: e["so"].bool, line: e["l"].string)
                         },
                         quality: v["q"].double, xp: v["xp"].int, drops: v["dr"].array.compactMap { (d: JSONValue) -> DayDrop? in drop(d) })
    }

    static func json(_ r: DayLoopResult) -> JSONValue {
        .object(["w": .number(Double(r.week)), "d": .number(Double(r.day)), "p": .bool(r.played), "c": .number(Double(r.customers)), "r": .number(r.revenue), "pf": .number(r.profit),
                 "q": .number(r.quality), "xp": .number(Double(r.xp)),
                 "fx": .array(r.effects.map { (e: DayEffect) -> JSONValue in
                     .object(["co": .number(Double(e.companyID)), "cn": .string(e.company), "m": .string(e.move), "by": .string(e.by), "c": .number(Double(e.customers)),
                              "$": .number(e.money), "so": .bool(e.soldOutAvoided), "l": .string(e.line)])
                 }),
                 "dr": .array(r.drops.map { (d: DayDrop) -> JSONValue in json(d) })])
    }

    static func json(_ d: DayDrop) -> JSONValue {
        switch d {
        case .box(let b): return .object(["k": "box", "b": .string(b.rawValue)])
        case .gold(let n, let j): return .object(["k": "gold", "g": .number(Double(n)), "j": .bool(j)])
        case .customer(let v):
            return .object(["k": "cust", "vk": .string(v.kind.rawValue), "co": .number(Double(v.companyID)), "cn": .string(v.company), "c": .number(Double(v.customers)),
                            "$": .number(v.money), "l": .string(v.line)])
        case .offer(let o): return .object(["k": "offer", "o": DayOffers.json(o)])
        }
    }

    static func drop(_ v: JSONValue) -> DayDrop? {
        switch v["k"].string {
        case "box": return BoxKind(rawValue: v["b"].string).map { (b: BoxKind) -> DayDrop in .box(b) }
        case "gold": return .gold(v["g"].int, jackpot: v["j"].bool)
        case "cust":
            guard let kind = DayVisitKind(rawValue: v["vk"].string) else { return nil }
            return .customer(DayVisit(kind: kind, companyID: v["co"].int, company: v["cn"].string, customers: v["c"].int, money: v["$"].double, line: v["l"].string))
        case "offer": return DayOffers.parse(v["o"]).map { (o: DayOffer) -> DayDrop in .offer(o) }
        default: return nil
        }
    }

    public static func offer(_ s: GameState) -> DayOffer? {
        let v: JSONValue = store(s)["offer"]
        return v.isNull ? nil : DayOffers.parse(v)
    }

    static func claim(_ s: inout GameState) -> DayClaim {
        let v: JSONValue = store(s)["claim"]
        var boxes: [BoxKind] = []
        for kind in BoxKind.allCases { boxes += Array(repeating: kind, count: max(0, v["box"][kind.rawValue].int)) }
        let out = DayClaim(boxes: boxes, gold: max(0, v["gold"].int))
        edit(&s) { (x: inout JSONValue) -> Void in x["claim"] = .null }
        return out
    }
}

public enum DayOffers {
    static func json(_ o: DayOffer) -> JSONValue {
        .object(["k": .string(o.kind.rawValue), "co": .number(Double(o.companyID)), "t": .string(o.title), "d": .string(o.detail), "r": .number(o.revenue),
                 "c": .number(o.cost), "f": .number(o.fee), "sv": .number(o.saving),
                 "it": .string(o.itemID), "pn": .string(o.product), "qn": .number(Double(o.quantity)), "up": .number(o.unitPrice), "u": .number(Double(o.until))])
    }

    static func parse(_ v: JSONValue) -> DayOffer? {
        guard let kind = DayOffer.Kind(rawValue: v["k"].string) else { return nil }
        return DayOffer(kind: kind, companyID: v["co"].int, title: v["t"].string, detail: v["d"].string, revenue: v["r"].double, cost: v["c"].double,
                        fee: v["f"].double, saving: v["sv"].double, itemID: v["it"].string, product: v["pn"].string, quantity: v["qn"].int, unitPrice: v["up"].double, until: v["u"].int)
    }

    static func rented(_ s: GameState, _ co: Company) -> Bool {
        let prem: BusinessPremises = s.premises(of: co)
        return prem.isRented && prem.monthlyRent > 0
    }

    static let openDays = 7

    static func today(_ s: GameState) -> Int { s.week * 7 + s.day }

    static func leaseRunning(_ s: GameState, _ co: Company) -> Bool {
        let held: JSONValue = co.value(CompanyKey.flags)["rent27"]
        return !held.isNull && held["until"].int > s.week && held["m"].double < 1
    }

    static func stillStands(_ s: GameState, _ o: DayOffer) -> Bool {
        guard let co = s.company(o.companyID), co.status == .open else { return false }
        switch o.kind {
        case .bulkOrder: return true
        case .cheapLease: return rented(s, co) && !leaseRunning(s, co)
        case .pressStory: return DayLoop.pending(s)[co.id]?.press != true
        }
    }

    static func expire(_ s: inout GameState) {
        guard let o = DayLoop.offer(s), o.until > 0, today(s) > o.until || !stillStands(s, o) else { return }
        skip(&s)
        s.note("\(o.title) ran out. Nothing was paid.", tone: "n", companyID: o.companyID)
    }

    static func make(_ s: inout GameState, data: GameData, figures: [Int: DayFigures], random r: inout HashedRandom) -> DayOffer? {
        let ids: [Int] = figures.keys.sorted()
        guard !ids.isEmpty else { return nil }
        let id: Int = ids[Int(r.next() * Double(ids.count)) % ids.count]
        guard let co = s.company(id), let bd = data.catalog[co.type] else { return nil }
        let cur: Currency = World(state: s, data: data).currency(co)
        let stake: Double = cur.scaledPrice(DailyTrade.smallestStake)
        let dayRevenue: Double = max(figures[id]?.revenue ?? 0, co.lastWeekRevenue / 7)
        let leaseOpen: Bool = rented(s, co) && !leaseRunning(s, co)
        let roll: Double = r.next() * (leaseOpen ? 100 : 70)
        let kind: DayOffer.Kind
        if roll < 45 { kind = .bulkOrder } else if roll < 70 { kind = .pressStory } else { kind = .cheapLease }
        var made: DayOffer?
        switch kind {
        case .bulkOrder:
            made = bulkOrder(s, data: data, company: co, dayRevenue: dayRevenue, random: &r)
        case .pressStory:
            made = pressStory(s, data: data, company: co, trade: bd, dayRevenue: dayRevenue)
        case .cheapLease:
            let weekly: Double = s.totalWeeklyRent(of: co)
            let fee: Double = max(1, jsRound(weekly))
            let saving: Double = jsRound(weekly * (1 - s.directorRentCut) * leaseCut * Double(leaseWeeks))
            let keep: String = cur.amount(GameEngine.roughly(max(0, saving - fee) / cur.rate) * cur.rate)
            made = DayOffer(kind: kind, companyID: id, title: "Cheaper rent at \(co.name)", detail: "\(co.name) pays \(cur.amount(fee)) now. Rent is a quarter lower for half a year. You keep about \(keep).",
                            revenue: 0, cost: 0, fee: fee, saving: saving)
        }
        guard var offer = made, offer.kind == .pressStory ? offer.fee >= stake : offer.gain >= stake else { return nil }
        offer.until = today(s) + openDays - 1
        return offer
    }

    static func pressStory(_ s: GameState, data: GameData, company co: Company, trade bd: Trade, dayRevenue: Double) -> DayOffer? {
        guard DayLoop.pending(s)[co.id]?.press != true, let o = DailyTrade.outlook(s, co, bd, data: data, fromToday: false), DayMoves.servesSomeone(o) else { return nil }
        let cur: Currency = World(state: s, data: data).currency(co)
        let fee: Double = max(1, jsRound(dayRevenue * 0.15))
        let with = DayMoves.forecast(DayVisitKind.press.mods, cost: 0, o)
        let idle = DayMoves.forecast(.none, cost: 0, o)
        let more: Int = Int(saturating: (with.units - idle.units).rounded())
        let worth: Double = jsRound(with.net - idle.net)
        guard more >= 1, worth > fee else { return nil }
        let detail: String = "A reporter wants a story. Pay \(cur.amount(fee)). About \(DayMoves.customers(more, more: true)) on the next trading day, "
            + "about \(cur.change(worth - fee)) after the fee. A quiet day brings less."
        return DayOffer(kind: .pressStory, companyID: co.id, title: "Press story at \(co.name)", detail: detail, revenue: 0, cost: 0, fee: fee, saving: 0)
    }

    static let bulkDays = 2.5

    static func bulkOrder(_ s: GameState, data: GameData, company co: Company, dayRevenue: Double, random r: inout HashedRandom) -> DayOffer? {
        let cur: Currency = World(state: s, data: data).currency(co)
        let listed: [SalesItem] = SalesItems.listed(s, companyID: co.id, data: data).filter { (it: SalesItem) -> Bool in it.price > 0 }
        guard dayRevenue > 0, !listed.isEmpty else { return nil }
        let it: SalesItem = listed[Int(r.next() * Double(listed.count)) % listed.count]
        let unitPrice: Double = max(1, jsRound(it.price * (1 - it.discountPercent / 100) / cur.rate)) * cur.rate
        guard let live = ItemModels.liveProfit(s, companyID: co.id, itemID: it.id, price: unitPrice, data: data) else { return nil }
        let unitCost: Double = jsRound(live.cost / cur.rate) * cur.rate
        let quantity: Int = max(2, Int(saturating: (dayRevenue * bulkDays / unitPrice).rounded()))
        let revenue: Double = Double(quantity) * unitPrice
        let cost: Double = Double(quantity) * unitCost
        let detail: String = "A buyer wants \(quantity) × \(it.name) at \(cur.amount(unitPrice)) each, \(cur.amount(revenue)) in all. "
            + "They cost \(cur.amount(unitCost)) each to make. Take it for \(cur.change(revenue - cost)) after costs."
        return DayOffer(kind: .bulkOrder, companyID: co.id, title: "Bulk order at \(co.name)", detail: detail, revenue: revenue, cost: cost,
                        itemID: it.id, product: it.name, quantity: quantity, unitPrice: unitPrice)
    }

    public static let leaseCut = 0.25
    public static let leaseWeeks = 26

    static func take(_ s: inout GameState, data: GameData) -> String? {
        guard let o = DayLoop.offer(s) else { return nil }
        DayLoop.edit(&s) { (v: inout JSONValue) -> Void in v["offer"] = .null }
        guard let co = s.company(o.companyID), co.status == .open else { return nil }
        let cur: Currency = World(state: s, data: data).currency(co)
        guard stillStands(s, o) else { return "\(o.title) is no longer on the table. Nothing was paid." }
        switch o.kind {
        case .bulkOrder:
            guard SalesItems.listed(s, companyID: co.id, data: data).contains(where: { (it: SalesItem) -> Bool in it.id == o.itemID }) else {
                return o.product.isEmpty ? "The bulk order fell through" : "Bulk order fell through: \(o.product) is no longer on sale"
            }
            Payments.companyReceives(&s, companyID: co.id, amount: o.revenue, category: "rev", label: "Bulk order")
            Payments.companyPays(&s, companyID: co.id, amount: o.cost, category: "cogs", label: "Bulk order stock")
            return "Bulk order filled: " + cur.change(o.gain)
        case .cheapLease:
            Payments.companyPays(&s, companyID: co.id, amount: o.fee, category: "rent", label: "Fee for cheaper rent")
            if let i = s.companyIndex(co.id) {
                var flags: JSONValue = s.companies[i].value(CompanyKey.flags)
                flags["rent27"] = .object(["m": .number(1 - leaseCut), "until": .number(Double(s.week + leaseWeeks))])
                s.companies[i].set(CompanyKey.flags, flags)
            }
            return "Cheaper rent agreed: a quarter lower for half a year"
        case .pressStory:
            Payments.companyPays(&s, companyID: co.id, amount: o.fee, category: "mkt", label: "Press story")
            DayLoop.setPending(&s, companyID: co.id) { (p: inout JSONValue) -> Void in p["press"] = .bool(true) }
            return "Press story booked: more customers on the next trading day"
        }
    }

    static func skip(_ s: inout GameState) {
        DayLoop.edit(&s) { (v: inout JSONValue) -> Void in v["offer"] = .null }
    }
}

public extension GameEngine {
    var dayCard: Message? { DayMoves.openCard(state) }
    var pendingDecision: Message? { dayCard ?? popupDecisions.first }
    var dayResult: DayLoopResult? { DayLoop.result(state) }
    var dayOffer: DayOffer? { DayLoop.offer(state) }
    var daysPlayed: Int { DayLoop.daysPlayed(state) }
    var dayOfferDaysLeft: Int? { dayOffer.flatMap { (o: DayOffer) -> Int? in o.until > 0 ? max(1, o.until - DayOffers.today(state) + 1) : nil } }
    func offerCurrency(_ o: DayOffer) -> Currency { state.company(o.companyID).map { (co: Company) -> Currency in currency(for: co) } ?? homeCurrency }
    var dayOfferArrivedToday: Bool { dayOfferDaysLeft.map { (left: Int) -> Bool in left == DayOffers.openDays } ?? (dayOffer != nil) }

    @discardableResult
    mutating func answerDayOffer(take: Bool) -> String? {
        var line: String?
        let d: GameData = data
        update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
            if take { line = DayOffers.take(&s, data: d) } else { DayOffers.skip(&s) }
        }
        return line
    }

    mutating func setDropRewardsPaid(_ paid: Bool) {
        update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in DayDrops.setRewardsPaid(&s, paid) }
    }

    mutating func claimDayDrops() -> DayClaim {
        var out = DayClaim(boxes: [], gold: 0)
        update { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in out = DayLoop.claim(&s) }
        return out
    }
}

public extension GameEngine {
    mutating func ensureDayCard() {
        update { (s: inout GameState, d: GameData, _: FinanceContext) -> Void in DayMoves.openCard(&s, data: d) }
    }
}
