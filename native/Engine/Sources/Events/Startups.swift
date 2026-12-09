import Foundation
import GameCore
import Countries
import Finance
import Businesses

public enum Startups {
    public static let rounds = ["Pre-seed", "Seed", "Series A", "Series B", "Growth"]
    public static let capitalWords = ["", "Low", "Medium", "High", "Very high", "Huge"]
    public static let minimumInvestment = 50_000.0

    public struct Product: Equatable {
        public var sector: String, product: String, model: String, phase: String
        public var builders: Int, selfHours: Double, progress: Double, customers: Double, revenueWeekly: Double, internalPrice: Double
        public var usedBy: [Int]
        public var ready: Bool { phase == "beta" || phase == "live" }
    }
    public struct Founded: Identifiable, Equatable {
        public var id: Int
        public var name: String, productName: String, sectorName: String
        public var live: Bool, exited: Bool
        public var stage: Int, ownership: Double, valuation: Double, cash: Double, burn: Double, invested: Double, exitValue: Double
        public var quality: Double, traction: Double
        public var runwayWeeks: Int
        public var product: Product?
        public var companyID: Int
        public var teamSize: Int
        public var developers: Int
        public var teamWanted: Int
        public var price: Double
        public var listPrice: Double
        public var stageName: String { live ? rounds[min(stage, 4)] : exited ? "Acquired" : "Shut down" }
    }

    static func product(_ w: JSONValue) -> Product? {
        w.isNull ? nil : Product(sector: w["cat"].string, product: w["prod"].string, model: w["model"].string, phase: w["phase"].string, builders: w["devs"].int,
                                 selfHours: w["selfH"].double, progress: w["prog"].double, customers: w["cust"].double, revenueWeekly: w["revW"].double,
                                 internalPrice: w["int"].double, usedBy: w["use"].array.map { $0.int })
    }
    static func read(_ f: JSONValue, _ s: GameState) -> Founded {
        let co = s.company(f["cid"].int)
        let cash = s.cash ?? 0
        let payroll = (co.map { c in s.staff(of: c).reduce(0.0) { $0 + $1.monthlyWage * $1.partTimeShare } } ?? 0) * 12 / 52
        let burn = payroll * 1.12 + (co.map { s.premises(of: $0).weeklyRent } ?? 0)
        let status = co?.status
        let live = status?.isLive ?? false
        let exited = status == .sold && f["st"].string == "exit"
        let val = f["val"].double
        return Founded(id: f["id"].int, name: co?.name ?? f["name"].string, productName: f["secn"].string, sectorName: StartupProducts.sector(f["sec"].string)?.name ?? "",
                       live: live, exited: exited, stage: stageIndex(f), ownership: co?.ownership ?? f["pct"].double, valuation: val,
                       cash: cash, burn: burn, invested: co?.injectedCapital ?? f["in"].double, exitValue: f["exitV"].double, quality: f["q"].double, traction: f["tr"].double,
                       runwayWeeks: CompanyFigures.runwayWeeks(cash: cash, weeklyLoss: max(0, burn - f["sw16"]["revW"].double)).map { Int(saturating: $0) } ?? 0,
                       product: product(f["sw16"]), companyID: f["cid"].int, teamSize: co.map { s.staff(of: $0).count } ?? 0, developers: co.map { StartupModel.developers(s, $0) } ?? 0,
                       teamWanted: f["wantTeam"].int, price: f["sw16"]["price"].double, listPrice: f["sw16"]["list"].isNull ? f["sw16"]["price"].double : f["sw16"]["list"].double)
    }
    static func stageIndex(_ f: JSONValue) -> Int {
        let w = f["sw16"]
        if w["phase"].string != "live" { return 0 }
        let rev = w["revW"].double
        return rev <= 0 ? 1 : w["cust"].double < 100 ? 2 : w["cust"].double < 500 ? 3 : 4
    }
    public static func founded(_ s: GameState) -> [Founded] { (s.rest[StateKey.foundedStartups]?.array ?? []).map { read($0, s) } }
    public static func founded(_ s: GameState, id: Int) -> Founded? { founded(s).first { $0.id == id } }

