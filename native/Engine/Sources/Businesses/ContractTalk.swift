import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum ContractTalk {
    public enum Topic: String, CaseIterable, Sendable {
        case payRise, promotion, hours, payBasis, bonus, benefits, term, notice, move
        public var title: String {
            switch self {
            case .payRise: return "Pay rise"
            case .promotion: return "Promotion"
            case .hours: return "Hours"
            case .payBasis: return "Pay basis"
            case .bonus: return "Bonus plan"
            case .benefits: return "Benefits"
            case .term: return "Contract term"
            case .notice: return "Notice"
            case .move: return "Move"
            }
        }
    }

    public enum Opener: String, Sendable { case employer, employee }

    struct Rules {
        var delayWeeks = 4
        var noticeExtra: [Int] = []
        var promotionTenure = 52, promotionSkill = 60.0, promotionEvery = 26
        var promotionPersonalities: Set<String> = []
        var tired = 60.0, hoursEvery = 26, keepShare = 0.75, minHours = 10.0
        var yearWeeks = 52
    }

    static let rules: Rules = {
        let j = Negotiation.data["contract"]
        var r = Rules()
        guard !j.isNull else { return r }
        r.delayWeeks = j["delayWeeks"].int
        r.noticeExtra = j["noticeExtraWeeks"].array.map { $0.int }
        r.promotionTenure = j["promotionAsk"]["tenureWeeks"].int; r.promotionSkill = j["promotionAsk"]["skill"].double; r.promotionEvery = j["promotionAsk"]["everyWeeks"].int
        r.promotionPersonalities = Set(j["promotionAsk"]["personalities"].array.map { $0.string })
        r.tired = j["hoursAsk"]["tired"].double; r.hoursEvery = j["hoursAsk"]["everyWeeks"].int; r.keepShare = j["hoursAsk"]["keepShare"].double; r.minHours = j["hoursAsk"]["minHours"].double
        r.yearWeeks = max(1, j["yearWeeks"].int)
        return r
    }()

    public static var noticeExtraChoices: [Int] { rules.noticeExtra }
    public static var delayWeeks: Int { rules.delayWeeks }

    public struct Proposal: Equatable, Sendable {
        public var topic: Topic
        public var amount: Double
        public var choice: String
        public var terms: ManagerModel.PromotionTerms
        public init(_ topic: Topic, amount: Double = 0, choice: String = "", terms: ManagerModel.PromotionTerms = .init()) {
            self.topic = topic; self.amount = amount; self.choice = choice; self.terms = terms
        }

        var json: JSONValue {
            .object(["t": .string(topic.rawValue), "a": .number(amount), "c": .string(choice), "au": .number(Double(terms.authority)), "sh": .number(terms.sharesPercent)])
        }
        init?(json j: JSONValue) {
            guard let t = Topic(rawValue: j["t"].string) else { return nil }
            self.init(t, amount: j["a"].double, choice: j["c"].string,
                      terms: .init(authority: j["au"].int, sharesPercent: j["sh"].double))
        }
    }

    public struct Talk: Equatable, Sendable {
        public var opener: Opener
        public var proposal: Proposal
        public var ask = 0.0
        public var offered = 0.0
        public var week = 0
        public var delayUntil = 0
        public var reason = ""
        public var neg = Negotiation.State()
        public var isFinal = false

        public var json: JSONValue {
            .object(["o": .string(opener.rawValue), "p": proposal.json, "k": .number(ask), "f": .number(offered), "w": .number(Double(week)), "d": .number(Double(delayUntil)),
                     "r": .string(reason), "n": neg.json, "l": .bool(isFinal)])
        }
        init?(json j: JSONValue) {
            guard !j.isNull, let p = Proposal(json: j["p"]) else { return nil }
            opener = Opener(rawValue: j["o"].string) ?? .employer; proposal = p; ask = j["k"].double; offered = j["f"].double; week = j["w"].int
            delayUntil = j["d"].int; reason = j["r"].string; neg = Negotiation.State(json: j["n"]); isFinal = j["l"].bool
        }
        init(opener: Opener, proposal: Proposal, week: Int) { self.opener = opener; self.proposal = proposal; self.week = week }

        public var isRequest: Bool { opener == .employee }
    }

    static let key = "ctalk"

    static func talk(of n: Person) -> Talk? { Talk(json: n.value(key)) }
    static func store(_ t: Talk, _ s: inout GameState, personID: Int) {
        guard var n = s.people[personID] else { return }
        n.set(key, t.json); s.people[personID] = n
    }
    public static func close(_ s: inout GameState, personID: Int) {
        guard var n = s.people[personID], !n.value(key).isNull else { return }
        n.raw.removeValue(forKey: key); s.people[personID] = n
    }

    public static func openTalk(_ s: GameState, personID: Int) -> Talk? { s.people[personID].flatMap { talk(of: $0) } }

    struct Subject {
        var ci: Int
        var person: Person
        var member: StaffMember?
        var isManager: Bool { member == nil }
        var rank: String { isManager ? "manager" : "worker" }
    }

    static func subject(_ s: GameState, companyID: Int, personID: Int) -> Subject? {
        guard let ci = s.companyIndex(companyID), let n = s.people[personID] else { return nil }
        if s.companies[ci].managerID == personID { return Subject(ci: ci, person: n, member: nil) }
        guard let m = s[staffAt: ci].first(where: { $0.id == personID }) else { return nil }
        return Subject(ci: ci, person: n, member: m)
    }

    public struct TopicInfo: Equatable, Sendable, Identifiable {
        public var topic: Topic
        public var available: Bool
        public var why: String
        public var id: String { topic.rawValue }
    }

    public struct Choice: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var detail: String
        public var on: Bool?
        public var amount: Double?
    }

    public static func topics(_ s: GameState, companyID: Int, personID: Int, data: GameData) -> [TopicInfo] {
        guard let sub = subject(s, companyID: companyID, personID: personID) else { return [] }
        let co = s.companies[sub.ci]
        func info(_ t: Topic, _ ok: Bool, _ why: String) -> TopicInfo { TopicInfo(topic: t, available: ok, why: ok ? "" : why) }
        let posts = ManagerModel.promotionPosts(s, companyID: companyID, personID: personID, data: data).filter { $0.blocked.isEmpty }
        var out = [info(.payRise, true, ""), info(.promotion, !posts.isEmpty, "No higher post fits right now.")]
        if let m = sub.member {
            let sales = PayPlans.eligible(role: m.role, trade: co.type, salesRoles: data.catalog.tables.salesRoles)
            let hourlyFullTime = m.payBasis == "hour" && m.weeklyHours == nil && !m.flag("seas")
            let onPlan = m.commissionMode == "mix" || m.commissionMode == "com"
            out.append(info(.hours, true, ""))
            out.append(info(.payBasis, sales || hourlyFullTime, "Already on a fixed salary, and not a selling job."))
            _ = onPlan
            out.append(info(.bonus, true, ""))
            out.append(info(.benefits, true, ""))
            out.append(info(.term, true, ""))
            out.append(info(.notice, true, ""))
            out.append(info(.move, s.locationCount(ofBusiness: co.id) > 1, "The business has only one location."))
        } else {
            out.append(info(.hours, false, "A manager's hours are not set in a contract talk."))
            out.append(info(.payBasis, false, "A manager is paid a salary and a profit share."))
            out.append(info(.bonus, true, ""))
            out.append(info(.benefits, true, ""))
            out.append(info(.term, false, "A manager's contract term is set by the labour rules."))
            out.append(info(.notice, false, "A manager's notice is set by the labour rules."))
            out.append(info(.move, !freeCompanies(s, except: companyID, data: data).isEmpty, "Every other company already has a manager."))
        }
        return out
    }

    static func freeCompanies(_ s: GameState, except id: Int, data: GameData) -> [Company] {
        s.companies.filter { $0.id != id && $0.managerID == nil && $0.status.isLive && data.catalog[$0.type]?.family != "club" }
    }

    public static func choices(_ s: GameState, companyID: Int, personID: Int, topic: Topic, data: GameData) -> [Choice] {
        guard let sub = subject(s, companyID: companyID, personID: personID) else { return [] }
        let co = s.companies[sub.ci]
        let cur = World(state: s, data: data).currency(co)
        switch topic {
        case .payRise, .notice: return []
        case .term:
            guard let m = sub.member else { return [] }
            let end = FixedTerm.endWeek(m)
            var out = [Choice(id: "perm", title: "Permanent" + (end == nil ? " (now)" : ""), detail: "No end date. Ending it later follows the labour rules for dismissal and resignation.", on: end == nil)]
            if !m.value("seas").isNull {
                for n in 1...2 { out.append(Choice(id: "seasons:\(n)", title: "Contract for \(n) \(n == 1 ? "season" : "seasons")", detail: "Ends with the last season; you are asked about bringing them back.", on: nil)) }
            }
            for w in FixedTerm.termChoices {
                out.append(Choice(id: "fixed:\(w)", title: (end == nil ? "Fixed term of \(w) weeks" : "Renew for \(w) more weeks"),
                                  detail: end == nil ? "Ends on its date unless you renew it." : "Added to the end date (week \(end ?? 0)).", on: nil))
            }
            return out
        case .bonus:
            guard let m = sub.member else { return [] }
            var out = WorkerBonus.levels.map { l in
                Choice(id: "plan:\(l.id)", title: l.name + (WorkerBonus.level(of: m)?.id == l.id || (l.isNone && WorkerBonus.level(of: m) == nil) ? " (now)" : ""),
                       detail: l.isNone ? l.detail : l.detail + " About \(cur.display(WorkerBonus.expectedMonthly(l, wage: m.monthlyWage))) a month on their pay, before the employer's charges.",
                       on: WorkerBonus.level(of: m)?.id == l.id)
            }
            if m.commissionMode == "mix" || m.commissionMode == "com" { out.append(Choice(id: "commission", title: "Commission share", detail: "Their share of their own sales.")) }
            return out
        case .promotion:
            return ManagerModel.promotionPosts(s, companyID: companyID, personID: personID, data: data).filter { $0.blocked.isEmpty }
                .map { Choice(id: $0.id, title: $0.title, detail: "\($0.place) · they will ask about \(cur.display($0.ask)) a month", amount: $0.ask) }
        case .hours:
            guard let m = sub.member else { return [] }
            var out = [Choice(id: "percent", title: "Set the working percentage", detail: "20, 50, 80 or 100 percent of a full week, or another figure from 10 to 100. Pay follows for people paid by the hour; employer cost, expected hours and capacity follow."),
                       Choice(id: "hours", title: "Set the hours a week", detail: "Pay follows the hours for people paid by the hour.")]
            if m.weeklyHours != nil { out.append(Choice(id: "full", title: "Offer full time", detail: "Only if that is the work they want.")) }
            if !m.value("seas").isNull {
                out.append(Choice(id: "part", title: "Part time all year", detail: "Yes unless they only want the season."))
                for sea in StaffTalks.seasons {
                    let on = sea.months.allSatisfy { m.value("seas").array.map { $0.int }.contains($0) }
                    out.append(Choice(id: "season:\(sea.id)", title: (on ? "Drop " : "Add ") + sea.name, detail: on ? "Works this season now." : "Does not work this season now."))
                }
            }
            return out
        case .payBasis:
            guard let m = sub.member else { return [] }
            var out: [Choice] = []
            if PayPlans.eligible(role: m.role, trade: co.type, salesRoles: data.catalog.tables.salesRoles) {
                out = [Choice(id: "fix", title: "Fixed salary", detail: "No commission."),
                       Choice(id: "mix", title: "Salary and commission", detail: "A lower salary with a share of their sales."),
                       Choice(id: "com", title: "Commission only", detail: "No base pay at all: they earn only their commission. Someone who wants security may refuse and resign.")]
            } else { out = [Choice(id: "salary", title: "Fixed monthly salary", detail: "Instead of pay by the hour.")] }
            return out
        case .benefits:
            var out: [Choice] = []
            let mine = StaffPerks.group(ofRole: sub.member?.role ?? "", isManager: sub.isManager)
            for p in StaffPerks.all {
                let on = StaffPerks.isOn(co, p.id), eligible = StaffPerks.eligibleGroups(p)
                let who = eligible.count == 1 ? eligible[0].name : "everyone it applies to"
                out.append(Choice(id: "perk:\(p.id)", title: p.name + (on ? " (on)" : ""), detail: "For \(who.lowercased()) in the company. " + p.detail, on: on))
                if eligible.count > 1, let g = eligible.first(where: { $0.id == mine }) {
                    let gon = StaffPerks.covers(co, p, group: g.id)
                    out.append(Choice(id: "perk:\(p.id):\(g.id)", title: "\(p.name) for \(g.name.lowercased()) only" + (gon ? " (on)" : ""), detail: "Only this group of people. " + p.detail, on: gon))
                }
            }
            if let m = sub.member {
                for x in StaffExpenses.items(forRole: m.role) {
                    let on = StaffExpenses.isOn(m, x.id)
                    out.append(Choice(id: "exp:\(x.id)", title: x.name + (on ? " (on)" : ""), detail: "For \(sub.person.name.split(separator: " ").first.map(String.init) ?? "them") only, about \(cur.display(cur.scaledPrice(x.monthlyCost))) a month, booked as an expense, not wages. " + x.detail, on: on))
                }
            }
            if let m = sub.member, let bd = data.catalog[co.type], PersonalEquipment.canUseOwnCar(role: m.role, bd, tables: data.catalog.tables) {
                out.append(Choice(id: "ownCar", title: m.flag("ownCar") ? "Give a company car" : "Own car and mileage", detail: "Mileage is paid each month for an own car.", on: m.flag("ownCar")))
            }
            return out
        case .move:
            if sub.isManager { return freeCompanies(s, except: companyID, data: data).map { Choice(id: "\($0.id)", title: $0.name, detail: "Takes their pay and profit share with them.") } }
            let current = sub.member?.locationBuildingID
            return s.locationRecords(ofBusiness: co.id).filter { $0.ref.id != current }.map { r in
                let name = r.detail[BuildingDetail.title]?.string ?? ""
                return Choice(id: "\(r.ref.id)", title: name.isEmpty ? "A location of \(co.name)" : name, detail: "Another location of this business.")
            }
        }
    }

    static func fmtPct(_ x: Double) -> String { "\(String(format: "%g", (x * 100 * 10).rounded() / 10))%" }
    static func fmtMonths(_ x: Double) -> String { x == 1 ? "1 month" : "\(String(format: "%g", x)) months" }

    static func perkChoice(_ choice: String) -> (StaffPerks.Perk, String?)? {
        guard choice.hasPrefix("perk:") else { return nil }
        let parts = choice.dropFirst(5).split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard let p = StaffPerks.perk(parts[0]) else { return nil }
        if parts.count > 1 { return StaffPerks.roleGroup(parts[1]) == nil ? nil : (p, parts[1]) }
        return (p, nil)
    }

    public static func managerMayDecide(_ co: Company, extraMonthly: Double, _ s: GameState, data: GameData) -> Bool {
        ManagerModel.withinBudget(co, amount: extraMonthly, monthly: true, s, data: data)
    }

    public struct Handler: Equatable, Sendable { public var name: String; public var level: Int; public var payLimit: Double }

    public static func handler(_ s: GameState, companyID: Int, data: GameData) -> Handler? {
        guard let co = s.company(companyID), let mid = co.managerID, let boss = s.people[mid], ManagerModel.budget(of: co).actsAlone else { return nil }
        let budget = ManagerModel.budget(of: co)
        let payLimit = budget.payLimit(World(state: s, data: data).currency(co), monthlyRevenue: ManagerModel.recentMonthlyRevenue(co))
        return Handler(name: boss.name, level: budget.rawValue, payLimit: payLimit)
    }

    public struct Consequences: Equatable, Sendable {
        public var blocked = ""
        public var costBefore = 0.0
        public var costAfter = 0.0
        public var quitRiskBefore: QuitRisk?
        public var quitRiskAfter: QuitRisk?
        public var quitRiskIfDeclined: QuitRisk?
        public var employerBefore: EmployerCost.Breakdown?
        public var employerAfter: EmployerCost.Breakdown?
        public var hoursBefore = 0.0
        public var hoursAfter = 0.0
        public var payrollImpact = ""
        public var operationalImpact = ""
        public var mayRefuse = false
        public var lines: [String] = []
        public var labour: [String] = []
        public var peers: [String] = []
        public var risks: [String] = []
        public var costPerMonth: Double { costAfter - costBefore }
        public var costPerYear: Double { costPerMonth * 12 }
        public var hoursDifference: Double { hoursAfter - hoursBefore }
        public var personMonthlyDifference: Double { (employerAfter?.totalMonthly ?? 0) - (employerBefore?.totalMonthly ?? 0) }
        public var personAnnualDifference: Double { personMonthlyDifference * 12 }
    }

    public enum QuitRisk: String, Sendable {
        case unlikely, possible, likely
        public var words: String {
            switch self {
            case .unlikely: return "unlikely to look elsewhere"
            case .possible: return "may start looking elsewhere"
            case .likely: return "likely to start looking elsewhere"
            }
        }
        static func band(_ p: Double?) -> QuitRisk? { p.map { $0 < 0.15 ? .unlikely : $0 < 0.4 ? .possible : .likely } }
    }

    static func employerCost(_ s: GameState, companyID: Int, data: GameData) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        return EmployerCosts.company(co, state: s, data: data).totalMonthly
    }

    static func quitYear(_ s: GameState, companyID: Int, personID: Int, data: GameData, declined: Bool = false) -> Double? {
        guard let co = s.company(companyID), var m = s.staff(of: co).first(where: { $0.id == personID }), let n = s.people[personID], let bd = data.catalog[co.type] else { return nil }
        if declined { m.set("denied", max(1, s.week)); m.happyUntilWeek = 0 }
        let market = StaffProfile.marketPay(s, co, m, data: data)
        guard market > 0 else { return nil }
        let gap = StaffRoutine.payGap(market: market, person: n, member: m)
        let tenure = Double(s.week - (m.raw["w0"].map { $0.isNull ? s.week : $0.int } ?? s.week))
        let odds = StaffWeek.quitOdds(family: bd.family, tradeID: co.type, staff: m, person: n, payGap: gap, tenure: tenure, week: s.week,
                                      hasHRManager: s.hasHeadOffice("hr"), hasTeamLead: s.staff(of: co).contains { $0.role == "lead" })
        let p = min(1, max(0, StaffRoutine.quitChance(odds: odds, company: co, member: m)))
        return 1 - pow(1 - p, Double(rules.yearWeeks))
    }

    public static func preview(_ s: GameState, companyID: Int, personID: Int, proposal p: Proposal, asRequest: Bool = false, data: GameData) -> Consequences {
        var c = Consequences()
        guard let sub = subject(s, companyID: companyID, personID: personID) else { c.blocked = "This person no longer works here."; return c }
        let w = World(state: s, data: data), co = s.companies[sub.ci], cur = w.currency(co), lab = w.labour(co)
        let first = ManagerModel.firstName(sub.person.name)
        c.costBefore = employerCost(s, companyID: companyID, data: data)
        c.quitRiskBefore = QuitRisk.band(quitYear(s, companyID: companyID, personID: personID, data: data))
        c.employerBefore = sub.member.map { EmployerCosts.staff($0, company: co, state: s, data: data) }
        var t = s
        let done = applyFinal(&t, sub, p, data: data, refuses: false)
        c.mayRefuse = refusalLikelihood(sub, p, week: s.week) != nil
        switch done {
        case .notPossible(let why): c.blocked = why; return c
        case .unwilling(let why): c.risks.append(why)
        case .resigned(let why): c.risks.append(why)
        case .ok: break
        }
        var otherCost = 0.0
        if p.topic == .move, let to = Int(p.choice) { otherCost = employerCost(s, companyID: to, data: data); c.costAfter = employerCost(t, companyID: to, data: data) - otherCost + employerCost(t, companyID: companyID, data: data) }
        else { c.costAfter = employerCost(t, companyID: companyID, data: data) }
        if p.topic == .move, let to = Int(p.choice) { c.costBefore += otherCost; c.costAfter += otherCost; _ = to }
        c.quitRiskAfter = QuitRisk.band(quitYear(t, companyID: p.topic == .move ? (Int(p.choice) ?? companyID) : companyID, personID: personID, data: data))
        if asRequest { c.quitRiskIfDeclined = QuitRisk.band(quitYear(s, companyID: companyID, personID: personID, data: data, declined: true)) }
        if p.topic != .move, let m2 = t.staff(ofBusiness: companyID).first(where: { $0.id == personID }), let co2 = t.company(companyID) {
            c.employerAfter = EmployerCosts.staff(m2, company: co2, state: t, data: data)
        }

        let after = subject(t, companyID: sub.isManager && p.topic == .move ? (Int(p.choice) ?? companyID) : companyID, personID: personID)
        let wageBefore = sub.member?.monthlyWage ?? s.managerWage(ofBusiness: co.id)
        let wageAfter = after?.member?.monthlyWage ?? (after.map { t.managerWage(ofBusiness: t.companies[$0.ci].id) } ?? wageBefore)
        if abs(wageAfter - wageBefore) > 0.5 { c.lines.append("Pay: \(cur.display(wageBefore)) -> \(cur.display(wageAfter)) a month (\(wageAfter >= wageBefore ? "+" : "")\(cur.display(wageAfter - wageBefore)))") }
        let hoursBefore = sub.member?.weeklyHours ?? StaffModel.fullWeekHours
        let hoursAfter = after?.member?.weeklyHours ?? StaffModel.fullWeekHours
        c.hoursBefore = sub.member == nil ? 0 : hoursBefore
        c.hoursAfter = after?.member == nil ? 0 : hoursAfter
        if abs(hoursAfter - hoursBefore) > 0.01 {
            c.lines.append("Hours: \(ContractHistory.fmt(hoursBefore)) -> \(ContractHistory.fmt(hoursAfter)) a week (working percentage \(ContractHistory.fmt(hoursBefore / StaffModel.fullWeekHours * 100)) -> \(ContractHistory.fmt(hoursAfter / StaffModel.fullWeekHours * 100)))")
        }
        c.payrollImpact = abs(c.costPerMonth) < 0.5 ? "Payroll does not change."
            : "Payroll " + (c.costPerMonth > 0 ? "rises" : "falls") + " by \(cur.display(abs(c.costPerMonth))) a month (\(cur.display(abs(c.costPerYear))) a year), wages, charges, leave cover and benefits included."
        let capacity = (c.hoursAfter - c.hoursBefore) / StaffModel.fullWeekHours
        c.operationalImpact = abs(capacity) < 0.01 ? "The work the team can do stays the same."
            : capacity < 0 ? "The team loses about \(ContractHistory.fmt(c.hoursBefore - c.hoursAfter)) hours of work a week; capacity and output fall with it."
            : "The team gains about \(ContractHistory.fmt(c.hoursAfter - c.hoursBefore)) hours of work a week; capacity and output rise with it."

        switch p.topic {
        case .payRise:
            if let m = sub.member {
                let need = StaffTalks.raiseNeeded(role: m.role, tables: data.catalog.tables)
                c.lines.append(p.amount >= need ? "A raise they will notice: it reaches the \(Int(saturating: (need * 100).rounded()))% people feel." : "They take it, but under \(Int(saturating: (need * 100).rounded()))% does not feel like a raise and they stay unhappy.")
            }
        case .promotion:
            if let post = ManagerModel.promotionPosts(s, companyID: companyID, personID: personID, data: data).first(where: { $0.id == p.choice }) {
                c.lines.append("New post: \(post.title) at \(post.place). They ask about \(cur.display(post.ask)) a month for it.")
                if post.kind != "role" { c.lines.append("Budget \(p.terms.budget.title.lowercased()): \(p.terms.budget.text).") }
                if post.kind != "role", sub.member != nil || sub.isManager { c.peers.append("They leave their present job; it is empty until it is filled.") }
            }
        case .hours:
            if let m = sub.member, p.choice == "hours" || p.choice == "full" {
                let hrs = after?.member?.weeklyHours ?? StaffModel.fullWeekHours
                if hrs > lab.stdHours { c.labour.append("Hours over the standard \(Int(saturating: lab.stdHours.rounded())) a week are overtime" + (lab.overtimePremium > 0 ? ", paid with +\(Int(saturating: (lab.overtimePremium * 100).rounded()))%." : ".")) }
                if m.payBasis == "fix" { c.lines.append("They are on a fixed salary: pay does not change with the hours.") }
            }
        case .payBasis:
            if p.choice == "com" {
                c.lines.append("Commission only: no base pay; they earn only what they sell. Commission is paid on top of nothing, and it is not counted in the cost above.")
                if sub.person.num("sec") > 0.65 { c.risks.append("\(first) wants security and may well refuse and resign.") }
            } else if p.choice == "mix" || p.choice == "fix" { c.lines.append("Commission is paid on their sales on top of the salary" + (p.choice == "fix" ? " only if they stay on a plan." : ", and is not counted in the cost above.")) }
        case .bonus where p.choice.hasPrefix("plan:"):
            if let l = WorkerBonus.level(String(p.choice.dropFirst(5))), !l.isNone {
                c.lines.append("Each month the company meets its targets: \(fmtPct(l.targetRate)) of their pay per target met. At year end with the budget met: \(fmtMonths(l.yearEndMonths)) of pay. Each month with no loss, if they are among the better half of the team: \(fmtPct(l.performanceRate)).")
                c.lines.append("Paid through payroll, with the employer's charges like wages. The cost above is the amount it is likely to come to.")
                if !WorkerBonus.hasTargets(co, week: s.week) { c.risks.append("This company has no monthly targets set, so the target bonus is not paid until it has.") }
            }
        case .bonus:
            if sub.isManager { c.lines.append("Profit share: \(Int(saturating: (p.amount * 100).rounded()))% of each month's profit, worth about \(cur.display(ManagerModel.bonusWorth(co, p.amount))) a month at the last three months' profit.") }
            else { c.lines.append("Commission: \(Int(saturating: (p.amount * 100).rounded()))% of their sales (variable, not in the cost above).") }
        case .benefits:
            if p.choice.hasPrefix("exp:"), let x = StaffExpenses.item(String(p.choice.dropFirst(4))) {
                c.lines.append("Paid back every month against their work costs: \(cur.display(cur.scaledPrice(x.monthlyCost))). Booked as an expense, not wages" + (StaffExpenses.carriesEmployerCharge(w.country(co), item: x.id) ? ", with the employer's social charge because the country treats it as a taxable benefit." : "; the country's data gives no tax rule for it, so it is treated neutrally."))
                if x.learnBoost > 0 { c.lines.append("They learn on the job about \(Int(saturating: (x.learnBoost * 100).rounded()))% faster while it is paid.") }
            } else if let (perk, group) = perkChoice(p.choice) {
                let people = group.map { StaffPerks.people(s, co, group: $0) } ?? StaffPerks.eligibleCount(s, co, perk)
                c.peers.append("It covers \(group == nil ? "everyone it applies to" : "that group"): \(people) \(people == 1 ? "person" : "people"), not just \(first).")
                if perk.quitFactor < 1 { c.peers.append("People are less inclined to leave while it is on.") }
                if let m = after?.member {
                    let worth = StaffPerks.worthMonthly(t.companies[sub.ci], m, currency: cur)
                    if worth > 0 { c.lines.append("Perks they count as pay: \(cur.display(worth)) a month in all.") }
                }
            } else if p.choice == "ownCar", let bd = data.catalog[co.type] { c.lines.append("Mileage is paid each month: \(cur.display(PersonalEquipment.mileagePerMonth(cur, country: World(state: s, data: data).country(co), bd, tables: data.catalog.tables))).") }
        case .term:
            if let m = sub.member {
                if p.choice == "perm" { c.lines.append("Permanent: no end date.") }
                else if let end = after?.member.flatMap({ FixedTerm.endWeek($0) }) {
                    c.lines.append("Fixed term until week \(end) (\(end - s.week) weeks from now). \(first) is asked about renewal \(FixedTerm.reviewWindowWeeks(lab)) weeks before.")
                    let end0 = lab.termination(tenureWeeks: Double(end - m.hiredWeek), reason: .expiry)
                    c.labour.append(end0.noticeWeeks + end0.severanceWeeks > 0
                                    ? "When it ends on its date the labour rules require: \(Int(saturating: end0.noticeWeeks.rounded())) weeks of notice and \(Int(saturating: end0.severanceWeeks.rounded())) weeks of severance."
                                    : "When it ends on its date nothing is owed: the country's labour data lists no notice or severance for the end of a fixed term.")
                    if !FixedTerm.isFixed(m), FixedTerm.wantsPermanent(sub.person) { c.risks.append("\(first) wants security and may not take a fixed-term job.") }
                }
            }
        case .notice:
            if let m = sub.member {
                let years = Double(s.week - m.hiredWeek)
                let t0 = lab.termination(tenureWeeks: years, reason: .unjustified)
                c.labour.append("Notice by law at their service: \(Int(saturating: t0.noticeWeeks.rounded())) weeks" + (t0.severanceWeeks > 0 ? ", severance \(Int(saturating: t0.severanceWeeks.rounded())) weeks of pay" : "") + " (if you let them go without cause).")
                if p.amount > 0 { c.lines.append("\(Int(p.amount)) weeks more notice on top, owed by both sides: if they resign they work it, if you let them go without cause you pay it.") }
            }
        case .move:
            if let to = Int(p.choice), let dest = s.company(to) {
                c.lines.append("Moves to \(dest.name). Their pay is the same; it is paid there from now on.")
                if let m = sub.member { let left = s.staff(of: co).filter { $0.role == m.role && $0.id != m.id }.count; c.peers.append("\(co.name) is left with \(left) other \(left == 1 ? "person" : "people") in that job.") }
            }
        }
        if let m = sub.member, lab.hasMinimum {
            let floor = w.minimumWage(co, hours: after?.member?.weeklyHours ?? m.weeklyHours ?? StaffModel.fullWeekHours)
            c.labour.append("The \(lab.statutory ? "legal" : "agreed") minimum pay is \(cur.display(floor)) a month for their hours; base pay never goes under it" + (p.topic == .payBasis && p.choice == "com" ? ", except commission only, which has no base." : "."))
        }
        let tenure = Double(s.week - (sub.member?.hiredWeek ?? s.week))
        if sub.member != nil, lab.probationWeeks > tenure { c.labour.append("They are still in probation for \(Int(saturating: (lab.probationWeeks - tenure).rounded())) more weeks.") }
        if asRequest, let before = c.quitRiskBefore, let declined = c.quitRiskIfDeclined, declined != before {
            c.risks.append("If you decline: \(first) is \(declined.words), and feels turned down for \(rules.yearWeeks / 2) weeks.")
        } else if asRequest { c.risks.append("If you decline: \(first) feels turned down for \(rules.yearWeeks / 2) weeks.") }
        if c.mayRefuse { c.risks.append("\(first) may not like this and could say no.") }
        return c
    }

    enum Done { case ok(String), notPossible(String), unwilling(String), resigned(String) }

    static func refusalLikelihood(_ sub: Subject, _ p: Proposal, week: Int) -> Double? {
        var applies = false
        switch p.topic {
        case .hours:
            guard let m = sub.member else { return nil }
            let now = EmploymentContract.hours(m)
            let new: Double? = p.choice == "hours" ? p.amount : p.choice == "percent" ? p.amount / 100 * StaffModel.fullWeekHours : nil
            if let new, new < now * 0.8 - 1e-9 { applies = true }
        case .move: applies = true
        case .payBasis: applies = (p.choice == "com" || p.choice == "mix") && sub.member?.commissionMode != p.choice
        default: break
        }
        guard applies else { return nil }
        var likelihood = ["flexible": 0.15, "steady": 0.3, "stubborn": 0.55, "greedy": 0.5][Hiring.temperament(of: sub.person).id] ?? 0.3
        if let m = sub.member {
            if StaffPromises.letDown(m, week: week) { likelihood += 0.2 }
            if m.happyUntilWeek != 0 && week < m.happyUntilWeek { likelihood -= 0.12 }
        }
        return min(0.9, max(0.05, likelihood))
    }

    static func refusal(_ sub: Subject, _ p: Proposal, week: Int) -> String? {
        guard let l = refusalLikelihood(sub, p, week: week) else { return nil }
        guard HashedRandom.first("refuse:\(sub.person.id):\(p.topic.rawValue):\(p.choice):\(Int(saturating: p.amount.rounded())):\(week / 8)") < l else { return nil }
        let first = ManagerModel.firstName(sub.person.name)
        switch p.topic {
        case .hours: return "\(first) does not want fewer hours and says no."
        case .move: return "\(first) does not want to move and says no."
        default: return "\(first) does not want a less secure way of being paid and says no."
        }
    }

    static func applyFinal(_ s: inout GameState, _ sub: Subject, _ p: Proposal, data: GameData, refuses: Bool = true) -> Done {
        if refuses, let why = refusal(sub, p, week: s.week) { return .unwilling(why) }
        let before = sub.member.map { ContractHistory.snapshot($0) }
        let done = applyFinalCore(&s, sub, p, data: data)
        if case .ok = done {
            let cid = s.companies[sub.ci].id
            ContractHistory.recordChange(&s, companyID: p.topic == .move ? (Int(p.choice) ?? cid) : cid, staffID: sub.person.id, before: before, data: data)
            StaffPromises.noticeChange(&s, companyID: cid)
        }
        return done
    }

    static func applyFinalCore(_ s: inout GameState, _ sub: Subject, _ p: Proposal, data: GameData) -> Done {
        let co = s.companies[sub.ci], id = sub.person.id, name = sub.person.name
        let cur = World(state: s, data: data).currency(co)
        func edit(_ f: (inout StaffMember) -> Void) {
            guard let k = s[staffAt: sub.ci].firstIndex(where: { $0.id == id }) else { return }
            var st = s[staffAt: sub.ci]; f(&st[k]); s[staffAt: sub.ci] = st
        }
        switch p.topic {
        case .payRise:
            guard p.amount > 0 else { return .notPossible("A raise has to be more than nothing.") }
            if sub.isManager { ManagerModel.raiseManager(&s, companyID: co.id, percent: p.amount, data: data); return .ok("\(name) now earns \(cur.display(s.managerWage(ofBusiness: s.companies[sub.ci].id))) a month.") }
            StaffTalks.raise(&s, companyIndex: sub.ci, staffID: id, percent: p.amount, data: data)
            return .ok("\(name) now earns \(cur.display(s[staffAt: sub.ci].first { $0.id == id }?.monthlyWage ?? 0)) a month.")
        case .promotion:
            guard let c = ManagerModel.candidate(s, companyID: co.id, personID: id, data: data),
                  let post = ManagerModel.promotionPosts(s, companyID: co.id, personID: id, data: data).first(where: { $0.id == p.choice }) else { return .notPossible("This post is not open.") }
            if !post.blocked.isEmpty { return .notPossible(post.blocked) }
            return .ok(ManagerModel.applyPromotion(&s, c, post: post, wage: p.amount, terms: p.terms, data: data))
        case .hours:
            guard let m = sub.member else { return .notPossible("Not for a manager.") }
            func why(_ want: String) -> String { StaffTalks.wishWhy(m, name: name, want: want) }
            switch p.choice {
            case "percent":
                switch StaffTalks.setWorkingPercentage(&s, companyID: co.id, staffID: id, percent: p.amount) {
                case .ok: return .ok("\(name) now works \(ContractHistory.fmt(p.amount)) percent of a full week.")
                case .student: return .notPossible(why("part"))
                case .refused: return .notPossible("A working percentage has to be between 10 and 100.")
                default: return .notPossible("They no longer work here.")
                }
            case "hours":
                switch StaffTalks.setStaffHours(&s, companyID: co.id, staffID: id, hours: p.amount) {
                case .ok: return .ok("\(name) now works \(Int(saturating: p.amount.rounded())) hours a week.")
                case .student: return .notPossible(why("part"))
                default: return .notPossible("They no longer work here.")
                }
            case "full":
                switch StaffTalks.offerFullTime(&s, companyID: co.id, staffID: id, data: data) {
                case .ok: return .ok("\(name) works full time now.")
                case .already: return .notPossible("They already work full time.")
                case .student: return .notPossible(why("full"))
                case .refused: return .unwilling(why("full"))
                case .unknown: return .notPossible("They no longer work here.")
                }
            case "part":
                switch StaffTalks.offerPartTime(&s, companyID: co.id, staffID: id) {
                case .ok: return .ok("\(name) stays on part time all year.")
                case .already: return .notPossible("They are not a seasonal worker.")
                case .refused: return .unwilling(why("season"))
                case .student: return .notPossible(why("part"))
                default: return .notPossible("They no longer work here.")
                }
            default:
                if p.choice.hasPrefix("season:"), StaffTalks.toggleSeason(&s, companyID: co.id, staffID: id, season: String(p.choice.dropFirst(7))) { return .ok("The seasons are changed.") }
                return .notPossible("That season cannot be changed now.")
            }
        case .payBasis:
            guard sub.member != nil else { return .notPossible("Not for a manager.") }
            if p.choice == "salary" {
                guard sub.member?.payBasis == "hour", sub.member?.weeklyHours == nil else { return .notPossible("They are not paid by the hour for a full week.") }
                _ = StaffTalks.offerFixedSalary(&s, companyID: co.id, staffID: id, data: data)
                return .ok("\(name) is on a fixed salary now.")
            }
            switch StaffProfile.setPayModel(&s, companyID: co.id, staffID: id, mode: p.choice, data: data) {
            case .changed:
                if p.amount > 0, p.choice != "fix" { _ = StaffProfile.setCommissionRate(&s, companyID: co.id, staffID: id, rate: p.amount) }
                return .ok(p.choice == "com" ? "\(name) is on commission only: no base pay." : p.choice == "mix" ? "\(name) is on salary and commission." : "\(name) is on a fixed salary.")
            case .resigned: return .resigned("\(name) will not work on commission only and resigns.")
            case .notSales: return .notPossible("Only selling jobs have a commission plan.")
            case .unknown: return .notPossible("They no longer work here.")
            }
        case .bonus where p.choice.hasPrefix("plan:"):
            guard sub.member != nil, let l = WorkerBonus.level(String(p.choice.dropFirst(5))) else { return .notPossible("That is not a bonus plan.") }
            _ = WorkerBonus.set(&s, companyID: co.id, staffID: id, level: l.id)
            return .ok(l.isNone ? "\(name) is on no bonus plan." : "\(name) is on the \(l.name.lowercased()).")
        case .bonus:
            if sub.isManager {
                guard p.amount >= s.managerProfitShare(ofBusiness: s.companies[sub.ci].id) else { return .notPossible("A profit share is not cut in a contract talk.") }
                ManagerModel.setManagerProfitBonus(&s, companyID: co.id, share: p.amount)
                return .ok("\(name) now gets \(Int(saturating: (min(0.3, p.amount) * 100).rounded()))% of each month's profit.")
            }
            guard StaffProfile.setCommissionRate(&s, companyID: co.id, staffID: id, rate: p.amount) else { return .notPossible("Not possible on this pay basis.") }
            return .ok("Commission is \(Int(saturating: (p.amount * 100).rounded()))% of their sales.")
        case .benefits:
            if p.choice == "ownCar" {
                guard let bd = data.catalog[co.type], let role = sub.member?.role, PersonalEquipment.canUseOwnCar(role: role, bd, tables: data.catalog.tables) else { return .notPossible("This job does not use a car for work.") }
                _ = PersonalEquipment.toggleOwnCar(&s, companyID: co.id, staffID: id, set: p.amount != 0)
                return .ok(p.amount != 0 ? "\(name) uses their own car; mileage is paid." : "\(name) drives a company car.")
            }
            if p.choice.hasPrefix("exp:") {
                let xid = String(p.choice.dropFirst(4))
                guard let x = StaffExpenses.item(xid), StaffExpenses.set(&s, companyID: co.id, staffID: id, item: xid, on: p.amount != 0) else { return .notPossible("That expense does not exist for their job.") }
                return .ok("\(x.name) is now \(p.amount != 0 ? "paid" : "stopped") for \(name).")
            }
            guard let (perk, group) = perkChoice(p.choice) else { return .notPossible("That is not a benefit.") }
            guard StaffPerks.set(&s, companyID: co.id, perk: perk.id, on: p.amount != 0, group: group) else { return .notPossible("\(perk.name) cannot be given to that group.") }
            if perk.id == "car", p.amount != 0 { CompanyCarPerk.sync(&s, companyIndex: sub.ci, data: data) }
            return .ok("\(perk.name) is now \(p.amount != 0 ? "on" : "off") for " + (group.flatMap { StaffPerks.roleGroup($0)?.name.lowercased() } ?? "the company") + ".")
        case .term:
            guard let m = sub.member else { return .notPossible("Not for a manager.") }
            if p.choice == "perm" {
                guard FixedTerm.isFixed(m) else { return .notPossible("The contract is permanent already.") }
                _ = FixedTerm.set(&s, companyID: co.id, staffID: id, weeks: nil)
                return .ok("\(name) is on a permanent contract now.")
            }
            if p.choice.hasPrefix("seasons:"), let n = Int(p.choice.dropFirst(8)), n > 0 {
                let months = m.value("seas").array.map { $0.int }
                guard !months.isEmpty, let end = StaffTalks.seasonEnd(months: months, fromWeek: s.week, occurrences: n) else { return .notPossible("Only a seasonal worker can be hired for a number of seasons.") }
                var st = s[staffAt: sub.ci]
                if let k = st.firstIndex(where: { $0.id == id }) { st[k].set("ft", end); st[k].set("ftl", max(1, end - s.week)); st[k].set("fts", s.week); s[staffAt: sub.ci] = st }
                return .ok("\(name)'s seasonal contract runs for \(n) \(n == 1 ? "season" : "seasons"), until week \(end).")
            }
            guard p.choice.hasPrefix("fixed:"), let weeks = Int(p.choice.dropFirst(6)), Hiring.workingFixedTermWeeks.contains(weeks) else { return .notPossible("That is not a contract term you can agree.") }
            if !FixedTerm.isFixed(m), FixedTerm.wantsPermanent(sub.person) { return .unwilling("\(name) wants security and will not take a fixed-term job in place of a permanent one.") }
            if let why = FixedTerm.renewalBlock(World(state: s, data: data).labour(co), m, weeks: weeks, now: s.week) { return .notPossible(why) }
            _ = FixedTerm.set(&s, companyID: co.id, staffID: id, weeks: weeks, anyLength: true)
            let end = s[staffAt: sub.ci].first { $0.id == id }.flatMap { FixedTerm.endWeek($0) } ?? 0
            return .ok("\(name) is on a fixed term until week \(end).")
        case .notice:
            guard sub.member != nil else { return .notPossible("Not for a manager.") }
            let weeks = Int(max(0, p.amount))
            guard weeks == 0 || rules.noticeExtra.contains(weeks) else { return .notPossible("That is not a notice period you can agree.") }
            edit { m in if weeks == 0 { m.raw.removeValue(forKey: "nx") } else { m.set("nx", weeks) } }
            return .ok(weeks == 0 ? "\(name) is on the notice the law sets." : "\(name) now has \(weeks) weeks more notice, both ways.")
        case .move:
            guard let to = Int(p.choice), to != co.id else { return .notPossible("Choose where they go.") }
            if sub.isManager {
                guard ManagerModel.move(&s, fromCompanyID: co.id, toCompanyID: to, data: data) else { return .notPossible("They cannot move there.") }
                return .ok("\(name) now manages \(s.company(to)?.name ?? "the other company").")
            }
            let building = AssetRef(kind: .building, id: to)
            guard sub.member != nil, s.locationRecords(ofBusiness: co.id).contains(where: { $0.ref == building }) else { return .notPossible("They cannot move there.") }
            s.assignStaff(personID: id, toBuilding: building)
            return .ok("\(name) now works at the other location.")
        }
    }

    public enum Reply: Equatable, Sendable {
        case agreed(String)
        case counter(amount: Double, isFinal: Bool, String)
        case settled(String)
        case delayed(untilWeek: Int, String)
        case declined(String)
        case unwilling(String)
        case resigned(String)
        case notPossible(String)

        public var changedTerms: Bool {
            switch self { case .agreed, .settled, .resigned: return true; default: return false }
        }
    }

    public static func propose(_ s: inout GameState, companyID: Int, personID: Int, proposal p: Proposal, data: GameData) -> Reply {
        guard let sub = subject(s, companyID: companyID, personID: personID) else { return .notPossible("This person no longer works here.") }
        let existing = openTalk(s, personID: personID).flatMap { $0.proposal.topic == p.topic && ($0.proposal.choice == p.choice || p.topic != .promotion) ? $0 : nil }
        var talk = existing ?? Talk(opener: .employer, proposal: p, week: s.week)
        func finish() { if existing != nil { close(&s, personID: personID) } }
        if p.topic == .payRise, talk.isRequest, talk.ask > 0 { return negotiateRise(&s, sub, p.amount, talk: &talk, data: data) }
        if p.topic == .promotion {
            var neg = talk.neg
            let out = ManagerModel.offerPromotion(&s, companyID: companyID, personID: personID, post: p.choice, monthlyWage: p.amount, terms: p.terms, negotiation: &neg, data: data)
            switch out {
            case .accepted(let text):
                finish()
                ContractHistory.record(&s, companyID: companyID, staffID: personID, kind: "role", text: text)
                return .agreed(text)
            case .unavailable(let text): return .notPossible(text)
            case .counter(let ask, let text):
                talk.neg = neg; talk.week = s.week; talk.offered = p.amount; talk.proposal.amount = ask; talk.proposal.terms = p.terms; talk.proposal.choice = p.choice
                talk.isFinal = neg.round >= Negotiation.patience(rank: sub.rank, temperament: Hiring.temperament(of: sub.person))
                store(talk, &s, personID: personID)
                return .counter(amount: ask, isFinal: talk.isFinal, text)
            }
        }
        switch applyFinal(&s, sub, p, data: data) {
        case .ok(let text):
            var text = text
            if p.topic == .payRise, let m = sub.member {
                let need = StaffTalks.raiseNeeded(role: m.role, tables: data.catalog.tables)
                if p.amount < need { text += " It is less than the \(Int(saturating: (need * 100).rounded()))% people feel as a raise, so they stay unhappy." }
            }
            finish()
            return .agreed(text)
        case .notPossible(let why): return .notPossible(why)
        case .unwilling(let why): return .unwilling(why)
        case .resigned(let why): finish(); return .resigned(why)
        }
    }

    static func negotiateRise(_ s: inout GameState, _ sub: Subject, _ offer: Double, talk: inout Talk, data: GameData) -> Reply {
        let id = sub.person.id
        guard offer > 0 else { return .notPossible("A raise has to be more than nothing.") }
        let first = ManagerModel.firstName(sub.person.name)
        func take(_ settled: Bool) -> Reply {
            let done = applyFinal(&s, sub, Proposal(.payRise, amount: offer), data: data)
            close(&s, personID: id)
            if case .ok(let text) = done { return settled ? .settled("\(first) takes it, but it is not what they hoped for. \(text)") : .agreed(text) }
            if case .notPossible(let why) = done { return .notPossible(why) }
            return .notPossible("The raise could not be given.")
        }
        if offer >= talk.ask - 1e-9 { return take(false) }
        let t = Hiring.temperament(of: sub.person)
        let position = Negotiation.position(opening: talk.ask, direction: .higher, temperament: t, key: "raise:\(id)")
        let reply = Negotiation.respond(offer: offer, position: position, temperament: t, rank: sub.rank, state: &talk.neg, week: s.week, step: 0.005, random: &s.random)
        talk.offered = offer; talk.week = s.week
        func ask(_ amount: Double, final: Bool, _ text: String) -> Reply {
            talk.proposal.amount = amount; talk.isFinal = final
            store(talk, &s, personID: id)
            return .counter(amount: amount, isFinal: final, text)
        }
        func pct(_ x: Double) -> String { NumberStyle.home.number(x * 100, decimals: 1) }
        switch reply.answer {
        case .accept: return take(false)
        case .counter(let c):
            return ask(c.amount, final: c.isFinal, c.isFinal ? "\(first): that is the least I can accept, +\(pct(c.amount))%." : "\(first): I was hoping for more than that. Could we say +\(pct(c.amount))%?")
        case .refuse: return ask(position.opening, final: false, "\(first): that is far from what I hoped for. I am asking for +\(pct(position.opening))%.")
        case .walkAway: return take(true)
        }
    }

    static func employeeAsks(_ s: inout GameState, companyIndex i: Int, staffID: Int, topic: Topic, data: GameData) {
        guard let k = s[staffAt: i].firstIndex(where: { $0.id == staffID }), let n = s.people[staffID] else { return }
        let co = s.companies[i], m = s.staff(of: co)[k]
        let w = World(state: s, data: data), cur = w.currency(co)
        let roleName = data.catalog.tables.roles[m.role]?.name ?? m.role
        var talk: Talk
        var title = "", body = "", agree = "", kind = ""
        var st = s[staffAt: i]
        switch topic {
        case .payRise:
            st[k].set("askW", s.week)
            let lastRaise = m.raw["lr"].map { $0.isNull ? m.hiredWeek : $0.int } ?? m.hiredWeek
            let years = (s.week - lastRaise) / 52
            let big = max(StaffTalks.raiseNeeded(role: m.role, tables: data.catalog.tables), 0.06)
            let why = s.week - lastRaise >= 52 ? "It has been \(years > 1 ? "\(years) years" : "a year") since my last raise." : "I have looked around, and people doing my job earn more."
            talk = Talk(opener: .employee, proposal: Proposal(.payRise, amount: big), week: s.week); talk.ask = big; talk.reason = why
            title = "\(n.name) asks about pay at \(co.name)"; body = "\(why) I like it here and would like to stay. Could we look at my pay? (\(roleName))"
            agree = "+\(Int(saturating: jsRound(big * 100)))% · +\(cur.display(m.monthlyWage * big))/month"; kind = "payask"
        case .payBasis:
            st[k].set("fixAskW", s.week)
            talk = Talk(opener: .employee, proposal: Proposal(.payBasis, choice: "salary"), week: s.week)
            let months = Int(saturating: jsRound(Double(s.week - m.hiredWeek) / 4.35))
            talk.reason = "I have been here \(months) months and the work goes well. I would like a fixed monthly salary instead of being paid by the hour, so I know what comes in each month."
            title = "\(n.name) asks for a fixed salary at \(co.name)"; body = talk.reason
            agree = "\(cur.display(cur.roundedStep(m.monthlyWage, about: 100)))/month, a full week"; kind = "fixask"
        case .promotion:
            st[k].set("promAskW", s.week)
            guard let post = ManagerModel.promotionPosts(s, companyID: co.id, personID: staffID, data: data).first(where: { $0.kind == "role" && $0.blocked.isEmpty }) else { s[staffAt: i] = st; return }
            talk = Talk(opener: .employee, proposal: Proposal(.promotion, amount: post.ask, choice: post.id), week: s.week); talk.ask = post.ask
            talk.reason = "I have grown in this job and I am ready for more. I would like to be \(post.title.lowercased())."
            title = "\(n.name) asks for a promotion at \(co.name)"; body = talk.reason + " I would ask about \(cur.display(post.ask)) a month for it."
            agree = "\(post.title) · \(cur.display(post.ask))/month"; kind = "promoask"
        case .hours:
            st[k].set("hoursAskW", s.week)
            let now = m.weeklyHours ?? StaffModel.fullWeekHours
            let target = max(rules.minHours, (now * rules.keepShare).rounded())
            guard target < now else { s[staffAt: i] = st; return }
            talk = Talk(opener: .employee, proposal: Proposal(.hours, amount: target, choice: "hours"), week: s.week); talk.ask = target
            talk.reason = "The long weeks are wearing me down. Could I work \(Int(target)) hours instead of \(Int(saturating: now.rounded()))?"
            title = "\(n.name) asks for shorter hours at \(co.name)"; body = talk.reason
            agree = "\(Int(target)) hours a week" + (m.payBasis == "fix" ? ", same pay" : ", pay follows the hours"); kind = "hoursask"
        default: s[staffAt: i] = st; return
        }
        s[staffAt: i] = st
        store(talk, &s, personID: staffID)
        if topic == .promotion || topic == .hours, let mid = s.companies[i].managerID, let boss = s.people[mid] {
            let r = leaveToManager(&s, companyID: co.id, personID: staffID, data: data)
            if r.changedTerms { return }
            body += " \(boss.name) could not decide this within their authority, so it comes to you."
        }
        s.addMessage(kind: "ask", from: n.name, title: title, body: body, companyID: co.id, tone: "n", status: "open",
                     options: [.option("Agree", agree), .option("Delay \(rules.delayWeeks) weeks", "Say you will decide later. If you do not, they feel turned down."), .option("Decline", "Disappointed. They may start looking around.")],
                     action: "staffx", data: .object(["t": .string(kind), "sid": .number(Double(staffID)), "ask": .number(talk.proposal.amount), "post": .string(talk.proposal.choice)]), expiresWeek: s.week + 3)
    }

    static func requestTrigger(_ m: StaffMember, _ n: Person, company co: Company, week: Int, salesRoles: Set<String>, tenure ten: Double) -> StaffEvent? {
        guard m.noticeWeeks == 0, m.value("flag").isNull, !m.flag("seas") else { return nil }
        func due(_ key: String, _ every: Int) -> Bool { let w = m.int(key); return w == 0 || week - w >= every }
        if Int(ten) >= rules.promotionTenure, rules.promotionPersonalities.contains(n.str("pers")), StaffTalks.skill(m, n, salesRoles: salesRoles) >= rules.promotionSkill,
           due("promAskW", rules.promotionEvery), n.num("promoNo") <= Double(week) { return .promotionAsk(staffID: m.id) }
        if m.tiredness >= rules.tired, due("hoursAskW", rules.hoursEvery), (m.weeklyHours ?? StaffModel.fullWeekHours) * rules.keepShare >= rules.minHours { return .hoursAsk(staffID: m.id) }
        return nil
    }

    public enum Decision: Equatable, Sendable {
        case accept
        case counter(Double)
        case delay
        case decline
        case promise(StaffPromises.Draft)
    }

    public static func respond(_ s: inout GameState, companyID: Int, personID: Int, decision: Decision, data: GameData) -> Reply {
        guard let sub = subject(s, companyID: companyID, personID: personID) else { return .notPossible("This person no longer works here.") }
        guard let talk = openTalk(s, personID: personID), talk.isRequest else { return .notPossible("There is no request from them to answer.") }
        return respond(&s, sub, talk, decision, data: data)
    }

    static func respond(_ s: inout GameState, _ sub: Subject, _ talk0: Talk, _ decision: Decision, data: GameData) -> Reply {
        var talk = talk0
        let id = sub.person.id, p = talk.proposal
        let first = ManagerModel.firstName(sub.person.name)
        switch decision {
        case .accept:
            var go = p
            if p.topic == .promotion { go.amount = max(p.amount, talk.ask) }
            let out: Reply
            if p.topic == .promotion {
                var neg = Negotiation.State()
                let r = ManagerModel.offerPromotion(&s, companyID: s.companies[sub.ci].id, personID: id, post: p.choice, monthlyWage: go.amount, terms: p.terms, negotiation: &neg, data: data)
                if case .accepted(let text) = r { out = .agreed(text); ContractHistory.record(&s, companyID: s.companies[sub.ci].id, staffID: id, kind: "role", text: text) } else if case .unavailable(let text) = r { out = .notPossible(text) } else { out = .notPossible("They want more for this job.") }
            } else {
                switch applyFinal(&s, sub, go, data: data, refuses: false) {
                case .ok(let text): out = .agreed(text)
                case .notPossible(let why): out = .notPossible(why)
                case .unwilling(let why): out = .unwilling(why)
                case .resigned(let why): out = .resigned(why)
                }
            }
            if out.changedTerms { close(&s, personID: id) }
            if p.topic == .payRise || p.topic == .promotion, out.changedTerms, let k = s[staffAt: sub.ci].firstIndex(where: { $0.id == id }) {
                var st = s[staffAt: sub.ci]; st[k].happyUntilWeek = max(st[k].happyUntilWeek, s.week + 26); s[staffAt: sub.ci] = st
            }
            return out
        case .counter(let x):
            var offer = p
            offer.amount = x
            if p.topic == .payRise { return negotiateRise(&s, sub, x, talk: &talk, data: data) }
            return propose(&s, companyID: s.companies[sub.ci].id, personID: id, proposal: offer, data: data)
        case .delay:
            talk.delayUntil = s.week + rules.delayWeeks
            store(talk, &s, personID: id)
            return .delayed(untilWeek: talk.delayUntil, "You told \(first) you will answer within \(rules.delayWeeks) weeks. If you do not, \(first) will feel turned down.")
        case .decline:
            let text = declineRequest(&s, sub, talk, data: data)
            close(&s, personID: id)
            return .declined(text)
        case .promise(let draft):
            return promise(&s, sub, draft, closing: true)
        }
    }

    static func declineRequest(_ s: inout GameState, _ sub: Subject, _ talk: Talk, data: GameData) -> String {
        let first = ManagerModel.firstName(sub.person.name)
        if sub.isManager {
            ManagerModel.declineManagerRaise(&s, companyIndex: sub.ci)
            return "\(first) is disappointed. The mood drops, and they may look for another job."
        }
        StaffTalks.markDenied(&s, companyIndex: sub.ci, staffID: sub.person.id)
        if let k = s[staffAt: sub.ci].firstIndex(where: { $0.id == sub.person.id }) {
            var st = s[staffAt: sub.ci]; st[k].happyUntilWeek = 0; s[staffAt: sub.ci] = st
        }
        let after = QuitRisk.band(quitYear(s, companyID: s.companies[sub.ci].id, personID: sub.person.id, data: data))
        let reaction = StaffBehaviour.afterRefusal(&s, companyIndex: sub.ci, staffID: sub.person.id)
        return "\(first) feels turned down" + (after.map { ", and is now \($0.words)" } ?? "") + (reaction.map { "; \(first) \($0)." } ?? ".")
    }

    @discardableResult
    public static func promise(_ s: inout GameState, companyID: Int, personID: Int, draft: StaffPromises.Draft) -> Reply {
        guard let sub = subject(s, companyID: companyID, personID: personID) else { return .notPossible("This person no longer works here.") }
        return promise(&s, sub, draft, closing: openTalk(s, personID: personID) != nil)
    }

    static func promise(_ s: inout GameState, _ sub: Subject, _ d: StaffPromises.Draft, closing: Bool) -> Reply {
        let first = ManagerModel.firstName(sub.person.name)
        guard d.isPlausible else { return .notPossible("A promise needs a date between a week and three years away and, for a benefit or a percentage, what exactly is promised.") }
        let cid = s.companies[sub.ci].id
        guard StaffPromises.make(&s, companyID: cid, personID: sub.person.id, draft: d) != nil else { return .notPossible("Something like that is already promised to \(first).") }
        if closing { close(&s, personID: sub.person.id) }
        ContractHistory.record(&s, companyID: cid, staffID: sub.person.id, kind: "promise", text: "Promised: " + StaffPromises.text(for: d, now: s.week))
        if Hiring.temperament(of: sub.person).id == "stubborn", HashedRandom.first("prom:\(sub.person.id):\(s.week)") < 0.35 {
            return .agreed("\(first) takes the promise, but says they will believe it when they see it.")
        }
        if let k = s[staffAt: sub.ci].firstIndex(where: { $0.id == sub.person.id }) {
            var st = s[staffAt: sub.ci]; st[k].happyUntilWeek = max(st[k].happyUntilWeek, s.week + 13); s[staffAt: sub.ci] = st
        }
        return .agreed("\(first) accepts your word: \(StaffPromises.text(for: d, now: s.week))")
    }

    public static func leaveToManager(_ s: inout GameState, companyID: Int, personID: Int, data: GameData) -> Reply {
        guard let sub = subject(s, companyID: companyID, personID: personID), !sub.isManager else { return .notPossible("This person no longer works here.") }
        guard let talk = openTalk(s, personID: personID), talk.isRequest else { return .notPossible("There is no request from them to answer.") }
        let co = s.companies[sub.ci]
        guard let h = handler(s, companyID: companyID, data: data) else { return .notPossible("This company has no manager with authority to decide it. It stays with you.") }
        let before = sub.member?.monthlyWage ?? 0
        var t = s
        _ = applyFinal(&t, sub, talk.proposal, data: data)
        let extra = (subject(t, companyID: companyID, personID: personID)?.member?.monthlyWage ?? before) - before
        guard managerMayDecide(co, extraMonthly: max(0, extra), s, data: data) else {
            return .notPossible("This is above \(h.name)'s limit of \(World(state: s, data: data).currency(co).display(h.payLimit)) a month for pay and promotions. It stays with you.")
        }
        let r = respond(&s, sub, talk, .accept, data: data)
        if r.changedTerms { s.note("\(h.name) agreed \(sub.person.name)'s request at \(co.name) within their authority.", tone: "n", companyID: co.id) }
        return r
    }

    static func answerMessage(_ s: inout GameState, message m: Message, option idx: Int, data: GameData) {
        guard let i = s.companyIndex(m.companyID) else { return }
        let d = m.value("data"), sid = d["sid"].int
        guard let sub = subject(s, companyID: s.companies[i].id, personID: sid) else { return }
        var talk = openTalk(s, personID: sid)
        if talk == nil {
            let topic: Topic = d["t"].string == "fixask" ? .payBasis : d["t"].string == "promoask" ? .promotion : d["t"].string == "hoursask" ? .hours : .payRise
            var t = Talk(opener: .employee, proposal: Proposal(topic, amount: d["ask"].double, choice: topic == .payBasis ? "salary" : d["post"].string), week: s.week)
            t.ask = d["ask"].double
            if topic == .hours { t.proposal.choice = "hours" }
            talk = t
        }
        guard let tk = talk else { return }
        _ = respond(&s, sub, tk, idx == 0 ? .accept : idx == 1 ? .delay : .decline, data: data)
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        for ci in s.companies.indices where s.companies[ci].status.isLive {
            var ids = s[staffAt: ci].map { $0.id }
            if let mid = s.companies[ci].managerID { ids.append(mid) }
            for id in ids {
                guard let n = s.people[id], let talk = talk(of: n) else { continue }
                if talk.delayUntil > 0, s.week >= talk.delayUntil, talk.isRequest, let sub = subject(s, companyID: s.companies[ci].id, personID: id) {
                    let text = declineRequest(&s, sub, talk, data: data)
                    s.note("\(sub.person.name) waited for your answer and heard nothing: \(text)", tone: "bad", companyID: s.companies[ci].id)
                    close(&s, personID: id)
                } else if talk.delayUntil == 0, s.week - max(talk.week, talk.neg.week) > Negotiation.memoryWeeks {
                    close(&s, personID: id)
                }
            }
        }
        for id in s.people.keys.sorted() {
            guard let n = s.people[id], n.employerID == 0, let talk = talk(of: n), talk.delayUntil == 0,
                  s.week - max(talk.week, talk.neg.week) > Negotiation.memoryWeeks else { continue }
            close(&s, personID: id)
        }
    }
}
