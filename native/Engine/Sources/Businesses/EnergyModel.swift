import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum EnergyModel {

    public struct Source {
        public var name: String
        public var cf: Double, cost: Double, buildWeeks: Int
        public var seasonal: [Double]
    }

    public static let sources: [Source] = [
        Source(name: "Onshore wind", cf: 1, cost: 1, buildWeeks: 52, seasonal: [1.3, 1.25, 1.1, 0.9, 0.75, 0.65, 0.6, 0.7, 0.9, 1.1, 1.25, 1.3]),
        Source(name: "Small hydro", cf: 1.25, cost: 1.3, buildWeeks: 78, seasonal: [0.8, 0.7, 0.9, 1.4, 1.7, 1.4, 1.0, 0.8, 0.9, 1.0, 0.9, 0.8]),
        Source(name: "Solar park", cf: 0.31, cost: 0.55, buildWeeks: 26, seasonal: [0.1, 0.35, 0.9, 1.6, 2.1, 2.4, 2.3, 1.8, 1.0, 0.45, 0.1, 0.05]),
    ]

    public static func sourceIndex(_ co: Company) -> Int { min(2, max(0, co.value(CompanyKey.knobs)["src"].int)) }
    public static func source(of co: Company) -> Source { sources[sourceIndex(co)] }

    public static let hedgeShare: [Double] = [0, 0.5, 0.9]

    public struct PowerResult: Equatable {
        public var megawatts = 0.0, megawattsBuilding = 0.0
        public var capacityMWh = 0.0, outputMWh = 0.0
        public var price = 0.0, revenue = 0.0, runningCost = 0.0
        public var season = 1.0, crew = 1.0
    }

    public static func powerWeek(megawattsBought: Double, building: Double, month: Int, source src: Source, hedge: Int,
                                 capacityFactor tw: Double, opexRate: Double, condition cond: Double, technicianFTE: Double,
                                 capacityModifier: Double, demandModifier: Double, economyPower: Double, inflationIndex: Double, noise: Double,
                                 fixedIndex: Double? = nil) -> PowerResult {
        var r = PowerResult()
        r.megawatts = max(0, megawattsBought - building)
        r.megawattsBuilding = building
        r.season = src.seasonal[month]
        r.crew = min(1, technicianFTE / max(0.5, 4 * max(0.5, r.megawatts / 30)))
        let mw = r.megawatts
        r.capacityMWh = mw * 168 * tw * src.cf * r.season
        let raw = mw * 168 * tw * src.cf * r.season * (0.75 + 0.25 * cond) * (0.8 + 0.2 * r.crew) * capacityModifier * (1 + noise * 0.08)
        r.outputMWh = min(raw, r.capacityMWh)
        r.price = powerPrice(hedge: hedge, economyPower: economyPower, inflationIndex: inflationIndex, fixedIndex: fixedIndex)
        r.revenue = r.outputMWh * r.price * demandModifier
        r.runningCost = mw * 14e6 * opexRate / 52 * (1 + (1 - cond) * 0.6)
        return r
    }

    public static func powerPrice(hedge: Int, economyPower: Double, inflationIndex: Double, fixedIndex: Double? = nil) -> Double {
        let spot = 650 * economyPower * inflationIndex
        let fixed = 650 * 1.0 * (fixedIndex ?? inflationIndex)
        let share = hedgeShare[min(2, max(0, hedge))]
        return spot * (1 - share) + fixed * 0.95 * share
    }

    public static func startFixedTerm(_ co: inout Company, week: Int, inflationIndex: Double) {
        var fm = co.value(CompanyKey.tradeModel)
        fm["fixUntil"] = .number(Double(week + SpecialRules.values.fixedTermWeeks))
        fm["fixIdx"] = .number(inflationIndex)
        co.set(CompanyKey.tradeModel, fm)
    }

    public static func fixedUntil(_ co: Company) -> Int? {
        let fm = co.value(CompanyKey.tradeModel)
        return fm["fixUntil"].isNull ? nil : fm["fixUntil"].int
    }

    static func settleFixedTerm(_ s: inout GameState, _ i: Int) {
        var co = s.companies[i]
        let hedge = co.value(CompanyKey.knobs)["hedge"].int
        if hedge > 0, fixedUntil(co) == nil {
            startFixedTerm(&co, week: s.week, inflationIndex: s.economy.inflationIndex)
        } else if let end = fixedUntil(co), hedge == 0 || s.week >= end {
            var knobs = co.value(CompanyKey.knobs)
            knobs["hedge"] = 0
            co.set(CompanyKey.knobs, knobs)
            var fm = co.value(CompanyKey.tradeModel)
            fm["fixUntil"] = .null
            fm["fixIdx"] = .null
            co.set(CompanyKey.tradeModel, fm)
            if hedge > 0 { s.note("The fixed price at \(co.name) has ended. Power now sells at the market price.", tone: "n", companyID: co.id) }
        }
        s.companies[i] = co
    }

    public static let explorationOddsByRisk: [Double] = [0.14, 0.2, 0.28]

    public static func explorationOdds(_ co: Company) -> Double {
        let risk = co.value(CompanyKey.knobs)["risk"].isNull ? 1 : co.value(CompanyKey.knobs)["risk"].int
        return explorationOddsByRisk[min(2, max(0, risk))]
    }

    public static func weeksUntilDepleted(reserves: Double, initialRate: Double, age: Int, plateau: Double) -> Int? {
        var left = reserves, week = age, passed = 0
        while left >= 10 {
            if passed >= 52 * 100 { return nil }
            week += 1
            passed += 1
            left -= min(fieldWeek(reserves: left, initialRate: initialRate, age: week, plateau: plateau, capacityModifier: 1, crew: 1, noise: 0, bookValue: 0).barrels, left)
        }
        return passed
    }

    public static func barrelsNextYear(reserves: Double, initialRate: Double, age: Int, plateau: Double) -> Double {
        var left = reserves, total = 0.0
        for week in 1...52 where left > 0 {
            let barrels = min(left, fieldWeek(reserves: left, initialRate: initialRate, age: age + week, plateau: plateau, capacityModifier: 1, crew: 1, noise: 0, bookValue: 0).barrels)
            total += barrels
            left -= barrels
        }
        return total * 1000
    }

    static func afterBuy(_ s: inout GameState, _ i: Int, _ bd: Trade, equipmentID: String, quantity: Double) {
        guard bd.hasTrait("power"), equipmentID == "turb" else { return }
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        var q = fm["build"].array
        q.append(.object(["n": .number(quantity), "ready": .number(Double(s.week + source(of: s.companies[i]).buildWeeks))]))
        fm["build"] = .array(q)
        s.companies[i].set(CompanyKey.tradeModel, fm)
    }

    static func powerContext(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) -> CompanyWeek.WeekContext {
        settleFixedTerm(&s, i)
        var co = s.companies[i]
        var fm = co.value(CompanyKey.tradeModel)
        let queue = fm["build"].array
        let building = queue.filter { $0["ready"].double > Double(s.week) }.reduce(0) { $0 + $1["n"].double }
        let nextReady = queue.filter { $0["ready"].double > Double(s.week) }.map { $0["ready"].double }.min()
        fm["build"] = .array(queue.filter { $0["ready"].double > Double(s.week) })
        let turb = s.equipmentRecords(of: co.id)["turb"]
        let bought = turb.isNull ? 0 : turb["n"].double
        let cond = turb.isNull ? 1 : turb["cond"].double
        let tables = data.catalog.tables
        let fte = StaffModel.fullTimeEquivalents(role: "windtech", staff: s.staff(of: co), people: s.people, week: s.week, salesRoles: tables.salesRoles)
        let noise = s.random.gauss()
        let r = powerWeek(megawattsBought: bought, building: building, month: GameCalendar.month(week: s.week), source: source(of: co),
                          hedge: co.value(CompanyKey.knobs)["hedge"].int, capacityFactor: bd.trait("cf") ?? 0.36, opexRate: bd.trait("opex") ?? 0.025,
                          condition: cond, technicianFTE: fte, capacityModifier: DemandModel.modifier(co, "cap"),
                          demandModifier: DemandModel.modifier(co, "dem"), economyPower: s.economy.power, inflationIndex: s.economy.inflationIndex, noise: noise,
                          fixedIndex: fm["fixIdx"].isNull ? nil : fm["fixIdx"].double)
        fm["mw"] = .number(r.megawatts)
        fm["inb"] = .number(r.megawattsBuilding)
        fm["readyIn"] = nextReady.map { .number($0 - Double(s.week)) } ?? .null
        fm["price"] = .number(r.price)
        fm["season"] = .number(r.season)
        co.set(CompanyKey.tradeModel, fm)
        s.companies[i] = co
        return CompanyWeek.WeekContext(units: r.outputMWh, rev: r.revenue, cogs: r.runningCost, D: r.outputMWh, cap: r.capacityMWh,
                                       util: r.capacityMWh > 0 ? r.outputMWh / max(1, r.capacityMWh) : 0, price: r.price, paidDuringWeek: 0)
    }

    static func currency(_ s: GameState, _ co: Company, _ data: GameData) -> Currency {
        Currency(country: data.countries.resolve(co.countryCode, orHome: s.homeCountryCode), rates: ExchangeRates(drift: s.exchangeRates.values))
    }

    static let neutralFields = ["Atlas", "Beacon", "Cormorant", "Delta", "Eagle", "Falcon", "Granite", "Harrier", "Ivory", "Juniper"]
    static let neutralDiscoveries = ["Aurora", "Boreas", "Cobalt", "Drake", "Ember", "Fulmar", "Gannet", "Heron"]

    public static func oilPrice(contracts: Bool, economyOil: Double, inflationIndex: Double) -> Double {
        let lr = 780 * pow(inflationIndex, 0.5)
        let term = contracts ? 0.6 : 0.0
        return lr * economyOil * (1 - term) + lr * 0.95 * term
    }

    public static func liftingCost(materials: Double, inflationIndex: Double) -> Double {
        200 * (0.7 + 0.3 * materials) * pow(inflationIndex, 0.5)
    }

    public static func stakePrice(kbbl: Double, economyOil: Double, perBarrel: Double = 190) -> Double { jsRound(kbbl * 1000 * perBarrel * pow(economyOil, 0.5)) }

    public static func explorationCost(inflationIndex: Double) -> Double { jsRound(300e6 * inflationIndex) }

    public static func fieldWeek(reserves: Double, initialRate q0: Double, age: Int, plateau: Double, capacityModifier: Double, crew: Double,
                                 noise: Double, bookValue: Double) -> (barrels: Double, depletion: Double) {
        let q = q0 * exp(-0.0028 * max(0, Double(age) - plateau)) * capacityModifier * (0.8 + 0.2 * crew) * (1 + noise * 0.03)
        let b = min(q, reserves)
        let dpl = reserves > 0 ? bookValue * b / reserves : 0
        return (b, dpl)
    }

    static func oilContext(_ s: inout GameState, _ i: Int, _ bd: Trade, _ data: GameData) -> CompanyWeek.WeekContext {
        var co = s.companies[i]
        let id = co.id
        var fm = co.value(CompanyKey.tradeModel)
        var fields = fm["fields"].array
        let risk = co.value(CompanyKey.knobs)["risk"].isNull ? 1 : co.value(CompanyKey.knobs)["risk"].int
        let infl = s.economy.inflationIndex
        if let mid = co.managerID, s.people[mid] != nil, co.status == .open, Double(s.week) - (fm["autoW"].isNull ? -99 : fm["autoW"].double) >= 26,
           Double(fields.filter { $0["st"].string != "depleted" }.count) < 2 + co.size {
            let spareCash = s.cash - 60e6 * infl - co.lastWages * 26
            let oilPower = pow(s.economy.oil, 0.5)
            let k = [10000.0, 5000, 2000, 1000].first { spareCash > $0 * 1000 * SpecialRules.values.stakePricePerBarrel * oilPower }
            s.companies[i].set(CompanyKey.tradeModel, fm)
            if let k = k, acquire(&s, i, kbbl: k, data: data) == .ok {
                fm = s.companies[i].value(CompanyKey.tradeModel); fm["autoW"] = .number(Double(s.week)); fields = fm["fields"].array
                s.companies[i].set(CompanyKey.tradeModel, fm)
                s.note("\(s.people[mid]?.name ?? "The manager") bought a stake in a producing field.", tone: "good", companyID: id)
            } else if risk == 2, s.cash > 2.5e9 * infl, s.random.chance(0.3) {
                fm = s.companies[i].value(CompanyKey.tradeModel); fm["autoW"] = .number(Double(s.week))
                s.companies[i].set(CompanyKey.tradeModel, fm)
                _ = explore(&s, i, data: data)
                fm = s.companies[i].value(CompanyKey.tradeModel); fields = fm["fields"].array
            }
            co = s.companies[i]
        }
        let price = oilPrice(contracts: co.value(CompanyKey.knobs)["sell"].int == 1, economyOil: s.economy.oil, inflationIndex: s.economy.inflationIndex)
        let fte = StaffModel.fullTimeEquivalents(role: "offshore", staff: s.staff(of: co), people: s.people, week: s.week, salesRoles: data.catalog.tables.salesRoles)
        let crew = min(1, fte / max(1, 10 * co.size))
        let capMod = DemandModel.modifier(co, "cap")
        var bbl = 0.0
        for n in fields.indices {
            var f = fields[n]
            if f["st"].string == "dev" {
                f["wl"] = .number(f["wl"].double - 1)
                let c = f["capex"].double / 156
                developmentCash(&s, i, field: &f, c, data: data)
                Payments.companyPays(&s, companyID: id, amount: c, category: nil)
                f["bv"] = .number(f["bv"].double + c)
                if f["wl"].double <= 0 {
                    f["st"] = "prod"; f["age"] = 0
                    s.note("Field \"\(f["name"].string)\" starts production.", tone: "good", companyID: id)
                }
            } else if f["st"].string == "prod" {
                f["age"] = .number(f["age"].double + 1)
                if f["bv"].isNull { f["bv"] = .number(f["res"].double * 1000 * 190) }
                let r = fieldWeek(reserves: f["res"].double, initialRate: f["q0"].double, age: f["age"].int, plateau: f["plat"].double, capacityModifier: capMod,
                                  crew: crew, noise: s.random.gauss(), bookValue: f["bv"].double)
                f["bv"] = .number(f["bv"].double - r.depletion)
                Payments.book(&s, companyID: id, category: "dep", amount: r.depletion)
                f["res"] = .number(f["res"].double - r.barrels)
                bbl += r.barrels
                if f["res"].double < 10 {
                    Payments.book(&s, companyID: id, category: "dep", amount: f["bv"].double)
                    f["bv"] = 0
                    f["st"] = "depleted"
                    s.note("Field \"\(f["name"].string)\" is depleted.", tone: "n", companyID: id)
                }
            }
            fields[n] = f
        }
        co = s.companies[i]
        fm = co.value(CompanyKey.tradeModel)
        fm["fields"] = .array(fields)
        fm["assets"] = .number(fields.filter { $0["st"].string != "depleted" }.reduce(0) { $0 + $1["bv"].double })
        fm["price"] = .number(price)
        co.set(CompanyKey.tradeModel, fm)
        s.companies[i] = co
        let rev = bbl * 1000 * price * DemandModel.modifier(co, "dem")
        let cogs = bbl * 1000 * liftingCost(materials: s.economy.materials, inflationIndex: s.economy.inflationIndex)
        return CompanyWeek.WeekContext(units: bbl, rev: rev, cogs: cogs, D: bbl, cap: bbl, util: 0.8, price: price, paidDuringWeek: 0)
    }

    public enum DealResult: Equatable { case ok, cash, hit, dry }

    @discardableResult
    public static func acquire(_ s: inout GameState, _ i: Int, kbbl: Double, data: GameData) -> DealResult {
        let co = s.companies[i]
        let price = stakePrice(kbbl: kbbl, economyOil: s.economy.oil, perBarrel: SpecialRules.values.stakePricePerBarrel)
        if s.cash < price { return .cash }
        Payments.companyPays(&s, companyID: co.id, amount: price, category: nil, label: "Stake in producing field")
        let names = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode).pack["flavour"]["oilFields"].array.map { $0.string }
        let name = s.random.pick(names.isEmpty ? neutralFields : names) + " " + s.random.pick(["A", "B", "North", "West", "East"])
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        var fields = fm["fields"].array
        let fieldID = s.makeID()
        let shares = SpecialRules.values.stakeShares
        var roll = HashedRandom("\(s.seed):share:\(fieldID)")
        let share = shares[min(shares.count - 1, Int(roll.next() * Double(shares.count)))]
        fields.append(.object(["id": .number(Double(fieldID)), "name": .string(name), "st": "prod", "res": .number(kbbl), "q0": .number(kbbl * 0.0034), "age": 0, "bv": .number(price), "share": .number(share)]))
        fm["fields"] = .array(fields)
        s.companies[i].set(CompanyKey.tradeModel, fm)
        return .ok
    }

    @discardableResult
    public static func explore(_ s: inout GameState, _ i: Int, data: GameData) -> DealResult {
        let co = s.companies[i]
        let id = co.id
        let c = explorationCost(inflationIndex: s.economy.inflationIndex)
        if s.cash < c { return .cash }
        let before = s.cash
        Payments.companyPays(&s, companyID: id, amount: c, category: "oth", label: "Exploration well")
        let spent = before - s.cash
        let ok = s.random.chance(explorationOdds(co))
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        fm["expl"] = .number(fm["expl"].double + spent)
        fm["explM"] = .number(fm["explM"].double + spent)
        var fields = fm["fields"].array
        let infl = s.economy.inflationIndex
        if ok {
            let vol = jsRound(exp(s.random.gauss() * 0.9 + 4.4)) * 1000
            let names = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode).pack["flavour"]["oilDiscoveries"].array.map { $0.string }
            let name = s.random.pick(names.isEmpty ? neutralDiscoveries : names) + " " + String(s.random.int(1, 9))
            let fid = s.makeID()
            let res = vol
            let capex = jsRound(res * 1000 * 130 * pow(infl, 0.5))
            fields.append(.object(["id": .number(Double(fid)), "name": .string(name), "st": "dev", "res": .number(res), "q0": .number(res * 0.0028), "wl": 156,
                                   "capex": .number(capex), "bv": 0, "plat": 104]))
            fm["fields"] = .array(fields)
            s.companies[i].set(CompanyKey.tradeModel, fm)
            s.note("Discovery. A well finds about \(Int(saturating: jsRound(vol / 1000))) million barrels. Development will take about 3 years.", tone: "good", companyID: id)
            s.news("A new oil discovery is announced.", tone: "good")
            let sell = jsRound(res * 1000 * 25 * pow(s.economy.oil, 0.5) / 1e5) * 1e5
            let cur = currency(s, co, data)
            let cash = s.cash
            s.postEvent(kind: "ask", from: co.name, title: "Discovery: \(name)",
                         body: "About \(Int(saturating: jsRound(res / 1000))) million barrels. Developing it costs about \(cur.amount(capex)) over three years before any oil flows. You have \(cur.amount(cash)) in cash.",
                         companyID: id, tone: "good", status: "open",
                         options: [.option("Develop it ourselves", "You pay all of the development and keep all of the oil."),
                                   .option("Bring in a partner for half", "A partner pays half the development and takes half the field."),
                                   .option("Sell the discovery · \(cur.amount(sell))", "Cash now; no development risk.")],
                         action: "oil24", data: .object(["f": .number(Double(fid)), "sell": .number(sell)]), expiresWeek: s.week + 4)
            return .hit
        }
        fm["fields"] = .array(fields)
        s.companies[i].set(CompanyKey.tradeModel, fm)
        s.note("The exploration well is dry. \(currency(s, co, data).amount(c)) lost.", tone: "bad", companyID: id)
        return .dry
    }

    static func developmentCash(_ s: inout GameState, _ i: Int, field f: inout JSONValue, _ c: Double, data: GameData) {
        let co = s.companies[i]
        if s.cash >= c { return }
        let need = max(c - s.cash, c * min(13, max(1, f["wl"].double)))
        let limit = f["res"].double * 1000 * 100 - f["rbl"].double
        let amt = min((need / 1e5).rounded(.up), (limit / 1e5).rounded(.down)) * 1e5
        if amt <= 0 { return }
        guard LoanChecks.approves(s, amount: amt, security: amt, data: data) else {
            s.note("The bank will not lend against \(f["name"].string) now. Development waits for cash.", tone: "bad", companyID: co.id)
            return
        }
        var l = Loan(raw: [:])
        l.id = s.makeID(); l.kind = "cons"; l.name = "Reserve-based loan: \(f["name"].string)"
        l.balance = amt; l.originalAmount = amt
        l.margin = Banking.creditMargin(s.credit) + 0.025
        l.termMonths = 84
        l.startWeek = s.week + f["wl"].int
        l.graceUntilWeek = s.week + f["wl"].int + 13
        l.monthlyPayment = Banking.payment(principal: amt, margin: l.margin, months: 84, state: s)
        s.loans.append(l)
        Payments.companyReceives(&s, companyID: co.id, amount: amt, category: nil, label: "Loan drawn")
        f["rbl"] = .number(f["rbl"].double + amt)
        s.note("The bank lends \(currency(s, co, data).amount(amt)) against \(f["name"].string) to finish development.", tone: "n", companyID: co.id)
    }

    static func choose(_ s: inout GameState, companyIndex i: Int, field fid: Int, option idx: Int, sell: Double) {
        var fm = s.companies[i].value(CompanyKey.tradeModel)
        var fields = fm["fields"].array
        guard let n = fields.firstIndex(where: { $0["id"].int == fid }) else { return }
        if idx == 1 {
            fields[n]["res"] = .number(jsRound(fields[n]["res"].double / 2))
            fields[n]["q0"] = .number(fields[n]["q0"].double / 2)
            fields[n]["capex"] = .number(fields[n]["capex"].double / 2)
            fields[n]["share"] = 0.5
            fm["fields"] = .array(fields)
            s.companies[i].set(CompanyKey.tradeModel, fm)
            s.note("A partner takes half of \(fields[n]["name"].string) and pays half the development.", tone: "good", companyID: s.companies[i].id)
        } else if idx == 2 {
            let name = fields[n]["name"].string
            fields.remove(at: n)
            fm["fields"] = .array(fields)
            s.companies[i].set(CompanyKey.tradeModel, fm)
            Payments.companyReceives(&s, companyID: s.companies[i].id, amount: sell, category: "rev", label: "Discovery sold: \(name)")
        }
    }

    public static func answer(_ s: inout GameState, message m: Message, option idx: Int) {
        guard let i = s.companyIndex(m.companyID) else { return }
        let d = m.value("data")
        if d["done"].bool { return }
        if let k = s.messages.firstIndex(where: { $0.id == m.id }) { var dd = d; dd["done"] = 1; s.messages[k].set("data", dd) }
        choose(&s, companyIndex: i, field: d["f"].int, option: idx, sell: d["sell"].double)
    }

    public static func refundRate(_ s: GameState, _ co: Company, data: GameData) -> Double {
        let share = data.countries.resolve(co.countryCode, orHome: s.homeCountryCode).pack["tax"]["oilRefund"].double
        let deducted = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode).profitTax
        return max(0, share - deducted)
    }

    public static func weeklyAfter(_ s: inout GameState, data: GameData) {
        for k in s.messages.indices {
            let m = s.messages[k]
            guard m.actionID == "oil24", m.flag("auto"), !m.value("data")["done"].bool, let i = s.companyIndex(m.companyID) else { continue }
            var d = m.value("data"); d["done"] = 1; s.messages[k].set("data", d)
            let fields = s.companies[i].value(CompanyKey.tradeModel)["fields"].array
            guard let f = fields.first(where: { $0["id"].int == d["f"].int }) else { continue }
            let opt = s.cash < f["capex"].double * 1.1 ? 1 : 0
            choose(&s, companyIndex: i, field: d["f"].int, option: opt, sell: d["sell"].double)
            s.note("No answer on the discovery, so \(opt == 1 ? "a partner was brought in for half." : "development goes ahead.")", tone: "n", companyID: s.companies[i].id)
        }
        if s.week % 52 == 0 {
            for i in s.companies.indices {
                let co = s.companies[i]
                let share = refundRate(s, co, data: data)
                guard co.type == "oilgas", share > 0, co.status != .bust, co.value(CompanyKey.tradeModel)["expl"].double > 0 else { continue }
                let ref = jsRound(co.value(CompanyKey.tradeModel)["expl"].double * share)
                Payments.companyReceives(&s, companyID: co.id, amount: ref, category: nil, label: "Exploration cost refund")
                s.note("\(co.name) gets \(currency(s, co, data).amount(ref)) back from the state for last year's exploration.", tone: "good", companyID: co.id)
                var fm = s.companies[i].value(CompanyKey.tradeModel); fm["expl"] = 0; s.companies[i].set(CompanyKey.tradeModel, fm)
            }
        }
    }

    public struct PlantSummary: Equatable, Sendable {
        public var megawatts: Double, building: Double, weeksToReady: Int?
        public var outputMWh: Double, averagePrice: Double, source: String
        public var season: Double
    }
    public static func plant(_ co: Company) -> PlantSummary {
        let fm = co.value(CompanyKey.tradeModel), lw = co.lastWeek
        let units = lw.units
        return PlantSummary(megawatts: fm["mw"].double, building: fm["inb"].double, weeksToReady: fm["readyIn"].isNull ? nil : fm["readyIn"].int,
                            outputMWh: units, averagePrice: units > 0 ? lw.revenue / units : 0, source: source(of: co).name,
                            season: fm["season"].isNull ? 1 : fm["season"].double)
    }

    public struct FieldInfo: Identifiable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var state: String
        public var millionBarrelsLeft: Double
        public var weeksToProduction: Int
        public var bookValue: Double
        public var weeklyBarrels: Double
        public var weeksLeft: Int?
        public var share: Double?
        public var barrelsNextYear: Double
    }
    public static func fields(_ co: Company) -> [FieldInfo] {
        co.value(CompanyKey.tradeModel)["fields"].array.map {
            FieldInfo(id: $0["id"].int, name: $0["name"].string, state: $0["st"].string, millionBarrelsLeft: $0["res"].double / 1000,
                      weeksToProduction: $0["wl"].int, bookValue: $0["bv"].double,
                      weeklyBarrels: $0["st"].string == "prod" ? $0["q0"].double * exp(-0.0028 * max(0, $0["age"].double - $0["plat"].double)) : 0,
                      weeksLeft: $0["st"].string == "prod" ? weeksUntilDepleted(reserves: $0["res"].double, initialRate: $0["q0"].double, age: $0["age"].int, plateau: $0["plat"].double) : nil,
                      share: $0["share"].isNull ? nil : $0["share"].double,
                      barrelsNextYear: $0["st"].string == "prod" ? barrelsNextYear(reserves: $0["res"].double, initialRate: $0["q0"].double, age: $0["age"].int, plateau: $0["plat"].double) : 0)
        }
    }
}