    static func index(_ s: GameState, _ id: Int) -> Int? { (s.rest[StateKey.foundedStartups]?.array ?? []).firstIndex { $0["id"].int == id } }
    static func edit(_ s: inout GameState, _ id: Int, _ body: (inout JSONValue) -> Void) {
        guard var list = s.rest[StateKey.foundedStartups]?.array, let k = list.firstIndex(where: { $0["id"].int == id }) else { return }
        body(&list[k]); s.rest[StateKey.foundedStartups] = .array(list)
    }

    public static func freeHours(_ s: GameState) -> Double { min(20, max(0, 80 - CapacityModel.ownerHoursCommitted(s))) }
    static func builderCost(_ sector: String, _ cur: Currency) -> Double { cur.scaledPrice(sector == "clean" || sector == "health" ? 75000 : 65000) }

    static func listPrice(_ sector: String, model: String, _ cur: Currency) -> Double {
        guard let d = StartupProducts.sector(sector) else { return 0 }
        let reference = cur.scaledPrice(d.arpu)
        return ["once", "sale", "lic"].contains(model) ? reference * 2 : reference / 12 * (model == "both" ? 0.7 : 1)
    }

    public struct Plan: Equatable {
        public var seed: Double, builders: Int, weeksToTest: Int?, weeksToSell: Int?, buildersMonthly: Double, runwayWeeks: Int, capitalNeed: Int
    }
    public static func plan(_ s: GameState, sector id: String, who: String, seedMultiple m: Double, context fc: FinanceContext) -> Plan? {
        guard let d = StartupProducts.sector(id) else { return nil }
        let cur = fc.homeCurrency(s)
        let seed = cur.scaledPrice(d.seed) * m
        let devs = who == "c4" ? 4 : who == "c2" ? 2 : 0, selfH = who == "self" && d.canBuildYourself ? freeHours(s) : 0
        let speed = Double(devs) + selfH / 40 * 0.7, wk = speed > 0 ? Int(saturating: (d.work / speed).rounded(.up)) : nil
        let dc = builderCost(id, cur)
        return Plan(seed: seed, builders: devs, weeksToTest: wk.map { Int(saturating: (Double($0) / 2).rounded(.up)) }, weeksToSell: wk, buildersMonthly: Double(devs) * dc,
                    runwayWeeks: Int(saturating: (CompanyFigures.runwayWeeks(cash: seed, weeklyLoss: cur.scaledPrice(d.seed) / 26 + Double(devs) * dc * 12 / 52) ?? 0).rounded()),
                    capitalNeed: d.capitalNeed)
    }
    public static func companiesThatCanUse(_ s: GameState, sector: String, product: String, data: GameData) -> [(company: Company, effect: StartupProducts.Effect)] {
        s.companies.filter { $0.status == .open || $0.status == .setup }.compactMap { c in
            guard let bd = data.catalog[c.type], let x = StartupProducts.effect(sector: sector, product: product, trade: bd) else { return nil }
            return (c, x)
        }
    }

    public enum FoundResult: Equatable { case ok(Int), notEnoughMoney(Double), unknownSector }

