import Foundation
import GameCore
import Countries
import Finance

public enum Rivals {
    static let noPrice: Set<String> = ["rent", "fin", "energy", "club"]

    public struct Rival: Identifiable, Equatable {
        public var id: Int
        public var name: String
        public var owner: String
        public var size: Double
        public var relationship: Double
        public var forSale: Bool
        public var priceFactor: Double
        public var discountPercent: Int?
        public var marketing: Bool
        public var holdingPrices: Bool
        public var groupID: String?
        public var known: Bool
        public var memory: [(week: Int, text: String, change: Double)]
        public var strategy: String = "cheap"
        public var fortune: Double = 1
        public static func == (a: Rival, b: Rival) -> Bool { a.id == b.id && a.size == b.size && a.relationship == b.relationship }
    }

    public static func key(_ co: Company) -> String { co.type + "|" + co.cityID }

    public static func rivals(_ s: GameState, for co: Company) -> [Rival] { rivals(s, key: key(co)) }

    public static func rivals(_ s: GameState, key: String) -> [Rival] {
        []
    }

    static func read(_ r: JSONValue, week: Int) -> Rival {
        Rival(id: r["id"].int, name: r["name"].string, owner: r["owner"].string, size: r["size"].double, relationship: r["rel"].double,
              forSale: r["listed"].bool, priceFactor: effectivePrice(r, week: week), discountPercent: running(r["camp16"], week) ? r["camp16"]["pct"].int : nil,
              marketing: r["mkt16"].double > Double(week), holdingPrices: r["hold16"].bool,
              groupID: r["g27"].isNull || r["g27"].string.isEmpty || r["g27"].string == "0" ? nil : r["g27"].string, known: !r["n31"].isNull && r["n31"].double != 0,
              memory: r["mem31"].array.map { ($0["w"].int, $0["t"].string, $0["d"].double) },
              strategy: strategyOf(r), fortune: fortuneOf(r))
    }

    public static let strategies = ["cheap", "premium", "quality", "expander"]

    static func strategyOf(_ r: JSONValue) -> String {
        let s = r["st"].string
        return strategies.contains(s) ? s : strategies[abs((String(r["id"].int) + "st").hashValueStable) % strategies.count]
    }

    static func fortuneOf(_ r: JSONValue) -> Double { r["fort"].isNull ? 1 : r["fort"].double }

    public static func traits(_ strategy: String) -> (name: String, strength: String, weakness: String) {
        switch strategy {
        case "premium": return ("Premium", "A loyal, better-off clientele and a name people trust.", "Hurt first when money gets tight, and weak against a good cheaper offer.")
        case "quality": return ("Quality", "Customers stay for the work; reviews and word of mouth.", "Slow to grow and costly to run, so a bad year bites.")
        case "expander": return ("Expander", "Opens new sites and hires hard when it is doing well.", "Spends ahead of its cash; a downturn or a high policy rate can sink it.")
        default: return ("Cheap", "Low prices bring a steady crowd.", "Thin margins: a price war or a slump hits it quickly.")
        }
    }

    static func appeal(_ r: JSONValue, week: Int) -> Double {
        var a = 1 + (1 - effectivePrice(r, week: week)) * 0.6
        switch strategyOf(r) { case "premium": a += 0.06; case "quality": a += 0.12; case "expander": a += 0.04; default: break }
        let f = fortuneOf(r)
        if f < 0.4 { a *= clamp(0.7 + 0.3 * (f + 0.6), 0.7, 1) } else if f > 2 { a *= 1.05 }
        return a
    }

    public static func strengthFactor(_ m: JSONValue, week: Int) -> Double {
        let riv: [JSONValue] = []
        guard !riv.isEmpty else { return 1 }
        let p = riv.reduce(0) { $0 + $1["size"].double * appeal($1, week: week) } / Double(riv.count)
        return clamp(1 - 0.25 * (p - 1), 0.88, 1.1)
    }

    public static func vacant(_ m: JSONValue, week: Int) -> Bool { false }

    public static func hiringPressure(_ s: GameState, _ co: Company) -> Double {
        guard let h = s.rest[StateKey.cityMarkets]?[key(co)]["hire"], !h.isNull, Double(s.week) < h["until"].double else { return 1 }
        return clamp(h["f"].double, 1, 1.08)
    }

    static func running(_ camp: JSONValue, _ week: Int) -> Bool { !camp.isNull && Double(week) < camp["end"].double }

