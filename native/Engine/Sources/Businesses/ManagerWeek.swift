import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    public static func weekly(_ s: inout GameState, companyIndex ci: Int, _ bd: Trade, data: GameData, revenue rev: Double, utilisation util: Double, demand D: Double, capacity cap: Double, marketing: MarketingTables? = nil) {
        noticeWeek(&s, companyIndex: ci, data: data)
        assistantWeek(&s, companyIndex: ci, data: data)
        retireLegacyProposals(&s, companyID: s.companies[ci].id)
        let co = s.companies[ci]
        guard let mid = co.managerID, let n = s.people[mid] else { return }
        let q = quality(co, bd, people: s.people)
        s.companies[ci].set("mgrQ", q)
        var fl = co.value(CompanyKey.flags)
        fl["mgrCool"] = .number(max(0, fl["mgrCool"].double - 1))
        s.companies[ci].set(CompanyKey.flags, fl)
        let ethic = n.value("stats")["ethic"].double
        if ethic < 45 && s.random.chance(0.004 * (1 - ethic / 100)) {
            let steal = jsRound(rev * s.random.range(0.01, 0.04))
            Payments.companyPays(&s, companyID: co.id, amount: steal, category: "loss", label: "Unexplained expense")
            var f2 = s.companies[ci].value(CompanyKey.flags); f2["fraud"] = .number(f2["fraud"].double + steal); s.companies[ci].set(CompanyKey.flags, f2)
            if s.random.chance(0.35) { s.note("An audit flags unexplained expenses at \(co.name). Check your manager.", tone: "bad", companyID: co.id) }
        }
        let started = co.value(CompanyKey.managerStartWeek).isNull ? 0 : co.int(CompanyKey.managerStartWeek)
        let cur = World(state: s, data: data).currency(co)
        if (s.week - started) % 52 == 51 && s.random.chance(0.7) {
            let pct = q > 0.7 ? 0.08 : q < 0.4 ? 0.04 : 0.06
            let ask = cur.roundedStep(s.managerWage(ofBusiness: co.id) * pct, about: 100)
            var request = ContractTalk.Talk(opener: .employee, proposal: ContractTalk.Proposal(.payRise, amount: pct), week: s.week)
            request.ask = pct; request.reason = "A year in the role."
            let raiseSay = ManagerVoice.say(&s, companyIndex: ci, manager: n, bd: bd, situation: .raise, vars: ["up": cur.amount(ask), "pct": "\(Figures.percent(pct, decimals: 0))"])
            ContractTalk.store(request, &s, personID: mid)
            s.postEvent(kind: "ask", from: n.name, title: "\(n.name) asks for a raise at \(co.name)", body: raiseSay,
                         companyID: co.id, tone: "n", status: "open",
                         options: [.option("Grant the raise", "+\(cur.amount(ask))/month"), .option("Delay \(ContractTalk.delayWeeks) weeks", "If you do not answer, they feel turned down."), .option("Decline", "They may leave")],
                         action: "mgrraise", data: .object(["ask": .number(ask), "npc": .number(Double(mid))]), expiresWeek: s.week + 3)
        }
        if s.companies[ci].value(CompanyKey.managerNotice).isNull && mood(s.companies[ci]) < 25 && s.random.chance(0.02) {
            resign(&s, companyIndex: ci, why: "I have not felt valued here for a long time")
        }
        rivalOffer(&s, companyIndex: ci, data: data)
        staffWork(&s, ci, bd, n, q, data: data, revenue: rev)
        serviceWork(&s, ci, bd, data: data)
        PremisesProposals.managerWeek(&s, ci, n, data: data)
        ManagerStore.week(&s, ci, manager: n, quality: q, bd, utilisation: util, data: data, tables: marketing)
        ManagerVoice.digestWeek(&s, companyIndex: ci, manager: n, bd: bd, utilisation: util)
        guard s.week % 3 == 0, s.companies[ci].value(CompanyKey.flags)["mgrCool"].double <= 0 else { return }
        if let dp = decideProposal(s, ci, bd, data: data, quality: q, utilisation: util, demand: D, capacity: cap) { propose(&s, ci, dp, n, q, data: data) }
    }

    static let servicesKey = "mgrSvc"

    public static func ordersServices(_ co: Company) -> Bool { co.value(servicesKey).bool }

    public static func setOrdersServices(_ s: inout GameState, companyID: Int, on: Bool) {
        guard let ci = s.companyIndex(companyID) else { return }
        s.companies[ci].set(servicesKey, .bool(on))
    }

    static func serviceWork(_ s: inout GameState, _ ci: Int, _ bd: Trade, data: GameData) {
        guard ordersServices(s.companies[ci]) else { return }
        let id = s.companies[ci].id
        let cur = World(state: s, data: data).currency(s.companies[ci])
        for o in EquipmentMarket.owned(s, companyID: id, data: data) where o.serviceCost > 0 && o.subscription == nil && o.licence == nil {
            guard o.units.contains(where: { $0.daysInRepair == 0 && $0.seenCondition < EquipmentMarket.careCondition }) else { continue }
            let co = s.companies[ci]
            if asksFirst(co, kind: "service") {
                askOwner(&s, companyIndex: ci, kind: "service", id: o.equipmentID, cost: o.serviceCost, title: "Service the \(o.name.lowercased()) at \(co.name)", reason: "it is worn", data: data)
                continue
            }
            if authority(of: co) != .fullTrust && o.serviceCost > budgetLeft(of: co, s, data: data) + 1e-9 { continue }
            let before = s
            let avoided = WeekEstimate.repairsAvoided(s, companyID: id, equipmentID: o.equipmentID, data: data)
            guard s.cash - o.serviceCost - max(0, TaxBills.owed(s) - TaxBills.billDue(s)) >= GoodsFlow.committedCash(s, data: data, weeks: guardWeeks),
                  EquipmentMarket.serviceAll(&s, companyID: id, equipmentID: o.equipmentID, data: data) == .ok else { continue }
            recordAction(&s, companyIndex: ci, kind: "service", title: "Had the \(o.name.lowercased()) serviced for \(cur.amount(o.serviceCost))", amount: o.serviceCost, reason: "it was worn",
                         gain: WeekEstimate.gain(from: before, to: s, companyID: id, data: data).map { $0 + avoided })
        }
    }

    static func weekCost(_ s: GameState, _ co: Company, data: GameData) -> Double {
        FinanceContext(countries: data.countries, trades: data.catalog).weeklyCost(co, s)
    }

    static func staffWork(_ s: inout GameState, _ ci: Int, _ bd: Trade, _ n: Person, _ q: Double, data: GameData, revenue: Double) {
        var co = s.companies[ci]
        let actsAlone = authority(of: co).actsAlone
        let cur = World(state: s, data: data).currency(co)
        let expF = clamp(1 - n.num("exp") / 8, 0, 1)
        if s.random.chance(0.0025 + 0.011 * expF) {
            let r = co.lastWeek.reportedRevenue.map { max(1, $0) } ?? 3000
            if s.random.chance(2.0 / 3) {
                let c = jsRound(r * s.random.range(0.02, 0.07))
                Payments.companyPays(&s, companyID: co.id, amount: c, category: "loss", label: "Manager mistake")
                s.note("\(n.name) made a costly mistake at \(co.name) (\(cur.amount(c))).", tone: "bad", companyID: co.id)
            } else {
                PriceMoves.step(&s, companyID: co.id, up: s.random.chance(0.5), data: data)
                s.note("\(n.name) mis-set prices at \(co.name).", tone: "bad", companyID: co.id)
            }
        }
        guard s.week % 4 == 0 else { return }
        let salesRoles = data.catalog.tables.salesRoles
        for m in s[staffAt: ci] {
            guard let nn = s.people[m.id] else { continue }
            co = s.companies[ci]
            let mk0 = cur.roundedStep(Wages.market(role: m.role, company: co, state: s, data: data) * m.partTimeShare * (0.7 + nn.skill / 160), about: 100)
            let ten = s.week - m.hiredWeek
            let lrW = s.week - (m.raw["lr"].map { $0.isNull ? m.hiredWeek : $0.int } ?? m.hiredWeek)
            let sk = StaffTalks.skill(m, nn, salesRoles: salesRoles)
            if m.payBasis == "hour", (m.weeklyHours ?? 0) == 0, !m.flag("seas"), ten >= 26, sk >= 60, m.raw["flag"] == nil || m.raw["flag"]!.isNull,
               StaffTalks.wantsFixedSalary(nn), actsAlone {
                StaffTalks.setFixedPay(&s, companyIndex: ci, staffID: m.id, data: data)
                if let k = s[staffAt: ci].firstIndex(where: { $0.id == m.id }) { var st = s[staffAt: ci]; st[k].happyUntilWeek = max(st[k].happyUntilWeek, s.week + 26); s[staffAt: ci] = st }
                s.note("\(n.name) moved \(nn.name) to a fixed salary at \(co.name).", tone: "n", companyID: co.id)
            }
            let paid = m.monthlyWage + StaffPerks.worthMonthly(co, m, currency: cur)
            let why: String? = m.noticeWeeks > 0 ? "has handed in notice" : (mk0 > paid * 1.25 ? "is paid far below market and may leave"
                : (lrW >= 52 && ten >= 52 ? "has had no raise for \(lrW >= 104 ? "\(lrW / 52) years" : "a year")"
                   : (sk >= 68 && ten >= 26 && mk0 > paid * 1.04 ? "is one of your best and paid below market" : nil)))
            let yearOn = lrW >= 52 && ten >= 52 && m.noticeWeeks == 0
            let askW = m.raw["askW"].flatMap { $0.isNull ? nil : $0.int }
            guard let reason = why, yearOn || mk0 > paid * 1.03, askW == nil || askW == 0 || s.week - askW! >= 12 else { continue }
            let felt = StaffTalks.raiseNeeded(role: m.role, tables: data.catalog.tables)
            let target = yearOn && mk0 <= m.monthlyWage * (1 + felt) ? cur.roundedStep(m.monthlyWage * (1 + felt + (1 - q) * 0.01), about: 100)
                : max(m.monthlyWage + 100, cur.roundedStep(m.monthlyWage + (mk0 - m.monthlyWage) * (1 - 0.55 * q), about: 100))
            let d = target - m.monthlyWage
            if ContractTalk.managerMayDecide(co, extraMonthly: d, s, data: data) {
                let had = m.noticeWeeks > 0
                StaffTalks.raise(&s, companyIndex: ci, staffID: m.id, percent: target / m.monthlyWage - 1, data: data)
                if had { s.note("\(nn.name) withdrew the notice after the raise.", tone: "good", companyID: co.id) }
                s.note("\(n.name) raised \(nn.name)'s pay at \(co.name) to \(cur.amount(target)).", tone: "n", companyID: co.id)
            } else if let k = s[staffAt: ci].firstIndex(where: { $0.id == m.id }) {
                var st = s[staffAt: ci]; st[k].set("askW", s.week); s[staffAt: ci] = st
                let roleName = data.catalog.tables.roles[m.role]?.name ?? m.role
                s.postEvent(kind: "ask", from: n.name, title: "Pay review: \(nn.name) at \(co.name)",
                             body: "\(nn.name) (\(roleName)) \(reason). I negotiated it down to \(cur.amount(target)) per month (+\(cur.amount(d))).",
                             companyID: co.id, tone: "n", status: "open",
                             options: [.option("Approve", "+\(cur.amount(d))/month"), .option("Not now", "May leave")],
                             action: "staffx", data: .object(["t": "raise", "sid": .number(Double(m.id)), "w": .number(target)]), expiresWeek: s.week + 3)
            }
        }
    }

    struct Proposal { var kind: String; var role: String = ""; var cost: Double = 0; var id: String = ""; var qty: Int = 1; var staffID: Int = 0 }

    static func decideProposal(_ s: GameState, _ ci: Int, _ bd: Trade, data: GameData, quality q: Double, utilisation util: Double, demand D: Double, capacity cap: Double) -> Proposal? {
        let co = s.companies[ci]
        guard cap > 0, util > 0 else { return nil }
        let sense = 1 + (HashedRandom.first("sense:\(co.id):\(s.week)") - 0.5) * 0.5 * (1 - q)
        let cur = World(state: s, data: data).currency(co)
        if D * sense > cap * 1.12 && util > 0.9, let p = bottleneckProposal(s, co, bd, data: data) { return p }
        if util < 0.5 && s.staff(of: co).count > 2 && s.cash > 0 && D < cap * 0.62 { return Proposal(kind: "cut") }
        let wk = weekCost(s, co, data: data)
        if co.awareness < 26 && s.cash > wk * 6 { return Proposal(kind: "ad", cost: cur.scaledPrice(2500)) }
        return nil
    }

    static func hireShort(_ s: GameState, _ co: Company, cost: Double, data: GameData) -> Double {
        let wk = cost / 52
        let wkProfit = (co.activityHistory.last?.profit ?? 0) / 4.33
        let need = wkProfit >= wk * 0.8 ? wk * 6 + weekCost(s, co, data: data) * 2 : cost * 0.5 + weekCost(s, co, data: data) * 6
        return max(0, jsRound(need - s.cash))
    }

    static func propose(_ s: inout GameState, _ ci: Int, _ dp: Proposal, _ n: Person, _ q: Double, data: GameData) {
        let co = s.companies[ci]
        let key = dp.kind + dp.role
        var fl = co.value(CompanyKey.flags)
        var last = fl["propLast"]
        if s.messages.contains(where: { $0.companyID == co.id && $0.status == "open" && $0.actionID == "prop" && $0.value("data")["t"].string == dp.kind }) { return }
        guard Double(s.week) - (last[key].isNull ? -99 : last[key].double) >= 20 else { return }
        last[key] = .number(Double(s.week)); fl["propLast"] = last; fl["mgrCool"] = 3; s.companies[ci].set(CompanyKey.flags, fl)
        let cur = World(state: s, data: data).currency(co)
        let bd = data.catalog[co.type]
        let utilText = "\(Int(max(0, min(1.5, co.lastWeek.utilization)) * 100))"
        let mayDecide = dutyAllows(n, dp.kind)
        if ["eq", "veh", "space"].contains(dp.kind), mayDecide, gate(s, co, power: .equipment, amount: dp.cost, data: data) == .go {
            exec(&s, ci, dp, n, q, data: data)
            return
        }
        let title: String, body: String, opts: [JSONValue]
        switch dp.kind {
        case "eq", "veh", "space":
            let eqName = data.catalog[co.type]?.equipment.first { $0.id == dp.id }?.name ?? "equipment"
            title = dp.kind == "eq" ? "Buy \(eqName) for \(co.name)" : dp.kind == "veh" ? "Add a vehicle at \(co.name)" : "Expand the premises of \(co.name)"
            body = ManagerVoice.say(&s, companyIndex: ci, manager: n, bd: bd, situation: .equip, vars: ["role": dp.kind == "space" ? "space" : eqName.lowercased(), "util": utilText, "cost": cur.amount(dp.cost)])
            opts = [.option("Approve", "About \(cur.amount(dp.cost))"), .option("Decline")]
        case "cut":
            title = "Reduce staffing at \(co.name)"; body = ManagerVoice.say(&s, companyIndex: ci, manager: n, bd: bd, situation: .cut, vars: ["util": utilText])
            opts = [.option("Approve: let someone go", "Cut payroll; severance applies."), .option("Keep staff")]
        case "ad":
            title = "Start advertising at \(co.name)"; body = ManagerVoice.say(&s, companyIndex: ci, manager: n, bd: bd, situation: .ad, vars: ["cost": cur.amount(dp.cost)])
            opts = [.option("Approve", "About \(cur.amount(dp.cost))"), .option("Decline")]
        default: return
        }
        s.postEvent(kind: "ask", from: n.name, title: title, body: body, companyID: co.id, tone: "n", status: "open", options: opts, action: "prop",
                     data: .object(["t": .string(dp.kind), "role": .string(dp.role), "cost": .number(dp.cost), "id": .string(dp.id)]), expiresWeek: s.week + 3)
    }

    static func letGo(_ s: inout GameState, _ ci: Int, staffID: Int, manager n: Person, reason: String, data: GameData) {
        let co = s.companies[ci]
        guard s.staff(of: co).contains(where: { $0.id == staffID }) else { return }
        let name = s.people[staffID]?.name ?? "A team member"
        let before = s
        guard Dismissal.dismiss(&s, companyID: co.id, staffID: staffID, reason: .redundancy, data: data) != nil else { return }
        s.note("\(n.name) reduced staffing at \(co.name).", tone: "n", companyID: co.id)
        recordAction(&s, companyIndex: ci, kind: "letgo", title: "Let \(name) go", reason: reason, gain: WeekEstimate.gain(from: before, to: s, companyID: co.id, data: data))
    }

    static func exec(_ s: inout GameState, _ ci: Int, _ dp: Proposal, _ n: Person, _ q: Double, data: GameData) {
        let co = s.companies[ci]
        switch dp.kind {
        case "eq", "veh", "space": buyForProposal(&s, ci, dp, n, data: data)
        case "cut":
            let weakest = s.staff(of: co).min { (s.people[$0.id]?.skill ?? 0) + $0.skillGain < (s.people[$1.id]?.skill ?? 0) + $1.skillGain }
            if let w = weakest { letGo(&s, ci, staffID: w.id, manager: n, reason: "the load was under half of what the team can serve", data: data) }
        case "letgo": letGo(&s, ci, staffID: dp.staffID, manager: n, reason: "the load has been low for weeks", data: data)
        case "fill": StaffingPlan.approvedHire(&s, companyIndex: ci, role: dp.role, data: data)
        case "price": ManagerStore.pricing(&s, ci, data: data, approved: true)
        case "ads":
            if let bd = data.catalog[co.type] { ManagerStore.marketing(&s, ci, bd, utilisation: co.lastWeek.utilization, data: data, approved: true) }
        case "service":
            guard let o = EquipmentMarket.owned(s, companyID: co.id, data: data).first(where: { $0.equipmentID == dp.id }),
                  EquipmentMarket.serviceAll(&s, companyID: co.id, equipmentID: dp.id, data: data) == .ok else { break }
            let cur = World(state: s, data: data).currency(co)
            recordAction(&s, companyIndex: ci, kind: "service", title: "Had the \(o.name.lowercased()) serviced for \(cur.amount(o.serviceCost))", amount: o.serviceCost, reason: "you approved it")
        case "lines":
            let cost = FarmFactory.lineCost(s, co)
            if FarmFactory.setUpLines(&s, companyID: co.id) {
                recordAction(&s, companyIndex: ci, kind: "equipment", title: "Set up the production line", amount: cost, reason: "Nothing can be made without it")
            }
        case "ad":
            let ch = (data.catalog[co.type]?.audience ?? 0) > 0.5 ? "google" : "meta"
            var mkt = co.value(CompanyKey.marketing)
            if mkt[ch].isNull, FranchiseStandards.campaignRefusal(co, channel: ch) == nil {
                mkt[ch] = .object(["b": .number(World(state: s, data: data).currency(co).scaledPrice(1500)), "since": .number(Double(s.week)), "lock": .number(Double(s.week + 4)), "by": .string(Marketing.managerMark)])
                s.companies[ci].set(CompanyKey.marketing, mkt)
                s.note("\(n.name) started ads for \(co.name).", tone: "n", companyID: co.id)
            }
        default: break
        }
    }

    public static func answer(_ s: inout GameState, message m: Message, option idx: Int, data: GameData) {
        guard let ci = s.companyIndex(m.companyID) else { return }
        let co = s.companies[ci]
        let d = m.value("data")
        let cur = World(state: s, data: data).currency(co)
        switch m.actionID {
        case "mgrraise":
            if idx == 0 {
                s.setManagerWage(s.managerWage(ofBusiness: co.id) + d["ask"].double, ofBusiness: s.companies[ci].id)
                s.companies[ci].set(CompanyKey.mood, min(100, mood(co) + 8))
                if let mid = co.managerID { ContractTalk.close(&s, personID: mid) }
            } else if idx == 1 {
                if let mid = co.managerID, var talk = ContractTalk.openTalk(s, personID: mid) { talk.delayUntil = s.week + ContractTalk.delayWeeks; ContractTalk.store(talk, &s, personID: mid) }
            } else {
                declineManagerRaise(&s, companyIndex: ci)
                if let mid = co.managerID { ContractTalk.close(&s, personID: mid) }
            }
        case "mgrpoach":
            if idx == 0 {
                s.setManagerWage(s.managerWage(ofBusiness: co.id) + d["up"].double, ofBusiness: s.companies[ci].id)
                s.companies[ci].set(CompanyKey.mood, min(100, mood(co) + 6))
            } else { resign(&s, companyIndex: ci, why: "a rival made me an offer", to: "a rival group") }
        default:
            let kind = d["t"].string
            if legacyProposalKinds.contains(kind) { return }
            if kind == PremisesProposals.kind { PremisesProposals.answer(&s, message: m, option: idx, data: data); return }
            guard idx == 0, let mid = co.managerID, let n = s.people[mid], let bd = data.catalog[co.type] else { return }
            let dp = Proposal(kind: kind, role: d["role"].string, cost: d["cost"].double, id: d["id"].string, qty: max(1, d["qty"].int), staffID: d["sid"].int)
            exec(&s, ci, dp, n, quality(s.companies[ci], bd, people: s.people), data: data)
        }
    }

    static func declineManagerRaise(_ s: inout GameState, companyIndex ci: Int) {
        s.companies[ci].set(CompanyKey.mood, max(0, mood(s.companies[ci]) - 10))
        if s.random.chance(0.55) { resign(&s, companyIndex: ci, why: "without the raise I have to look elsewhere") }
    }

    public static func ask(_ s: inout GameState, companyID: Int, key: String, data: GameData, marketing: MarketingTables) -> String? {
        guard let ci = s.companyIndex(companyID), let mid = s.companies[ci].managerID, let n = s.people[mid], let bd = data.catalog[s.companies[ci].type] else { return nil }
        let co = s.companies[ci]
        let q = quality(co, bd, people: s.people)
        var say = ""
        if !co.value("askW").isNull, s.week - co.int("askW") < 2 {
            say = "Give me a couple of weeks to see how the last change works out."
        } else {
            s.companies[ci].set("askW", s.week)
            let util = co.lastWeek.utilization
            let cur = World(state: s, data: data).currency(co)
            switch key {
            case "price_up":
                if !PriceMoves.step(&s, companyID: co.id, up: true, data: data) { say = "We are already at the top of what the market accepts." }
                else { say = util < 0.6 ? "Done, but demand is soft, so we may lose some customers." : "Done. We have room for it." }
            case "price_down":
                if !PriceMoves.step(&s, companyID: co.id, up: false, data: data) { say = "We are already the cheapest around. Going lower only eats the margin." }
                else { say = "Done. We should see more customers." }
            case "cut":
                if s.staff(of: co).count <= 1 { say = "We are down to the bone already." }
                else { exec(&s, ci, Proposal(kind: "cut"), n, q, data: data); say = "I let one person go. Expect a little less capacity." }
            case "mkt_more":
                let ch = bd.audience > 0.5 ? "google" : "meta"
                var mkt = co.value(CompanyKey.marketing)
                let opts = marketing.channels[ch]?.budgets(in: cur) ?? []
                if let why = FranchiseStandards.campaignRefusal(co, channel: ch) { say = "We cannot: \(why)." }
                else if let next = opts.first(where: { $0 > mkt[ch]["b"].double }) {
                    if mkt[ch].isNull { mkt[ch] = .object(["b": .number(next), "since": .number(Double(s.week)), "lock": .number(Double(s.week + (marketing.channels[ch]?.minimumWeeks ?? 4))), "by": .string(Marketing.managerMark)]) }
                    else { mkt[ch]["b"] = .number(next) }
                    s.companies[ci].set(CompanyKey.marketing, mkt)
                    say = "I raised the \(marketing.channels[ch]?.name ?? ch) budget to \(cur.amount(next)) a week."
                } else { say = "We are already spending the most that channel makes sense for." }
            case "mkt_less":
                var mkt = co.value(CompanyKey.marketing)
                if let ch = mkt.object.keys.sorted().first(where: { mkt[$0]["b"].double > 0 }) {
                    let lock = mkt[ch]["lock"].isNull ? 0 : mkt[ch]["lock"].double
                    if Double(s.week) < lock { say = "Some of it is locked in for now." }
                    else {
                        let lower = (marketing.channels[ch]?.budgets(in: cur) ?? []).reversed().first(where: { $0 < mkt[ch]["b"].double }) ?? 0
                        if lower > 0 { mkt[ch]["b"] = .number(lower) } else { mkt = Marketing.removing(mkt, ch) }
                        s.companies[ci].set(CompanyKey.marketing, mkt)
                        say = "I cut \(marketing.channels[ch]?.name ?? ch) to " + (lower > 0 ? "\(cur.amount(lower)) a week." : "nothing.")
                    }
                } else { say = "We are not spending anything on marketing." }
            default: return nil
            }
        }
        s.addMessage(kind: "info", from: n.name, title: "Re: \(co.name)", body: say, companyID: co.id, tone: "n", status: "done")
        return say
    }
}
