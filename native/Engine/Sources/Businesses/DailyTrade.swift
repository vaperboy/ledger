import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum DailyTrade {
    static let shops: [Double] = [0.12, 0.12, 0.13, 0.14, 0.16, 0.19, 0.14]
    static let leisure: [Double] = [0.07, 0.08, 0.11, 0.13, 0.21, 0.25, 0.15]
    static let care: [Double] = [0.15, 0.16, 0.16, 0.17, 0.17, 0.14, 0.05]
    static let work: [Double] = [0.205, 0.205, 0.205, 0.205, 0.18, 0, 0]
    static let sixDays: [Double] = [0.18, 0.18, 0.18, 0.18, 0.17, 0.11, 0]
    static let flat: [Double] = Array(repeating: 1.0 / 7, count: 7)

    static let divisibleUnits: Set<String> = ["tonne", "litre", "barrel", "MWh", "m2-week", "member-week", "unit-week", "space-week", "kbbl"]
    static let tradingFamilies: Set<String> = ["svc", "retail", "venue", "logi", "prod"]
    static let roomTrades: Set<String> = ["hotel", "fun", "casino", "airline", "shipping"]
    static let servedFamilies: Set<String> = ["venue", "retail", "prod"]

    enum Kind { case rooms, service, goods }
    static func kind(_ bd: Trade) -> Kind {
        roomTrades.contains(bd.id) ? .rooms : (bd.family == "svc" || bd.family == "logi") ? .service : .goods
    }

    static func shape(_ bd: Trade) -> [Double] {
        switch bd.family {
        case "venue": return bd.ticket < 150 ? shops : leisure
        case "retail": return bd.hasTrait("ecom") ? flat : bd.ticket >= 100000 ? care : shops
        case "svc": return bd.id == "carclean" ? shops : bd.audience >= 0.6 ? work : care
        case "prod": return (bd.ticket < 100 && bd.audience < 0.5) ? shops : work
        case "logi": return bd.id == "taxi" ? leisure : bd.id == "courier" ? sixDays : bd.id == "airline" ? flat : work
        default: return flat
        }
    }

    static func keepShare(_ bd: Trade, _ sh: [Double]) -> Double {
        let t = bd.ticket
        var k: Double = t >= 20000 ? 0.99 : t >= 1500 ? 0.95 : t >= 400 ? 0.6 : 0
        if sh == work { k = max(k, 0.8) }
        return k
    }

    public static func tradesDaily(_ co: Company, _ bd: Trade) -> Bool {
        co.status == .open && tradingFamilies.contains(bd.family) && bd.id != "salmon" && bd.id != CarDealer.tradeID && bd.id != UsedCarDealer.tradeID
            && !FarmFactory.handles(bd.id)
            && !bd.hasTrait("sub") && !divisibleUnits.contains(bd.unit)
    }

    public static func servesWalkIns(_ bd: Trade) -> Bool {
        switch bd.family {
        case "venue": return true
        case "retail": return !bd.hasTrait("ecom")
        case "svc": return shape(bd) != work
        default: return false
        }
    }

    static func weekday(week: Int, day: Int) -> Int { GameCalendar.date(week: week, dayOffset: day).weekday }

    static func binomial(_ n: Double, _ p: Double, _ r: inout DeterministicRandom) -> Double {
        if n <= 0 || p <= 0 { return 0 }
        if p >= 1 { return n }
        if n > 40 { return clamp(jsRound(n * p + r.gauss() * (n * p * (1 - p)).squareRoot()), 0, n) }
        var k = 0.0
        for _ in 0..<max(0, Int(saturating: n)) where r.next() < p { k += 1 }
        return k
    }

    struct Log {
        var week: Int
        var days: [String: JSONValue] = [:]
        var units: Double = 0
        var revenue: Double = 0
        var paid: Double = 0
        var queue: Double = 0
        var carry: Double = 0
        var capacity: Double?
        var cumulativeRoom: Double?
        var lost: Double = 0
        var soldOutDays: Double = 0
        var tradingDays: Double = 7

        init(week: Int) { self.week = week }
        init(json j: JSONValue) {
            week = j["w"].int
            days = j["days"].object
            units = j["u"].double; revenue = j["r"].double; paid = j["paid"].double
            queue = j["q"].double; carry = j["ca"].double
            capacity = j["cap"].isNull ? nil : j["cap"].double
            cumulativeRoom = j["cr"].isNull ? nil : j["cr"].double
            lost = j["lost"].double; soldOutDays = j["so"].double
            tradingDays = j["wd"].isNull ? 7 : j["wd"].double
        }
        var json: JSONValue {
            var o: [String: JSONValue] = ["w": .number(Double(week)), "days": .object(days), "u": .number(units), "r": .number(revenue),
                                          "paid": .number(paid), "q": .number(queue), "ca": .number(carry), "wd": .number(tradingDays)]
            if let c = capacity { o["cap"] = .number(c) }
            if let c = cumulativeRoom { o["cr"] = .number(c) }
            if lost != 0 { o["lost"] = .number(lost) }
            if soldOutDays != 0 { o["so"] = .number(soldOutDays) }
            return .object(o)
        }
    }

    static func newLog(for co: Company, week: Int) -> Log {
        let o = co.value(CompanyKey.dayLog)
        var l = Log(week: week)
        l.queue = o["q"].double
        if !o["cap"].isNull {
            l.carry = clamp(o["cap"].double + o["ca"].double - o["u"].double, 0, max(1, o["cap"].double * 0.5))
        } else {
            l.carry = o["ca"].double
        }
        return l
    }

    struct Setup {
        var demand: DemandResult
        var capacity: CapacityResult
        var price: Double
        var unitCost: Double
        var vat: Double
        var stockFactor: Double
        var salesRoles: Set<String>
        var people: [Int: Person]
        var weather: [Double]
    }

    static func weekShares(_ bd: Trade, week: Int) -> [Double] {
        let sh = shape(bd)
        return (0..<7).map { sh[weekday(week: week, day: $0)] }
    }

    static func setup(_ s: GameState, _ co: Company, _ bd: Trade, data: GameData) -> Setup {
        let w = World(state: s, data: data)
        let dm = DemandModel.compute(co, bd, w)
        let cp = CapacityModel.compute(co, bd, w)
        var price = Pricing.ticket(co, bd, w)
        if bd.hasTrait("rateIdx") { price *= w.economy.freight }
        return Setup(demand: dm, capacity: cp, price: price, unitCost: price / Pricing.markup(co, bd, w) * bd.costOfSales * LocalGoods.costFactor(co, bd), vat: Vat.rate(co, bd, w),
                     stockFactor: DailyTrade.stockFactor(co, bd, demand: dm.customers, capacity: cp.capacity, w: w),
                     salesRoles: w.catalog.tables.salesRoles, people: s.people,
                     weather: Weather.dayMultipliers(for: co, trade: bd, week: s.week, seed: s.seed, shares: weekShares(bd, week: s.week), tables: data.balance.weather))
    }

    struct Run {
        var company: Company
        var staff: [StaffMember]
        var log: Log
        var result: (sold: Double, cash: Double, writeOff: Double, wanted: Double, room: Double, shelf: Double)
        var random: DeterministicRandom
        var figures: DayFigures
    }

    static func simulate(_ co0: Company, staff staff0: [StaffMember], _ bd: Trade, _ log0: Log, cycle: Int, day d: Int, setup u: Setup, mods: DayMods,
                         random r0: DeterministicRandom) -> Run {
        var co = co0
        var staff = staff0
        var log = log0
        var r = r0
        let result = tradeDay(&co, &staff, bd, &log, week: cycle, day: d, demand: u.demand.customers, capacity: u.capacity.capacity, price: u.price, vat: u.vat,
                              stockFactor: u.stockFactor, salesRoles: u.salesRoles, people: u.people, mods: mods, weather: u.weather[min(6, max(0, d))], random: &r)
        let sold: JSONValue = log.days[String(d)] ?? .null
        let units: Double = sold["u"].double
        let revenue: Double = sold["r"].double
        let figures = DayFigures(units: units, revenue: revenue, gross: revenue - units * u.unitCost, lost: max(0, log.lost - log0.lost))
        return Run(company: co, staff: staff, log: log, result: result, random: r, figures: figures)
    }

    @discardableResult
    public static func runDay(_ s: inout GameState, day d: Int, data: GameData, plans: [Int: DayPlan] = [:]) -> TradeDay {
        s.dayMode = true
        var day = TradeDay()
        for i in s.companies.indices {
            guard let bd = data.catalog[s.companies[i].type], tradesDaily(s.companies[i], bd) else { continue }
            ProductNeeds.enforce(&s, companyIndex: i, bd, data: data)
            let co0 = s.companies[i]
            let cycle = GameCalendar.cycle(companyID: co0.id, week: s.week, day: d)
            let log = (!co0.value(CompanyKey.dayLog)["w"].isNull && co0.value(CompanyKey.dayLog)["w"].int == cycle) ? Log(json: co0.value(CompanyKey.dayLog)) : newLog(for: co0, week: cycle)
            if log.days[String(d)] != nil { continue }
            let u = setup(s, co0, bd, data: data)
            let plan: DayPlan? = trades(bd, week: cycle, day: d) ? plans[co0.id] : nil
            let mods: DayMods = plan.map { $0.move.adding($0.visit) } ?? .none
            let staff0 = s.staff(of: co0)
            let run = simulate(co0, staff: staff0, bd, log, cycle: cycle, day: d, setup: u, mods: mods, random: s.random)
            if let plan {
                let base = simulate(co0, staff: staff0, bd, log, cycle: cycle, day: d, setup: u, mods: .none, random: s.random).figures
                let moved = simulate(co0, staff: staff0, bd, log, cycle: cycle, day: d, setup: u, mods: plan.move, random: s.random).figures
                var options: [String: DayFigures] = [:]
                for o in plan.options { options[o.id] = simulate(co0, staff: staff0, bd, log, cycle: cycle, day: d, setup: u, mods: o.mods, random: s.random).figures }
                day.reports[co0.id] = TradeDayReport(base: base, withMove: moved, actual: run.figures, options: options)
            }
            s.random = run.random
            day.figures[co0.id] = run.figures
            var facts = s.transient.dayFacts[co0.id] ?? GameState.DayCompanyFacts()
            facts.unserved = run.log.queue
            facts.leaving = (run.log.queue * (1 - keepShare(bd, shape(bd)))).rounded()
            facts.stockLost = run.figures.lost
            facts.trace = trace(co0, bd, setup: u, run: run, cycle: cycle, day: d, world: World(state: s, data: data))
            s.transient.dayFacts[co0.id] = facts
            var co = run.company
            co.set(CompanyKey.dayLog, run.log.json)
            s.companies[i] = co
            s[staffAt: i] = run.staff
            let result = run.result
            if result.cash != 0 { Payments.companyReceives(&s, companyID: co.id, amount: result.cash, category: nil, label: "Sales at the till"); MarketEvents.notePayment(&s, companyID: co.id, amount: result.cash, from: "Customers") }
            if result.writeOff > 0 { Payments.companyPays(&s, companyID: co.id, amount: result.writeOff, category: "loss", label: nil) }
            SalesItems.recordDay(&s, companyIndex: i, bd, units: run.figures.units, week: cycle, day: d, World(state: s, data: data))
        }
        return day
    }

    static func trace(_ co: Company, _ bd: Trade, setup u: Setup, run: Run, cycle: Int, day d: Int, world w: World) -> DayTrace {
        var t = DayTrace()
        t.factors = Dictionary(u.demand.parts.map { ($0.name, $0.value) }, uniquingKeysWith: { $0 * $1 })
        let effect = Weather.effect(for: co, trade: bd, week: w.week, seed: w.state.seed, tables: w.balance.weather)
        if effect.demand != 1 || effect.capacity != 1 {
            t.weather = Weather.draw(country: co.countryCode, week: w.week, seed: w.state.seed, tables: w.balance.weather).kind
        }
        t.weatherRoom = effect.capacity
        t.shape = shape(bd)[weekday(week: cycle, day: d)]
        t.price = u.price
        t.unitCost = u.unitCost
        t.sold = run.figures.units
        t.takenPrice = run.figures.units > 0 ? run.figures.revenue / run.figures.units : u.price
        t.wanted = run.result.wanted
        t.room = run.result.room.isFinite ? run.result.room : -1
        t.shelf = run.result.shelf.isFinite ? run.result.shelf : -1
        t.lost = run.figures.lost
        t.capacity = u.capacity.capacity
        return t
    }

    public static func trades(_ bd: Trade, week: Int, day: Int) -> Bool { shape(bd)[weekday(week: week, day: day)] > 0 }

    public static func soldOn(_ co: Company, week: Int, day: Int) -> JSONValue {
        let cycle = GameCalendar.cycle(companyID: co.id, week: week, day: day)
        for key in [CompanyKey.dayLog, CompanyKey.lastDayLog] {
            let log = co.value(key)
            if !log["w"].isNull, log["w"].int == cycle { return log["days"][String(day)] }
        }
        return .null
    }

    static func stockFactor(_ co: Company, _ bd: Trade, demand D: Double, capacity cap: Double, w: World) -> Double {
        GoodsFlow.availability(w.state, co, bd, w)
    }

    static func tradeDay(_ co: inout Company, _ staff: inout [StaffMember], _ bd: Trade, _ L: inout Log, week wk: Int, day d: Int, demand D: Double, capacity cap: Double,
                         price basePrice: Double, vat vr: Double, stockFactor: Double, salesRoles: Set<String>, people: [Int: Person],
                         mods: DayMods = .none, weather: Double = 1, random r: inout DeterministicRandom) -> (sold: Double, cash: Double, writeOff: Double, wanted: Double, room: Double, shelf: Double) {
        let wd = weekday(week: wk, day: d)
        let sh = shape(bd)
        let s = sh[wd]
        let keep = keepShare(bd, sh)
        let kind = DailyTrade.kind(bd)
        let writeOff = Shelf.deliver(&co, bd, weekday: wd, demand: D, ticket: basePrice, mgrQuality: ManagerModel.quality(co, bd, people: people), random: &r)
        let shelfOn = kind == .goods && !co.value(CompanyKey.shelf).isNull
        let price = basePrice * mods.priceFactor
        if shelfOn && mods.shelfAdd > 0 { co.set(CompanyKey.shelf, co.num(CompanyKey.shelf) + mods.shelfAdd) }
        let lam = max(0, D * s * weather * max(0, 1 + r.gauss() * 0.1) * stockFactor)
        L.queue = binomial(L.queue, keep, &r) + Double(r.poisson(lam))
        var extra: Double = D * s * weather * mods.arrivals
        if mods.arrivals > 0 && s > 0 && D > 0 { extra = max(extra, mods.minArrivals) }
        if mods.fillStock && !shelfOn { extra += D * s * (1 - stockFactor) }
        var share = DeterministicRandom(state: r.state &+ 0x2545F491)
        L.queue = SalesItems.rangeFactor(co, bd) > 0 ? max(0, L.queue + (extra + share.next()).rounded(.down)) : 0
        L.capacity = max(0, cap)
        var room: Double
        if L.capacity! <= 0 { room = 0 }
        else if kind == .goods && !servedFamilies.contains(bd.family) { room = .infinity }
        else {
            let wpu = co.lastWages / max(1, L.capacity!)
            let overtimeOK = kind == .service && wpu > 0 && price * (1 - bd.costOfSales) > 1.5 * wpu
            let stretch: Double = (overtimeOK ? 1.2 : kind == .goods ? 1.1 : 1) * mods.roomFactor
            let workingDays = Double(sh.filter { $0 > 0 }.count)
            L.tradingDays = workingDays == 0 ? 7 : workingDays
            L.cumulativeRoom = (L.cumulativeRoom ?? 0) + (s > 0 ? (L.capacity! * stretch + L.carry) / L.tradingDays : 0)
            room = max(0, (min(L.capacity! * stretch + L.carry - L.units, L.cumulativeRoom!) + 1e-9).rounded(.down))
        }
        var sold = max(0, min(L.queue, room))
        let wanted = L.queue
        var stocked = Double.infinity
        var emptyShelf = 0.0
        if shelfOn {
            let have = max(0, (co.num(CompanyKey.shelf) + 1e-9).rounded(.down))
            stocked = have
            if sold > have { emptyShelf = sold - have; L.lost += emptyShelf; L.soldOutDays += 1; sold = have }
            co.set(CompanyKey.shelf, max(0, co.num(CompanyKey.shelf) - sold))
        }
        L.queue -= sold
        if let cr = L.cumulativeRoom { L.cumulativeRoom = max(0, cr - sold) }
        let cash = jsRound(sold * price * (1 + vr) * (1 - CustomerMix.invoicedShare(bd)))
        var row: [String: JSONValue] = ["u": .number(sold), "r": .number(sold * price), "wd": .number(Double(wd))]
        if s > 0 && servesWalkIns(bd) {
            row["x"] = .number(max(0, L.queue - emptyShelf).rounded())
            if emptyShelf > 0 { row["so"] = .number(emptyShelf.rounded()) }
        }
        L.days[String(d)] = .object(row)
        L.units += sold
        L.revenue += sold * price
        L.paid += cash
        attributeSales(&co, &staff, bd, units: sold, price: price, week: wk, salesRoles: salesRoles, people: people, random: &r)
        return (sold, cash, writeOff, wanted, room, stocked)
    }

    static func attributeSales(_ co: inout Company, _ staff: inout [StaffMember], _ bd: Trade, units n: Double, price: Double, week wk: Int, salesRoles: Set<String>,
                               people: [Int: Person], random r: inout DeterministicRandom) {
        if n <= 0 { return }
        var weights: [(index: Int?, weight: Double)] = []
        for (i, m) in staff.enumerated() where PayPlans.sells(m, salesRoles: salesRoles) {
            weights.append((i, StaffModel.skill(m, person: people[m.id], salesRoles: salesRoles) + 10))
        }
        let sellsHere = !weights.isEmpty || bd.standardStaff.contains { salesRoles.contains($0.role) }
        if !sellsHere { return }
        if co.managerID == nil && co.ownerHours > 0 { weights.append((nil, min(1, co.ownerHours / 40) * (co.num("oskill", 40) + 10))) }
        if weights.isEmpty { return }
        let W = weights.reduce(0) { $0 + $1.weight }
        var got = Array(repeating: 0.0, count: weights.count)
        if n <= 200 {
            for _ in 0..<max(0, Int(saturating: n)) {
                var x = r.next() * W
                var j = 0
                while j < weights.count - 1 {
                    x -= weights[j].weight
                    if x > 0 { j += 1 } else { break }
                }
                got[j] += 1
            }
        } else {
            var left = n
            for j in weights.indices { got[j] = (n * weights[j].weight / W).rounded(.down); left -= got[j] }
            var j = 0
            while left > 0 { got[j] += 1; j = (j + 1) % weights.count; left -= 1 }
        }
        for (j, w) in weights.enumerated() where got[j] > 0 {
            if let idx = w.index {
                var m = staff[idx]
                var ws = m.value("ws")
                if ws.isNull || ws["w"].int != wk { ws = .object(["w": .number(Double(wk)), "u": 0, "r": 0]) }
                ws["u"] = .number(ws["u"].double + got[j])
                ws["r"] = .number(ws["r"].double + got[j] * price)
                m.set("ws", ws)
                staff[idx] = m
            } else {
                var ows = co.value(CompanyKey.ownerWeekSales)
                if ows.isNull || ows["w"].int != wk { ows = .object(["w": .number(Double(wk)), "u": 0, "r": 0]) }
                ows["u"] = .number(ows["u"].double + got[j])
                ows["r"] = .number(ows["r"].double + got[j] * price)
                co.set(CompanyKey.ownerWeekSales, ows)
            }
        }
    }

    public struct WeekClose {
        public var units: Double
        public var averagePrice: Double
        public var cashAlreadyTaken: Double
    }

    static func closeWeek(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, demand D: Double, capacity cap: Double, price: Double, data: GameData) -> WeekClose {
        var co = s.companies[i]
        let wk = s.week - 1
        let cycle = GameCalendar.cycle(companyID: co.id, week: s.week, day: s.day) - 1
        var L: Log
        if !co.value(CompanyKey.dayLog)["w"].isNull && co.value(CompanyKey.dayLog)["w"].int == cycle { L = Log(json: co.value(CompanyKey.dayLog)) }
        else {
            L = newLog(for: co, week: cycle)
            if !s.dayMode {
                let w = World(state: s, data: data)
                let sf = stockFactor(co, bd, demand: D, capacity: cap, w: w)
                let vat = Vat.rate(co, bd, w)
                let salesRoles = w.catalog.tables.salesRoles
                let people = s.people
                var roster = s.staff(of: co)
                defer { s[staffAt: i] = roster }
                for d in 0..<7 {
                    let r = tradeDay(&co, &roster, bd, &L, week: wk, day: d, demand: D, capacity: cap, price: price, vat: vat, stockFactor: sf,
                                     salesRoles: salesRoles, people: people, random: &s.random)
                    if r.cash != 0 { s.companies[i] = co; Payments.companyReceives(&s, companyID: co.id, amount: r.cash, category: nil, label: "Sales at the till"); MarketEvents.notePayment(&s, companyID: co.id, amount: r.cash, from: "Customers"); co = s.companies[i] }
                }
            }
        }
        let units = L.units
        let avgPrice = L.units > 0 ? L.revenue / L.units : price
        let paid = L.paid
        var overtime = 0.0
        var overtimePay = 0.0
        if cap > 0 && L.units > cap * 1.05 {
            overtime = jsRound(L.units - cap * 1.05)
            if kind(bd) == .service {
                let wpu = co.lastWages / cap
                if wpu > 0 { overtimePay = overtime * wpu * 1.5 }
            } else if L.units > cap * 1.2 {
                co.quality = max(0, co.quality - min(6, (L.units / cap - 1.2) * 12))
                var staff = s.staff(of: co)
                for k in staff.indices where s.random.next() < 0.02 * (L.units / cap - 1.2) * 5 { staff[k].happyUntilWeek = 0 }
                s[staffAt: i] = staff
            }
        }
        co.set(CompanyKey.lastDayLog, .object(["w": .number(Double(cycle)), "days": .object(L.days), "u": .number(L.units), "ot": .number(overtime), "lost": .number(L.lost), "so": .number(L.soldOutDays)]))
        co.set(CompanyKey.dayLog, .object(["w": -1, "days": .object([:]), "u": .number(L.units), "r": 0, "paid": 0, "q": .number(L.queue), "ca": .number(L.carry), "cap": .number(L.capacity ?? cap)]))
        let salesRoles = data.catalog.tables.salesRoles
        var staff = s.staff(of: co)
        for k in staff.indices where PayPlans.sells(staff[k], salesRoles: salesRoles) {
            let ws = staff[k].value("ws")
            let mine = (!ws.isNull && ws["w"].int == cycle) ? ws : .object(["u": 0, "r": 0])
            staff[k].set("lw", .object(["w": .number(Double(s.week)), "u": .number(mine["u"].double), "r": .number(mine["r"].double)]))
            staff[k].raw["ws"] = .null
        }
        s[staffAt: i] = staff
        co.raw[CompanyKey.ownerWeekSales] = .null
        s.companies[i] = co
        if overtimePay > 0 { Payments.companyPays(&s, companyID: co.id, amount: overtimePay, category: "wages") }
        return WeekClose(units: units, averagePrice: avgPrice, cashAlreadyTaken: paid)
    }
}