    static func effectivePrice(_ r: JSONValue, week: Int) -> Double {
        let pm = r["pm16"].isNull ? 1 : r["pm16"].double
        let ig = r["ig16"].isNull ? 1 : r["ig16"].double
        return pm / ig * (running(r["camp16"], week) ? 1 - r["camp16"]["pct"].double / 100 : 1)
    }

    static func initialPrice(seed: Int, id: Int) -> Double { jsRound((0.82 + HashedRandom.first("\(seed):rp:\(id)") * 0.4) * 1000) / 1000 }

    public static func price(_ co: Company, _ r: Rival, _ w: World) -> Double {
        guard let bd = w.trade(co) else { return 0 }
        return Pricing.ticket(co, bd, w) / max(0.01, Pricing.priceIndex(co, w)) * r.priceFactor
    }

    public static func yearlyRevenue(_ bd: Trade, _ r: Rival, _ w: World, _ co: Company) -> Double {
        (bd.normalDemand == 0 ? 1 : bd.normalDemand) * bd.ticket * (w.city(co)?.demand ?? 1) * r.size * 0.9 * 52
    }

    public static func value(_ bd: Trade, _ r: Rival, _ w: World, _ co: Company) -> Double {
        let rev = yearlyRevenue(bd, r, w, co) / 52
        return roundTo(rev * 52 * (max(0.04, bd.margin) * 4.5 + 0.15), 1000)
    }

    public static func margin(_ bd: Trade, _ r: Rival, seed: Int, inPriceWar: Bool = false) -> Double {
        clamp(bd.margin + (HashedRandom.first("\(seed):m:\(r.id)") - 0.5) * 0.14, -0.12, 0.45)
    }

    public static func holdOut(_ r: Rival, seed: Int) -> Int { Int(saturating: jsRound(6 + r.size * 8 + HashedRandom.first(String(r.id)) * 4)) }

    public static func staffCount(_ bd: Trade, _ r: Rival) -> Int { max(1, Int(saturating: jsRound(bd.standardStaff.reduce(0) { $0 + $1.count } * r.size))) }

    static func roundTo(_ v: Double, _ step: Double) -> Double { (v / step).rounded() * step }

    static func nextID(_ s: inout GameState) -> Int {
        let n = (s.rest["rivSeq"]?.int ?? 9_000_000) + 1
        s.rest["rivSeq"] = .number(Double(n))
        return n
    }

