import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    static func bottleneckProposal(_ s: GameState, _ co: Company, _ bd: Trade, data: GameData) -> Proposal? {
        let w = World(state: s, data: data)
        guard let bot = CapacityModel.compute(co, bd, w).bottleneck else { return nil }
        let key = bot.key.split(separator: ":").last.map(String.init) ?? ""
        switch bot.kind {
        case .staff: return nil
        case .equip:
            guard let e = bd.equipment.first(where: { $0.id == key }) else { return nil }
            return Proposal(kind: e.vehicleModels == nil ? "eq" : "veh", cost: CompanySetup.equipmentPrice(e, company: co, w), id: key)
        case .space:
            let prem = w.state.premises(of: co)
            guard dutyKept(co, "prem"), let kind = prem.kind, let P = data.catalog.tables.premises[kind], let city = w.city(co) else { return nil }
            return Proposal(kind: "space", cost: P.rentPerM2Year * city.rent * prem.squareMetres * 0.25 / 12 * w.inflationIndex)
        case .gate: return nil
        }
    }

    static let salesKeptFromDemand = 0.8

    static func ticket(_ co: Company, _ bd: Trade) -> Double { co.lastWeek.units > 0 ? co.lastWeek.revenue / co.lastWeek.units : bd.ticket }

    static func unmetSales(_ co: Company, _ bd: Trade, units: Double) -> Double { ticket(co, bd) * units * salesKeptFromDemand }

    static func spaceExtension(_ s: GameState, _ co: Company, data: GameData) -> (squareMetres: Double, cost: Double, monthlyRent: Double)? {
        let w = World(state: s, data: data)
        let prem = s.premises(of: co)
        guard let kind = prem.kind, let P = data.catalog.tables.premises[kind], let city = w.city(co) else { return nil }
        let add = jsRound(prem.squareMetres * 0.25)
        if prem.owned { return (add, add * P.pricePerM2 * city.rent, 0) }
        let rent = P.rentPerM2Year * city.rent * prem.squareMetres * 0.25 / 12 * w.inflationIndex
        return (add, rent * 0.5, rent)
    }

    public static func dutyKept(_ co: Company, _ k: String) -> Bool { co.value("duty56")[k].isNull || co.value("duty56")[k].double != 0 }
    public static func setManagerDuty(_ s: inout GameState, companyID: Int, duty: String, manager: Bool) {
        guard let i = s.companyIndex(companyID) else { return }
        var d = s.companies[i].value("duty56"); if d.isNull { d = .object([:]) }
        d[duty] = .number(manager ? 1 : 0)
        s.companies[i].set("duty56", d)
    }

    static func dutyAllows(_ n: Person, _ kind: String) -> Bool {
        let k = n.value("k11")
        guard k["post"].string.hasPrefix("mgr@") else { return true }
        let need = kind == "hire" ? "hire" : ["eq", "veh", "space"].contains(kind) ? "buy" : nil
        guard let nd = need else { return true }
        return k["duties"].array.contains { $0.string == nd }
    }

    static let legacyProposalKinds: Set<String> = ["hire", "seas"]

    static func retireLegacyProposals(_ s: inout GameState, companyID: Int? = nil) {
        for i in s.messages.indices where s.messages[i].status == "open" && (companyID == nil || s.messages[i].companyID == companyID!) {
            guard ["prop", "mprop"].contains(s.messages[i].actionID), legacyProposalKinds.contains(s.messages[i].value("data")["t"].string) else { continue }
            s.messages[i].status = "done"
        }
    }

    @discardableResult
    static func buyForProposal(_ s: inout GameState, _ ci: Int, _ dp: Proposal, _ n: Person, data: GameData) -> Bool {
        let co = s.companies[ci]
        let w = World(state: s, data: data)
        let reason = demandReason(co)
        let before = s
        func gain(_ after: GameState) -> Double? { WeekEstimate.gain(from: before, to: after, companyID: co.id, data: data) }
        let name = data.catalog[co.type]?.equipment.first { $0.id == dp.id }?.name ?? "equipment"
        switch dp.kind {
        case "eq":
            let r = CompanySetup.buyEquipment(&s, companyID: co.id, equipmentID: dp.id, quantity: Double(dp.qty), data: data)
            if r {
                s.note("\(n.name) bought equipment for \(co.name).", tone: "n", companyID: co.id)
                recordAction(&s, companyIndex: ci, kind: "equipment", title: dp.qty > 1 ? "Bought \(dp.qty) x \(name)" : "Bought \(name)", amount: dp.cost, reason: reason, gain: gain(s))
            }
            else if s.week - co.value(CompanyKey.flags)["cashAsk"].int > 8 || co.value(CompanyKey.flags)["cashAsk"].isNull {
                var f = s.companies[ci].value(CompanyKey.flags); f["cashAsk"] = .number(Double(s.week)); s.companies[ci].set(CompanyKey.flags, f)
                s.addMessage(kind: "info", from: n.name, title: "Could not buy equipment", body: "I could not buy the equipment for \(co.name): you do not have enough cash. I will wait.", companyID: co.id, tone: "bad", status: "done")
            }
            return r
        case "veh":
            if CompanySetup.buyEquipment(&s, companyID: co.id, equipmentID: dp.id, quantity: 1, data: data) {
                s.note("\(n.name) bought a vehicle for \(co.name).", tone: "n", companyID: co.id)
                recordAction(&s, companyIndex: ci, kind: "equipment", title: "Added a vehicle", amount: dp.cost, reason: reason, gain: gain(s))
                return true
            }
        case "space":
            let prem = s.premises(of: co)
            guard let extra = spaceExtension(s, co, data: data) else { return false }
            if let building = prem.building, s.isFrozen(building) { return false }
            let add = extra.squareMetres
            s.setPremisesSquareMetres(prem.squareMetres + add, ofBusiness: co.id)
            if prem.owned {
                let dv = extra.cost
                Payments.companyPays(&s, companyID: co.id, amount: dv, category: nil, label: "Extension of the premises")
                s.setPremisesValue(prem.value + dv, ofBusiness: co.id)
            } else { Payments.companyPays(&s, companyID: co.id, amount: dp.cost * 0.5, category: "oth", label: "Fit-out of the extra space") }
            s.note("\(n.name) expanded the premises of \(co.name) by \(Int(add)) m2.", tone: "n", companyID: co.id)
            recordAction(&s, companyIndex: ci, kind: "equipment", title: "Took \(Int(add)) m2 more space", amount: dp.cost, reason: reason, gain: gain(s))
            return true
        default: break
        }
        return false
    }

    public struct ManagerProposal: Equatable, Sendable {
        public var kind: String
        public var title: String
        public var why: String
        public var role: String
        public var id: String
        public var addedCost: Double
        public var addedRevenue: Double
        public var once: Double
    }

    public static func managerProposals(_ s: inout GameState, companyID: Int, data: GameData) -> [ManagerProposal] {
        guard let ci = s.companyIndex(companyID), let bd = data.catalog[s.companies[ci].type] else { return [] }
        let co = s.companies[ci]
        let w = World(state: s, data: data)
        let q = quality(co, bd, people: s.people)
        let lw = co.lastWeek
        let units = lw.units, rev = lw.revenue, util = lw.utilization
        let D = lw.demand, cap = lw.capacity
        let cur = w.currency(co)
        var out: [ManagerProposal] = []
        if util > 0.85 && PriceMoves.canStep(co, bd, up: true) { out.append(ManagerProposal(kind: "price_up", title: "Raise prices one step", why: "We are nearly fully booked, so a higher price costs us few customers.", role: "", id: "", addedCost: 0, addedRevenue: rev * (PriceMoves.stepUpFactor * 0.97 - 1), once: 0)) }
        if util < 0.6 && PriceMoves.canStep(co, bd, up: false) && units > 0 { out.append(ManagerProposal(kind: "price_down", title: "Lower prices one step", why: "We have free capacity. A lower price fills it.", role: "", id: "", addedCost: 0, addedRevenue: rev * (PriceMoves.stepDownFactor * 1.1 - 1), once: 0)) }
        if co.awareness < 70, FranchiseStandards.campaignRefusal(co, channel: bd.audience > 0.5 ? "google" : "meta") == nil {
            let ch = bd.audience > 0.5 ? "google" : "meta"
            let cur0 = co.value(CompanyKey.marketing)[ch]["b"].double
            let steps: [Double] = marketingSteps(ch, cur)
            if let nx = steps.first(where: { $0 > cur0 }) {
                out.append(ManagerProposal(kind: "mkt_more", title: "Spend more on \(ch == "google" ? "search" : "social") ads", why: "We are not known enough locally. More people need to hear about us.", role: "", id: "",
                                           addedCost: nx - cur0, addedRevenue: (nx - cur0) * (1.1 + (70 - co.awareness) / 60) * (util < 0.9 ? 1 : 0.4), once: 0))
            }
        }
        if util < 0.5 && s.staff(of: co).count > 1, let weak = s.staff(of: co).min(by: { (s.people[$0.id]?.skill ?? 0) < (s.people[$1.id]?.skill ?? 0) }) {
            out.append(ManagerProposal(kind: "cut", title: "Let one person go", why: "We have more people than work right now.", role: "", id: "", addedCost: -weak.monthlyWage * 1.14 * 12 / 52, addedRevenue: -rev * 0.04, once: 0))
        }
        if util > 0.9, let p = bottleneckProposal(s, co, bd, data: data), p.kind == "eq", let e = bd.equipment.first(where: { $0.id == p.id }) {
            out.append(ManagerProposal(kind: "eq", title: "Buy \(e.name)", why: "It is our bottleneck right now.", role: "", id: p.id, addedCost: 0, addedRevenue: unmetSales(co, bd, units: max(1, D - cap)), once: p.cost))
        }
        let dir = OwnerMeetings.directive(co)
        var scored: [(ManagerProposal, Double)] = out.map { x in
            let lean = dir.map { OwnerMeetings.bias(directive: $0, kind: x.kind) * max(abs(x.addedRevenue - x.addedCost), rev * 0.05) } ?? 0
            return (x, x.addedRevenue - x.addedCost - x.once / 26 + s.random.gauss() * abs(x.addedRevenue - x.addedCost + 1) * 0.6 * (1 - q) + lean)
        }
        scored.sort { $0.1 > $1.1 }
        return scored.prefix(3).map { $0.0 }
    }
    static func marketingSteps(_ ch: String, _ cur: Currency) -> [Double] {
        (ch == "google" ? [500, 1500, 3000, 7000, 15000] : [300, 1000, 2500, 5000, 10000]).map { cur.scaledPrice($0) }
    }

    @discardableResult
    public static func meetForProposals(_ s: inout GameState, companyID: Int, data: GameData) -> Int? {
        guard let ci = s.companyIndex(companyID), let mid = s.companies[ci].managerID, let n = s.people[mid] else { return nil }
        let co0 = s.companies[ci]
        if !co0.value(CompanyKey.lastMeetingWeek).isNull && Double(s.week) - co0.num(CompanyKey.lastMeetingWeek) < 3 { return nil }
        let props = managerProposals(&s, companyID: companyID, data: data)
        s.companies[ci].set(CompanyKey.lastMeetingWeek, s.week)
        s.companies[ci].set(CompanyKey.mood, min(100, mood(co0) + 3))
        let cur = World(state: s, data: data).currency(co0)
        if props.isEmpty {
            s.addMessage(kind: "info", from: n.name, title: "Meeting: \(co0.name)", body: "Things run well. I do not see anything worth changing right now.", companyID: companyID, tone: "n", status: "done")
        }
        let first = firstName(n.name)
        for x in props {
            s.postEvent(kind: "ask", from: n.name, title: x.title, body: x.why + "\nAdded cost " + (x.once > 0 ? "\(cur.amount(x.once)) once" : "\(cur.amount(x.addedCost))/wk") + ", added revenue about \(cur.amount(x.addedRevenue))/wk.",
                         companyID: companyID, tone: "n", status: "open",
                         options: [.option("Approve"), .option("Let \(first) decide"), .option("Not now")], action: "mprop",
                         data: .object(["t": .string(x.kind), "role": .string(x.role), "id": .string(x.id), "cost": .number(x.once > 0 ? x.once : x.addedCost * 52), "cw": .number(x.addedCost), "rw": .number(x.addedRevenue), "title": .string(x.title)]),
                         expiresWeek: s.week + 2)
        }
        return props.count
    }

    static func answerProposal(_ s: inout GameState, message m: Message, option idx: Int, data: GameData, marketing: MarketingTables) {
        guard idx != 2, !legacyProposalKinds.contains(m.value("data")["t"].string), let ci = s.companyIndex(m.companyID), let mid = s.companies[ci].managerID, let n = s.people[mid], let bd = data.catalog[s.companies[ci].type] else { return }
        let d = m.value("data")
        let q = quality(s.companies[ci], bd, people: s.people)
        if idx == 1 && !(d["rw"].double - d["cw"].double > 0 && s.random.chance(0.55 + q * 0.4)) {
            s.note("\(n.name) decided against: \(d["title"].string).", tone: "n", companyID: m.companyID); return
        }
        let kind = d["t"].string
        let dp = Proposal(kind: kind, role: d["role"].string, cost: d["cost"].double, id: d["id"].string)
        if ["eq", "cut"].contains(kind) { exec(&s, ci, dp, n, q, data: data); return }
        let keys = ["price_up": "price_up", "price_down": "price_down", "mkt_more": "mkt_more", "quality": "quality", "save": "save"]
        if let k = keys[kind], let said = ask(&s, companyID: m.companyID, key: k, data: data, marketing: marketing) { s.note("\(n.name): \(said)", tone: "n", companyID: m.companyID) }
    }

    public static func setManagerProfitBonus(_ s: inout GameState, companyID: Int, share: Double) {
        guard let i = s.companyIndex(companyID), s.companies[i].managerID != nil else { return }
        s.setManagerProfitShare(clamp(share, 0, 0.3), ofBusiness: s.companies[i].id)
    }

    static let homeTrades: Set<String> = ["plumber", "electrician", "construction", "mktg", "webdev", "acctfirm", "law", "cleaning", "estate", "engcons", "event", "drivsk", "staffing"]
    static func managerRentsPlace(_ s: inout GameState, companyIndex ci: Int, data: GameData) {
        let co = s.companies[ci]
        guard co.status == .open, let mid = co.managerID, let n = s.people[mid], homeTrades.contains(co.type), !s.premises(of: co).hasPlace, !s.staff(of: co).isEmpty,
              let bd = data.catalog[co.type], let listing = CompanySetup.listings(for: co, bd, World(state: s, data: data)).first else { return }
        guard CompanySetup.setPremises(&s, companyID: co.id, listing: listing, data: data) == .ok else { return }
        s.note("\(n.name) rented a small office of \(Int(listing.squareMetres)) m² for \(co.name): staff need somewhere to work.", tone: "n", companyID: co.id)
    }
}