    @discardableResult
    public static func found(_ s: inout GameState, name: String?, sector: String, product: String, model: String, who: String, seedMultiple: Double,
                             data: GameData, context fc: FinanceContext) -> FoundResult {
        guard let d = StartupProducts.sector(sector) else { return .unknownSector }
        let cur = fc.homeCurrency(s)
        let seed = cur.scaledPrice(d.seed) * seedMultiple
        let c = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode)
        let fee = c.registrationFee
        if Payments.liquid(s) < seed + fee { return .notEnoughMoney(seed + fee) }
        let rec = Funding.record(s)
        var nm = (name ?? "").trimmingCharacters(in: .whitespaces)
        if nm.isEmpty {
            let root = (c.companyNameStarts.isEmpty ? "Nova" : s.random.pick(c.companyNameStarts)).filter { $0.isLetter }
            nm = String(root.prefix(5)) + s.random.pick(["ly", " Labs", "io", " Tech"])
        }
        guard let id = SpecialFamilies.blankCompany(&s, tradeID: StartupModel.tradeID, country: c, cityID: s.player.cityID, name: nm, size: 1, data: data),
              let i = s.companyIndex(id) else { return .unknownSector }
        s.companies[i].status = .open
        s.companies[i].openedWeek = s.week
        s.companies[i].ownerHours = 0
        Payments.recordInvestment(&s, companyID: id, amount: seed)
        Payments.playerPays(&s, fee, label: "Registration of \(nm)", companyID: id)
        s.companies[i].set("cap", .object(["total": .number(Double(CapTable.initialShares)), "me": .number(Double(CapTable.initialShares))]))
        let wanted = who == "c4" ? 4 : who == "c2" ? 2 : 0
        var hired = 0
        for _ in 0..<wanted {
            guard let co = s.company(id) else { break }
            let payroll: Double = s.staff(of: co).reduce(0.0) { $0 + $1.monthlyWage }
            let next: Double = Hiring.marketWage(role: "dev", company: co, state: s, data: data)
            if s.cash < (payroll + next) * 1.12 * 3 { break }
            let cands = Hiring.search(role: "dev", company: co, mode: .network, faces: false, state: &s, data: data)
            if AutoHire.hireWorker(role: "dev", companyID: id, candidates: cands, state: &s, data: data) != nil { hired += 1 } else { break }
        }
        var support = 0
        if let co = s.company(id) {
            let payroll: Double = s.staff(of: co).reduce(0.0) { $0 + $1.monthlyWage }
            let next: Double = Hiring.marketWage(role: "ittech", company: co, state: s, data: data)
            if s.cash >= (payroll + next) * 1.12 * 3 {
                let cands = Hiring.search(role: "ittech", company: co, mode: .network, faces: false, state: &s, data: data)
                if AutoHire.hireWorker(role: "ittech", companyID: id, candidates: cands, state: &s, data: data) != nil { support = 1 }
            }
        }
        let selfH = who == "self" && d.canBuildYourself ? freeHours(s) : 0
        let q0 = clamp(s.random.range(0.25, 0.7) + Double(rec.exits) * 0.05 - Double(rec.fails) * 0.02, 0.1, 0.92)
        let price: Double = listPrice(sector, model: model, cur)
        let f: JSONValue = .object([
            "id": .number(Double(id)), "cid": .number(Double(id)), "name": .string(nm), "sec": .string(sector), "secn": .string(StartupProducts.productName(sector: sector, product: product)),
            "ck": .number(Double(d.capitalNeed)), "stage": 0, "pct": 100, "val": .number(seed), "in": .number(seed), "q": .number(q0), "q0": .number(q0), "tr": 0.05,
            "w0": .number(Double(s.week)), "st": "live", "wantTeam": .number(Double(wanted)), "hiredTeam": .number(Double(hired)), "support": .number(Double(support)),
            "sw16": .object(["cat": .string(sector), "prod": .string(product), "model": .string(model), "devs": .number(Double(hired)), "selfH": .number(selfH), "prog": 0,
                             "phase": "build", "cust": 0, "revW": 0, "int": 0, "use": .array([]), "deals": .array([]), "price": .number(price),
                             "list": .number(price)]),
        ])
        s.rest[StateKey.foundedStartups] = .array((s.rest[StateKey.foundedStartups]?.array ?? []) + [f])
        s.note("\(nm) is founded as a company of yours.", tone: "good", companyID: id)
        return .ok(id)
    }

    public enum LaunchResult: Equatable { case ok, notReady, badPrice }

    @discardableResult
    public static func launch(_ s: inout GameState, startupID: Int, price: Double) -> LaunchResult {
        guard let k = index(s, startupID), let f = s.rest[StateKey.foundedStartups]?.array[k], f["sw16"]["phase"].string == "ready" else { return .notReady }
        guard price > 0 else { return .badPrice }
        edit(&s, startupID) { $0["sw16"]["phase"] = "live"; $0["sw16"]["price"] = .number(price) }
        s.note("\(f["name"].string) is launched.", tone: "good", companyID: startupID)
        s.news("\(f["name"].string) launches.", tone: "good")
        return .ok
    }

    @discardableResult
    public static func setPrice(_ s: inout GameState, startupID: Int, price: Double) -> Bool {
        guard price > 0, let k = index(s, startupID), let f = s.rest[StateKey.foundedStartups]?.array[k], ["live", "ready"].contains(f["sw16"]["phase"].string) else { return false }
        edit(&s, startupID) { $0["sw16"]["price"] = .number(price) }
        return true
    }

    public static func launchPreview(_ s: GameState, startupID: Int, price: Double, data: GameData, context fc: FinanceContext) -> StartupModel.Funnel? {
        guard let f = (s.rest[StateKey.foundedStartups]?.array ?? []).first(where: { $0["id"].int == startupID }), let co = s.company(startupID),
              let d = StartupProducts.sector(f["sw16"]["cat"].string) else { return nil }
        let cur = fc.currency(co.countryCode, s)
        let q = StartupModel.quality(s, co, base: f["q0"].double)
        return StartupModel.expectedFunnel(s, co, sector: d, model: f["sw16"]["model"].string, price: price, awareness: co.awareness, customers: f["sw16"]["cust"].double, quality: q, currency: cur)
    }

    @discardableResult
    public static func shutDown(_ s: inout GameState, startupID: Int) -> Bool {
        guard let i = s.companyIndex(startupID), s.companies[i].status.isLive else { return false }
        s.endContracts(ofBusiness: startupID)
        s.releaseEquipmentAndVehicles(of: startupID)
        s.idleOwnedBuildings(of: startupID)
        s.endLeasedBuildings(of: startupID)
        s.companies[i].status = .sold
        edit(&s, startupID) { $0["st"] = "failed" }
        Funding.bump(&s, "fails")
        return true
    }

    public static func setBuilders(_ s: inout GameState, startupID: Int, delta: Int, data: GameData) {
        guard s.company(startupID) != nil else { return }
        if delta > 0 {
            for _ in 0..<delta {
                guard let co = s.company(startupID) else { return }
                var tries = 0
                while tries < 4 {
                    tries += 1
                    let cands = Hiring.search(role: "dev", company: co, mode: .network, faces: false, state: &s, data: data)
                    if AutoHire.hireWorker(role: "dev", companyID: startupID, candidates: cands, state: &s, data: data) != nil { break }
                }
            }
        } else if delta < 0 {
            for _ in 0..<(-delta) {
                guard let co = s.company(startupID), let m = s.staff(of: co).filter({ $0.role == "dev" }).max(by: { $0.hiredWeek < $1.hiredWeek }) else { return }
                _ = Dismissal.dismiss(&s, companyID: startupID, staffID: m.id, reason: .redundancy, data: data)
            }
        }
    }
    @discardableResult
    public static func toggleOwnerHours(_ s: inout GameState, startupID: Int) -> Bool {
        guard let k = index(s, startupID), let f = s.rest[StateKey.foundedStartups]?.array[k], !f["sw16"].isNull else { return false }
        if f["sw16"]["selfH"].double > 0 { edit(&s, startupID) { $0["sw16"]["selfH"] = 0 }; return true }
        let left = freeHours(s)
        guard left >= 5, StartupProducts.sector(f["sw16"]["cat"].string)?.canBuildYourself == true else { return false }
        edit(&s, startupID) { $0["sw16"]["selfH"] = .number(left) }
        return true
    }
    @discardableResult
    public static func toggleUse(_ s: inout GameState, startupID: Int, companyID: Int) -> Bool {
        guard let k = index(s, startupID), let f = s.rest[StateKey.foundedStartups]?.array[k], !f["sw16"].isNull, f["sw16"]["phase"].string != "build" else { return false }
        edit(&s, startupID) { f in
            var u = f["sw16"]["use"].array
            if let n = u.firstIndex(where: { $0.int == companyID }) { u.remove(at: n) } else { u.append(.number(Double(companyID))) }
            f["sw16"]["use"] = .array(u)
        }
        return true
    }
    public static func setInternalPrice(_ s: inout GameState, startupID: Int, percent: Double) {
        edit(&s, startupID) { if !$0["sw16"].isNull { $0["sw16"]["int"] = .number(min(100, max(0, percent))) } }
    }

    public struct RivalTarget: Identifiable, Equatable {
        public var id: Int
        public var marketKey: String
        public var name: String, owner: String
        public var relationship: Double
        public var waitWeeks: Int
        public var alreadyCustomer: Bool
        public var odds: Double
    }
    static func trust(_ rel: Double) -> Double { clamp((rel - 45) / 45, 0, 1) }
    public static func rivalTargets(_ s: GameState, startupID: Int, data: GameData) -> [RivalTarget] {
        guard let raw = (s.rest[StateKey.foundedStartups]?.array ?? []).first(where: { $0["id"].int == startupID }), raw["st"].string == "live", let p = product(raw["sw16"]), p.ready else { return [] }
        var seen = Set<Int>(), out: [RivalTarget] = []
        for c in s.companies where c.status == .open {
            guard let bd = data.catalog[c.type], bd.family != "club" else { continue }
            if p.sector != "saas", StartupProducts.effect(sector: p.sector, product: p.product, trade: bd) == nil { continue }
            let key = c.type + "|" + c.cityID
            for r in s.rest[StateKey.cityMarkets]?[key]["riv"].array ?? [] where !seen.contains(r["id"].int) {
                seen.insert(r["id"].int)
                let wait = r["p17"][String(startupID)].isNull ? 0 : max(0, 8 - (s.week - r["p17"][String(startupID)].int))
                let rel = r["rel"].double, t = trust(rel)
                let odds = t * 0.92 + (1 - t) * clamp(raw["q"].double * 0.85 - 0.12 - (p.phase == "beta" ? 0.15 : 0), 0.03, 0.85)
                out.append(RivalTarget(id: r["id"].int, marketKey: key, name: r["name"].string, owner: r["owner"].string, relationship: rel, waitWeeks: wait,
                                       alreadyCustomer: raw["sw16"]["deals"].array.contains { $0["rid"].int == r["id"].int }, odds: odds))
            }
        }
        return Array(out.sorted { $0.relationship > $1.relationship }.prefix(10))
    }
    @discardableResult
    public static func pitchToRival(_ s: inout GameState, startupID: Int, rivalID: Int, data: GameData) -> Bool? {
        guard let t = rivalTargets(s, startupID: startupID, data: data).first(where: { $0.id == rivalID }), t.waitWeeks == 0, !t.alreadyCustomer,
              var mk = s.rest[StateKey.cityMarkets], var riv = mk[t.marketKey]["riv"].array.first(where: { $0["id"].int == rivalID }),
              let n = mk[t.marketKey]["riv"].array.firstIndex(where: { $0["id"].int == rivalID }), let k = index(s, startupID) else { return nil }
        var p17 = riv["p17"]; p17[String(startupID)] = .number(Double(s.week)); riv["p17"] = p17
        let f = s.rest[StateKey.foundedStartups]!.array[k]
        let tr = trust(riv["rel"].double)
        let ok = s.random.chance(t.odds)
        if ok {
            let cnt = max(1, Int(saturating: (1 + (riv["size"].isNull ? 1 : riv["size"].double) * 3).rounded()))
            riv["rel"] = .number(min(100, riv["rel"].double + 3))
            let chk = tr > 0.6 && f["q"].double < 0.45 ? s.week + s.random.int(6, 10) : 0
            let wk = Double(s.week)
            edit(&s, startupID) { f in
                f["sw16"]["cust"] = .number(f["sw16"]["cust"].double + Double(cnt))
                f["sw16"]["deals"] = .array(f["sw16"]["deals"].array + [.object(["rid": .number(Double(rivalID)), "n": .number(Double(cnt)), "w": .number(wk), "chk": .number(Double(chk)), "mk": .string(t.marketKey)])])
            }
            s.addMessage(from: riv["owner"].string.isEmpty ? riv["name"].string : riv["owner"].string, title: "\(riv["name"].string) buys \(f["name"].string)",
                         body: tr > 0.6 ? "\"I trust you. If you built it, we will use it.\"" : "\"We tried it and it does what we need. Count us in.\"", tone: "good")
        } else if tr < 0.3, s.random.chance(0.3) { riv["rel"] = .number(max(0, riv["rel"].double - 2)) }
        var arr = mk[t.marketKey]["riv"].array; arr[n] = riv
        mk[t.marketKey]["riv"] = .array(arr)
        s.rest[StateKey.cityMarkets] = mk
        return ok
    }

    static func migrateLegacy(_ s: inout GameState, data: GameData) {
        guard var list = s.rest[StateKey.foundedStartups]?.array else { return }
        var changed = false
        for k in list.indices where list[k]["cid"].isNull && list[k]["st"].string == "live" {
            var f = list[k]
            let c = data.countries.resolve(s.homeCountryCode, orHome: s.homeCountryCode)
            guard let id = SpecialFamilies.blankCompany(&s, tradeID: StartupModel.tradeID, country: c, cityID: s.player.cityID, name: f["name"].string, size: 1, data: data),
                  let i = s.companyIndex(id) else { continue }
            s.companies[i].status = .open
            s.companies[i].openedWeek = s.week
            s.companies[i].ownerHours = 0
            s.companies[i].injectedCapital = f["in"].double
            s.companies[i].ownership = clamp(f["pct"].double, 0.01, 100)
            s.companies[i].set("cap", .null)
            CapTable.normalise(&s, i)
            var hired = 0
            for _ in 0..<max(0, f["sw16"]["devs"].int) {
                let cands = Hiring.search(role: "dev", company: s.companies[i], mode: .network, faces: false, state: &s, data: data)
                if AutoHire.hireWorker(role: "dev", companyID: id, candidates: cands, state: &s, data: data) != nil { hired += 1 }
            }
            f["id"] = .number(Double(id)); f["cid"] = .number(Double(id)); f["q0"] = f["q"]; f["wantTeam"] = f["sw16"]["devs"]; f["hiredTeam"] = .number(Double(hired))
            list[k] = f
            changed = true
        }
        if changed { s.rest[StateKey.foundedStartups] = .array(list) }
    }

    public static func weekly(_ s: inout GameState, data: GameData, context fc: FinanceContext) {
        s.rest["deals_su"] = nil
        s.rest["deals_suW"] = nil
        migrateLegacy(&s, data: data)
        guard var list = s.rest[StateKey.foundedStartups]?.array, !list.isEmpty else { return }
        for k in list.indices where list[k]["st"].string == "live" {
            var f = list[k]
            guard let co = s.company(f["cid"].int) else { f["st"] = "failed"; list[k] = f; continue }
            if co.status == .bust {
                f["st"] = "failed"; f["val"] = 0
                Funding.bump(&s, "fails")
                s.news("Startup \(co.name) shuts down.", tone: "n", companyID: co.id)
                list[k] = f; continue
            }
            if co.status == .sold {
                f["st"] = "exit"; f["val"] = 0
                Funding.bump(&s, "exits")
                list[k] = f; continue
            }
            f["val"] = .number(Valuation.companyValue(co, state: s, trades: data.catalog))
            f["pct"] = .number(co.ownership)
            f["in"] = .number(co.injectedCapital)
            f["sw16"]["devs"] = .number(Double(StartupModel.developers(s, co)))
            f["stage"] = .number(Double(stageIndex(f)))
            if !f["sw16"].isNull && f["sw16"]["list"].isNull {
                f["sw16"]["list"] = .number(listPrice(f["sw16"]["cat"].string, model: f["sw16"]["model"].string, fc.currency(co.countryCode, s)))
            }
            let payroll = s.staff(of: co).reduce(0.0) { $0 + $1.monthlyWage * $1.partTimeShare } * 12 / 52 * 1.12
            let net = payroll + fc.weeklyCost(co, s) - f["sw16"]["revW"].double
            let runway = CompanyFigures.runwayWeeks(cash: s.cash, weeklyLoss: max(0, net))
            if let r = runway, r < 6, !f["warn"].bool {
                f["warn"] = 1
                s.addMessage(from: co.name, title: "\(co.name) has about \(Int(r)) weeks of money left",
                             body: "Raise a round or put in more money, cut costs, or the company runs out of cash.", companyID: co.id, tone: "bad")
            } else if (runway ?? 99) >= 10 { f["warn"] = 0 }
            list[k] = f
        }
        s.rest[StateKey.foundedStartups] = .array(list)
        for k in list.indices where list[k]["st"].string == "live" && !list[k]["sw16"].isNull {
            for d in list[k]["sw16"]["deals"].array where d["chk"].int != 0 && s.week >= d["chk"].int {
                guard var mk = s.rest[StateKey.cityMarkets], let key = Optional(d["mk"].string), !mk[key].isNull, var arr = Optional(mk[key]["riv"].array),
                      let n = arr.firstIndex(where: { $0["id"].int == d["rid"].int }) else { continue }
                if s.random.chance(0.6) {
                    arr[n]["rel"] = .number(max(0, arr[n]["rel"].double - 12))
                    mk[key]["riv"] = .array(arr); s.rest[StateKey.cityMarkets] = mk
                    edit(&s, list[k]["id"].int) { $0["sw16"]["cust"] = .number(max(0, $0["sw16"]["cust"].double - d["n"].double)) }
                    s.note("\(arr[n]["name"].string) dropped \(list[k]["name"].string): it did not work well for them. They are less friendly now.", tone: "bad")
                }
                edit(&s, list[k]["id"].int) { f in f["sw16"]["deals"] = .array(f["sw16"]["deals"].array.map { x in var y = x; if y["rid"].int == d["rid"].int { y["chk"] = 0 }; return y }) }
            }
        }
    }
}