    @discardableResult
    static func ensure(_ s: inout GameState, key: String, trade bd: Trade, countryCode: String, data: GameData) -> [String] {
        guard var mk = s.rest[StateKey.cityMarkets], !mk[key].isNull else { return [] }
        var m = mk[key]
        var riv = m["riv"].array
        let want = min(5, max(1, m["n"].int))
        guard riv.count < want || riv.count > want + 1 else {
            if !m["vac"].isNull { m["vac"] = .null; mk[key] = m; s.rest[StateKey.cityMarkets] = mk }
            return []
        }
        if riv.count < want, Double(s.week) < m["vac"].double { return [] }
        let before = riv.count
        let country = data.countries[countryCode] ?? data.countries.countries[0]
        let taken = Set(riv.map { $0["name"].string } + s.companies.map { $0.name })
        var used = taken
        let real = RealRivals.matching(s, key: key, trade: bd, countryCode: countryCode, data: data)
        for rc in real where riv.count < want && !used.contains(rc.name) {
            used.insert(rc.name)
            var h = HashedRandom("\(s.seed):real:\(key):\(rc.name)")
            let id = nextID(&s)
            let st = strategies[Int(h.next() * Double(strategies.count)) % strategies.count]
            let bias = st == "cheap" ? 0.93 : st == "premium" ? 1.08 : 1
            riv.append(.object(["id": .number(Double(id)), "name": .string(rc.name), "owner": .string(rc.owner), "size": .number(rc.size),
                                "rel": .number(jsRound(30 + h.next() * 25)), "listed": false, "ign": 0, "lock": 0, "meet": -99, "real": true,
                                "pm16": .number(clamp(jsRound(initialPrice(seed: s.seed, id: id) * bias * 1000) / 1000, 0.7, 1.6)), "ig16": 1,
                                "nx16": .number(Double(s.week + 4 + Int(h.next() * 14))), "st": .string(st), "fort": .number(jsRound((0.8 + h.next() * 0.5) * 100) / 100),
                                "w0": .number(Double(s.week))]))
        }
        while riv.count < want && real.isEmpty {
            var h = HashedRandom("\(s.seed):rivals:\(key):\(riv.count + 7 * m["gone"].int)")
            var name = ""
            for g in 0..<40 {
                var r = DeterministicRandom(seed: Int(h.next() * 1_000_000_000) &+ g)
                name = CompanySetup.generateName(country: country, family: bd.family, &r)
                if !used.contains(name) { break }
            }
            used.insert(name)
            let first = country.firstNames.isEmpty ? "Alex" : country.firstNames[Int(h.next() * Double(country.firstNames.count)) % country.firstNames.count]
            let owner = first + " " + (country.lastNames.isEmpty ? "Smith" : country.lastNames[Int(h.next() * Double(country.lastNames.count)) % country.lastNames.count])
            let id = nextID(&s)
            let size = jsRound((0.45 + h.next() * 1.05) * 100) / 100
            let rel = jsRound(30 + h.next() * 25), listed = h.next() < 0.12
            let nx = Double(s.week + 4 + Int(h.next() * 14))
            let st = strategies[Int(h.next() * Double(strategies.count)) % strategies.count]
            let fort = jsRound((0.7 + h.next() * 0.7) * 100) / 100
            let bias = st == "cheap" ? 0.93 : st == "premium" ? 1.08 : 1
            riv.append(.object(["id": .number(Double(id)), "name": .string(name), "owner": .string(owner), "size": .number(size),
                                "rel": .number(rel), "listed": .bool(listed), "ign": 0, "lock": 0, "meet": -99,
                                "pm16": .number(clamp(jsRound(initialPrice(seed: s.seed, id: id) * bias * 1000) / 1000, 0.7, 1.6)), "ig16": 1, "nx16": .number(nx),
                                "st": .string(st), "fort": .number(fort), "w0": .number(Double(s.week))]))
        }
        if riv.count > want + 1 { riv.removeLast(riv.count - (want + 1)) }
        let added = riv.count > before ? riv[before...].map { $0["name"].string } : []
        if riv.count >= want { m["vac"] = .null }
        m["riv"] = .array(riv)
        mk[key] = m
        s.rest[StateKey.cityMarkets] = mk
        return added
    }

    public static func marketKey(ofRival id: Int, in s: GameState) -> String? {
        guard id != 0 else { return nil }
        for (key, m) in (s.rest[StateKey.cityMarkets] ?? .null).object where m["riv"].array.contains(where: { $0["id"].int == id }) { return key }
        return nil
    }

    package static func hurt(_ s: inout GameState, rivalID: Int, points: Double) -> Bool {
        guard let key = marketKey(ofRival: rivalID, in: s) else { return false }
        let week = s.week
        mutate(&s, key: key, id: rivalID) { r in
            r["fort"] = .number(max(-1, (r["fort"].isNull ? 1 : r["fort"].double) - points * 0.04))
            r["rel"] = .number(max(0, r["rel"].double - points))
            var mem = r["mem31"].array
            mem.insert(.object(["w": .number(Double(week)), "t": "Someone ran a dirty trick against us", "d": .number(-points)]), at: 0)
            r["mem31"] = .array(Array(mem.prefix(12)))
        }
        return true
    }

    static func mutate(_ s: inout GameState, key: String, id: Int, _ body: (inout JSONValue) -> Void) {
        guard var mk = s.rest[StateKey.cityMarkets], !mk[key].isNull else { return }
        var m = mk[key]
        var riv = m["riv"].array
        guard let k = riv.firstIndex(where: { $0["id"].int == id }) else { return }
        body(&riv[k])
        m["riv"] = .array(riv)
        mk[key] = m
        s.rest[StateKey.cityMarkets] = mk
    }

    static let temperaments = [("Proud", "takes things personally"), ("Calm", "thinks before acting"), ("Hot-headed", "hits back fast"),
                               ("Calculating", "waits for the right moment"), ("Old-school", "values a handshake"), ("Ambitious", "wants to be number one")]
    static let grudges: [(String, Double)] = [("Forgives quickly", 0.92), ("Holds a grudge", 0.97), ("Never forgets", 1)]

    public static func temperament(_ r: Rival) -> (name: String, text: String) { let t = temperaments[abs(String(r.id).hashValueStable) % temperaments.count]; return (t.0, t.1) }
    static func grudge(_ r: Rival) -> (String, Double) { grudges[abs((String(r.id) + "g").hashValueStable) % grudges.count] }

    static func remember(_ r: inout JSONValue, week: Int, text: String, change d: Double) {
        var mem = r["mem31"].array
        mem.insert(.object(["w": .number(Double(week)), "t": .string(text), "d": .number(d)]), at: 0)
        if mem.count > 20 { mem.removeLast(mem.count - 20) }
        r["mem31"] = .array(mem)
        let hot = ["Hot-headed", "Proud"].contains(temperament(read(r, week: week)).name) ? 1.3 : 1
        r["rel"] = .number(clamp((r["rel"].isNull ? 40 : r["rel"].double) + d * (d < 0 ? hot : 1), 0, 100))
        if r["n31"].isNull || r["n31"].double == 0 { r["n31"] = .number(Double(max(1, week))) }
    }

    public static func mood(_ r: Rival) -> (word: String, tone: String) {
        if !r.known { return ("Has not noticed you", "") }
        let x = r.relationship
        return x < 22 ? ("Bitter", "bad") : x < 36 ? ("Wary", "warn") : x < 50 ? ("Neutral", "") : x < 64 ? ("Respectful", "good") : ("Friendly", "good")
    }

    public static func relationshipWord(_ x: Double) -> String {
        x < 22 ? "Hostile" : x < 36 ? "Cool" : x < 50 ? "Neutral" : x < 64 ? "Cordial" : x < 80 ? "Friendly" : "Close"
    }

    public static func nextMove(_ r: Rival) -> String {
        let m = mood(r).word, t = temperament(r).name
        if !r.known { return "They do not know you yet. That changes when you take a real share of their customers, or cross them." }
        switch m {
        case "Bitter": return t == "Calculating" ? "Likely waiting for a weak moment: a bad review week or a staff crisis." : "Likely to hit back: a price cut, poaching your people, or a bid for your customers."
        case "Wary": return t == "Hot-headed" ? "Could start a price war over a small thing." : "Watching you closely. One more push and it turns personal."
        case "Respectful": return t == "Old-school" || t == "Calm" ? "Might suggest working together, or selling to you one day." : "Competes hard but fair."
        case "Friendly": return "Open to deals: shared suppliers, referrals, maybe a sale."
        default: return "Getting to know you. What you do next decides how this goes."
        }
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        WorldAround.weekly(&s, data: data)
        Threat.weekly(&s, data: data)
    }

    static func rivalCalls(_ s: inout GameState, cos idx: [Int], market m: JSONValue, riv: [JSONValue], bd: Trade, data: GameData) {
        guard !riv.isEmpty else { return }
        let w = World(state: s, data: data)
        let aggr = (m["aggr"].isNull ? 1 : m["aggr"].double) * FairRules.rivalSharpness
        var h = HashedRandom("\(s.seed):rcall:\(s.week):\(idx.first ?? 0)")
        for i in idx where s.companies[i].status == .open {
            let co = s.companies[i]
            let p = Pricing.priceIndex(co, w) / max(0.01, co.num("ig", 1))
            let match = p < m["pi"].double - 0.035 && h.next() < 0.12 * aggr
            let chat = !match && h.next() < 0.01 * aggr / Double(max(1, idx.count))
            guard match || chat else { continue }
            let cut = PriceMoves.recentCut(co, week: s.week, balance: data.balance)
            if match && cut < 0.06 && co.value(CompanyKey.flags)["pw"].isNull { continue }
            call(&s, i, kind: match ? "match" : "chat", cut: cut, rival: riv[Int(h.next() * Double(riv.count)) % riv.count], bd: bd)
        }
    }

    static func call(_ s: inout GameState, _ i: Int, kind: String, cut: Double, rival r: JSONValue, bd: Trade) {
        let co = s.companies[i]
        var flags = co.value(CompanyKey.flags)
        if !flags["lastCall"].isNull, s.week - flags["lastCall"].int < 6 { return }
        flags["lastCall"] = .number(Double(s.week)); s.companies[i].set(CompanyKey.flags, flags)
        let rname = "\(r["owner"].string.isEmpty ? "A rival" : r["owner"].string) (owner, rival \(bd.name.lowercased()))"
        let title: String, body: String, opts: [JSONValue]
        if kind == "match" {
            title = "\(rname) calls about your prices"
            body = "\"You cut your prices \(Int(saturating: jsRound(cut * 100)))% in a few weeks and our customers noticed. We have matched you. If you keep going down, we both bleed.\""
            opts = [.option("Hold your prices", "Stay aggressive."), .option("Raise prices back a step", "Cool things down.", effects: ["pr": 1]),
                    .option("Propose to \"coordinate\" prices", "Illegal. If caught: fine of 8% of turnover.", effects: ["coord": 1])]
        } else {
            title = "\(rname) calls to ask what's up"
            body = "\"Heard you are expanding. Just checking where you stand on prices and customers.\""
            opts = [.option("Be friendly, say nothing"), .option("Warn them off", "They may react aggressively.", effects: ["dem": .array([1, 1]), "warn": true]),
                    .option("Hint at a price understanding", "Illegal collusion.", effects: ["coord": true])]
        }
        if co.managerID != nil, let mgr = s.people[co.managerID!], ManagerModel.budget(of: co).actsAlone {
            s.addMessage(from: co.name, title: "Rival call handled by \(mgr.name)", body: title, companyID: co.id)
            return
        }
        let id = s.addMessage(kind: "decision", from: rname, title: title, body: body, companyID: co.id, tone: "n", status: "open", options: opts, expiresWeek: s.week + 2)
        if let k = s.inbox.firstIndex(where: { $0.id == id }) { s.inbox[k].set("ev", "rival_call"); s.inbox[k].set("cat", "none") }
    }

    static func remember(_ s: inout GameState, key k: String, idx: [Int], data: GameData) {
        guard let riv = s.rest[StateKey.cityMarkets]?[k]["riv"].array, !riv.isEmpty else { return }
        let w = World(state: s, data: data)
        for r in riv {
            let id = r["id"].int
            var h = HashedRandom("\(s.seed):mem:\(s.week):\(id)")
            let gr = grudge(read(r, week: s.week)).1
            mutate(&s, key: k, id: id) { rr in
                var mem = rr["mem31"].array
                if !mem.isEmpty, gr < 1, h.next() < 1 - gr { mem.removeLast(); rr["mem31"] = .array(mem) }
            }
            for i in idx {
                let co = s.companies[i]
                let cityName = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "town"
                let known = !(s.rest[StateKey.cityMarkets]?[k]["riv"].array.first { $0["id"].int == id }?["n31"].isNull ?? true)
                if !known, let bd = w.trade(co), MarketMap.noticed(s, co, bd, w) {
                    let wk = s.week; mutate(&s, key: k, id: id) { remember(&$0, week: wk, text: "\(co.name) is taking customers from them in \(cityName).", change: -2) }
                }
                if known, co.priceLevel <= -1, co.value(CompanyKey.flags)["pw"].isNull, s.week % 13 == 0 {
                    let wk = s.week; mutate(&s, key: k, id: id) { remember(&$0, week: wk, text: "You kept \(co.name)'s prices below theirs for a month.", change: -1) }
                }
                if known, co.int(CompanyKey.reviewCount) >= 30, Reviews.rating(co) >= 4.5, !(s.rest[StateKey.cityMarkets]?[k]["riv"].array.first { $0["id"].int == id }?["rv31"].bool ?? true) {
                    let wk = s.week; mutate(&s, key: k, id: id) { rr in rr["rv31"] = true; remember(&rr, week: wk, text: "\(co.name) beat them on reviews: \(NumberStyle.home.number(Reviews.rating(co), decimals: 1)) stars.", change: -2) }
                }
            }
        }
    }

    static func monthly(_ s: inout GameState) {
        guard var mk = s.rest[StateKey.cityMarkets] else { return }
        for key in mk.object.keys.sorted() {
            var m = mk[key]
            var riv = m["riv"].array
            guard !riv.isEmpty else { continue }
            for j in riv.indices {
                var h = HashedRandom("\(s.seed):rm:\(s.week):\(riv[j]["id"].int)")
                riv[j]["rel"] = .number(riv[j]["rel"].double + (45 - riv[j]["rel"].double) * 0.03)
                if !riv[j]["listed"].bool, h.next() < 0.03 { riv[j]["listed"] = true } else if riv[j]["listed"].bool, h.next() < 0.12 { riv[j]["listed"] = false }
            }
            m["riv"] = .array(riv)
            mk[key] = m
        }
        s.rest[StateKey.cityMarkets] = mk
    }

    public struct WarEstimate {
        public var holdOutWeeks: Int, yourWeeks: Int, toYou: Double, odds: Double, cost: Double, yourShare: Double
        public var biggestOther: Rival?
    }

    public static func warEstimate(_ s: GameState, _ co: Company, rival r: Rival, weeks wk: Int, data: GameData) -> WarEstimate? {
        let w = World(state: s, data: data)
        guard let bd = w.trade(co) else { return nil }
        let rs = rivals(s, for: co)
        let run = holdOut(r, seed: s.seed)
        let weekRev = co.lastWeek.revenue
        let lossW = Double(jsRound((weekRev > 0 ? weekRev : Pricing.ticket(co, bd, w) * 10) * 0.3))
        let myRun = lossW > 0 ? Int(saturating: (max(0, co.cash) / lossW).rounded(.down)) : 99
        let others = rs.filter { $0.id != r.id }
        let mine = co.size, oth = others.reduce(0) { $0 + $1.size }
        let toYou = clamp(mine * 1.6 / (mine * 1.6 + oth), 0.15, 0.95)
        var odds = clamp(0.25 + (co.cash > lossW * Double(run) * 1.3 ? 0.35 : co.cash > lossW * Double(run) * 0.7 ? 0.15 : 0) + (1.2 - r.size) * 0.2, 0.05, 0.9)
        if wk < run { odds *= clamp(Double(wk) / Double(run), 0.2, 1) * 0.7 }
        return WarEstimate(holdOutWeeks: run, yourWeeks: myRun, toYou: toYou, odds: odds, cost: lossW * Double(wk), yourShare: mine / (mine + oth + r.size),
                           biggestOther: others.max { $0.size < $1.size })
    }

    @discardableResult
    public static func startPriceWar(_ s: inout GameState, companyID: Int, rivalID: Int, weeks: Int, data: GameData) -> String? {
        guard let i = s.companyIndex(companyID), s.companies[i].status == .open else { return "Only an open company can start a price war." }
        guard s.companies[i].value(CompanyKey.flags)["pw"].isNull else { return "A price war is already running." }
        let co = s.companies[i]
        guard let r = rivals(s, for: co).first(where: { $0.id == rivalID }), let est = warEstimate(s, co, rival: r, weeks: weeks, data: data) else { return "That rival is gone." }
        var f = co.value(CompanyKey.flags)
        f["pw"] = .object(["rid": .number(Double(rivalID)), "end": .number(Double(s.week + weeks)), "prev": .number(co.priceLevel), "odds": .number(est.odds),
                           "share": .number(est.yourShare), "loss": 0, "to": .number(est.toYou)])
        s.companies[i].set(CompanyKey.flags, f)
        s.companies[i].priceLevel = -3
        let wk = s.week; mutate(&s, key: key(co), id: rivalID) { remember(&$0, week: wk, text: "You started a price war with \(co.name).", change: -8) }
        return nil
    }

    public static func endPriceWar(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID), !s.companies[i].value(CompanyKey.flags)["pw"].isNull else { return }
        var f = s.companies[i].value(CompanyKey.flags)
        s.companies[i].priceLevel = f["pw"]["prev"].double
        f["pw"] = .null
        s.companies[i].set(CompanyKey.flags, f)
    }

    static func removeRival(_ s: inout GameState, key k: String, id: Int) {
        guard var mk = s.rest[StateKey.cityMarkets], !mk[k].isNull else { return }
        mk[k]["riv"] = .array(mk[k]["riv"].array.filter { $0["id"].int != id })
        mk[k]["n"] = .number(max(1, mk[k]["n"].double - 1))
        mk[k]["gone"] = .number(mk[k]["gone"].double + 1)
        let delay = 26 + Int(HashedRandom.first("\(s.seed):vac:\(k):\(mk[k]["gone"].int)") * 40)
        mk[k]["vac"] = .number(Double(s.week + delay))
        s.rest[StateKey.cityMarkets] = mk
    }

    static func bankrupt(_ s: inout GameState, key k: String, id: Int, data: GameData) {
        guard let r = rivals(s, key: k).first(where: { $0.id == id }) else { return }
        removeRival(&s, key: k, id: id)
        if let gid = r.groupID, var g = s.rest[StateKey.rivalGroups]?["g"][gid], !g.isNull {
            g["br"] = .number(Double(max(1, g["br"].int - 1)))
            s.rest[StateKey.rivalGroups]?["g"][gid] = g
        }
        let kind = traits(r.strategy).name.lowercased()
        let ours = s.companies.filter { $0.status == .open && key($0) == k }
        for co in ours {
            let city = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "town"
            s.addMessage(from: "Market", title: "\(r.name) has run out of money",
                         body: "\(r.name), a \(kind) competitor in \(city), has closed. Its customers are looking for somewhere new, and nobody is likely to take its place for a while.",
                         companyID: co.id, tone: "good", sev: 1)
        }
        if !ours.isEmpty { s.news("\(r.name) closes after running out of money.") }
    }

    static func expand(_ s: inout GameState, key k: String, id: Int, data: GameData) {
        guard let from = s.rest[StateKey.cityMarkets]?[k]["riv"].array.first(where: { $0["id"].int == id }), let bar = k.firstIndex(of: "|") else { return }
        let type = String(k[..<bar]), home = String(k[k.index(after: bar)...])
        guard let hc = data.countries.city(home), let hi = hc.country.cities.firstIndex(where: { $0.id == home }) else { return }
        let targets = (s.rest[StateKey.cityMarkets]?.object.keys.sorted() ?? []).filter { tk in
            guard tk.hasPrefix(type + "|"), tk != k else { return false }
            let cid = String(tk.dropFirst(type.count + 1))
            guard let ci = hc.country.cities.firstIndex(where: { $0.id == cid }), abs(ci - hi) <= 3 else { return false }
            let rs = s.rest[StateKey.cityMarkets]?[tk]["riv"].array ?? []
            return !rs.isEmpty && !rs.contains { $0["name"].string == from["name"].string } && (s.rest[StateKey.cityMarkets]?[tk]["n"].double ?? 0) < 8
        }
        guard !targets.isEmpty else { return }
        let tk = targets[Int(HashedRandom.first("\(s.seed):exp:\(s.week):\(id)") * Double(targets.count)) % targets.count]
        var copy = from
        copy["id"] = .number(Double(nextID(&s)))
        copy["size"] = .number(clamp(jsRound(from["size"].double * 0.5 * 100) / 100, 0.4, 1.2))
        copy["fort"] = .number(0.9)
        copy["rel"] = .number(45)
        for f in ["mem31", "n31", "camp16", "mkt16", "rv31", "g27", "sold16"] { copy[f] = .null }
        copy["listed"] = false; copy["ign"] = 0; copy["lock"] = 0; copy["meet"] = -99
        copy["nx16"] = .number(Double(s.week + 8))
        let tkRivals: [JSONValue] = (s.rest[StateKey.cityMarkets]?[tk]["riv"].array ?? []) + [copy]
        let tkCount: Double = (s.rest[StateKey.cityMarkets]?[tk]["n"].double ?? 1) + 1
        s.rest[StateKey.cityMarkets]?[tk]["riv"] = .array(tkRivals)
        s.rest[StateKey.cityMarkets]?[tk]["n"] = .number(tkCount)
        s.rest[StateKey.cityMarkets]?[tk]["hire"] = .object(["until": .number(Double(s.week + 52)), "f": 1.05])
        var home2 = s.rest[StateKey.cityMarkets]?[k]["riv"].array ?? []
        for j in home2.indices where home2[j]["id"].int == id { home2[j]["size"] = .number(jsRound(home2[j]["size"].double * 0.93 * 100) / 100) }
        s.rest[StateKey.cityMarkets]?[k]["riv"] = .array(home2)
        for co in s.companies where co.status == .open && key(co) == tk {
            let cn = data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? "town"
            s.addMessage(from: "Market", title: "\(from["name"].string) expands into \(cn)",
                         body: "\(from["name"].string) from \(hc.city.name) has opened a site in \(cn). Expect more competition for customers and for staff there.",
                         companyID: co.id, tone: "bad", sev: 1)
        }
    }

    public enum MeetResult: Equatable { case ok, wait, cash, missing }

    public static func meet(_ s: inout GameState, companyID: Int, rivalID: Int, data: GameData) -> MeetResult {
        guard let co = s.company(companyID), let r = rivals(s, for: co).first(where: { $0.id == rivalID }) else { return .missing }
        let raw = s.rest[StateKey.cityMarkets]?[key(co)]["riv"].array.first { $0["id"].int == rivalID }?["meet"].double ?? -99
        let cost = World(state: s, data: data).currency(co).scaledPrice(4000)
        let res = CounterpartMeeting.meet(&s, lastWeek: raw, cost: cost, label: "Lunch and a meeting with \(r.owner)", companyID: companyID) { t in
            var h = HashedRandom("\(t.seed):lunch:\(t.week):\(rivalID)")
            let gain = 4 + (h.next() * 6).rounded(.down)
            let wk = t.week
            mutate(&t, key: key(co), id: rivalID) { rr in
                rr["meet"] = .number(Double(wk))
                rr["rel"] = .number(min(100, rr["rel"].double + gain))
                remember(&rr, week: wk, text: "Had lunch with you.", change: 4)
            }
        }
        return res == .ok ? .ok : res == .wait ? .wait : .cash
    }

    public enum OfferReply: Equatable {
        case ignore(String), accept(price: Double, message: String), counter(price: Double, message: String), reject(String)
    }

    public static func proposeBuy(_ s: inout GameState, companyID: Int, rivalID: Int, multiple mult0: Double, data: GameData) -> OfferReply? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let k = key(co)
        guard let r = rivals(s, key: k).first(where: { $0.id == rivalID }) else { return nil }
        let w = World(state: s, data: data)
        let raw = s.rest[StateKey.cityMarkets]?[k]["riv"].array.first { $0["id"].int == rivalID } ?? .null
        let hostedBy = StaffPerks.rivalFactor(s, rivalID: rivalID)
        var mult = mult0 * Luxury.offerBonus(s) * hostedBy, listed = r.forSale
        var scale = hostedBy
        let dealer = Ambitions.buyPriceFactor(s, data)
        mult *= dealer; scale *= dealer
        if let g = RivalGroups.group(s, id: r.groupID) {
            if g.inTrouble { listed = true; mult *= 1.45; scale *= 1.45 } else { mult /= 1.15 }
        }
        if Double(s.week) < raw["lock"].double { return .ignore("\(r.owner) does not answer your calls.") }
        let V = value(bd, r, w, co)
        var price = roundTo(V * mult, 1000)
        var h = HashedRandom("\(s.seed):offer:\(s.week):\(rivalID):\(Int(mult0 * 100))")
        let cur = w.currency(co)
        if !listed, r.relationship < 45, h.next() < 0.35 {
            mutate(&s, key: k, id: rivalID) { $0["rel"] = .number(max(0, $0["rel"].double - 2)) }
            return .ignore("\(r.owner) never replies to your offer.")
        }
        let need = (listed ? 0.95 : 1.55) * (1.1 - r.relationship / 400)
        let temper = Negotiation.temperament(personality: nil, key: "rival:\(rivalID)")
        var talk = raw["neg"].isNull ? Negotiation.State() : Negotiation.State(json: raw["neg"])
        if talk.isOpen && s.week - talk.week > Negotiation.memoryWeeks { talk = Negotiation.State() }
        let position = Negotiation.position(reservation: need, direction: .higher, temperament: temper, key: "rival:\(rivalID)")
        let reply = Negotiation.respond(offer: mult, position: position, temperament: temper, rank: "deal", state: &talk, week: s.week, step: 0.01, random: &s.random)
        func keep(_ t: Negotiation.State) { mutate(&s, key: k, id: rivalID) { $0["neg"] = t.isOpen ? t.json : .null } }
        switch reply.answer {
        case .accept:
            keep(Negotiation.State())
            if scale != 1 { price = roundTo(price / scale, 1000) }
            return .accept(price: price, message: "\(r.owner) accepts: \"\(listed ? "Good timing. I was ready to step back." : "Not what I planned, but that price is hard to refuse.")\"")
        case .counter(let c):
            keep(talk)
            let p2 = roundTo(V * c.amount / scale, 1000)
            mutate(&s, key: k, id: rivalID) { $0["rel"] = .number(max(0, $0["rel"].double - 1)) }
            return .counter(price: p2, message: "\(r.owner) counters: \"I would sell at \(cur.display(p2)). \(c.isFinal ? "Not a krone less." : "We can talk.")\"")
        case .walkAway:
            keep(Negotiation.State())
            let until = s.week + 26
            mutate(&s, key: k, id: rivalID) { rr in rr["lock"] = .number(Double(until)); rr["rel"] = .number(max(0, rr["rel"].double - (listed ? 3 : 6))) }
            return .reject("\(r.owner) is fed up with the haggling and ends contact for now.")
        case .refuse:
            keep(talk)
            mutate(&s, key: k, id: rivalID) { rr in rr["rel"] = .number(max(0, rr["rel"].double - (listed ? 3 : 6))) }
        }
        return .reject("\(r.owner) turns you down: \"\(listed ? "That is well below what this business is worth." : "It is not for sale.")\"")
    }
}
