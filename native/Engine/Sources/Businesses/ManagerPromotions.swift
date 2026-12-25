import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {

    public struct PromotionPost: Identifiable, Equatable {
        public var id: String
        public var title: String
        public var place: String
        public var kind: String
        public var companyID: Int
        public var base: Double
        public var ask: Double
        public var blocked: String = ""
    }

    public enum PromotionOutcome: Equatable {
        case accepted(String)
        case counter(Double, String)
        case unavailable(String)
    }

    public struct PromotionTerms: Equatable, Sendable {
        public var authority: Int = 1
        public var level: Authority {
            get { Authority(rawValue: min(2, max(0, authority))) ?? .withinBudget }
            set { authority = newValue.rawValue }
        }
        public var sharesPercent: Double = 0
        public init(authority: Int = 1, sharesPercent: Double = 0) {
            self.authority = authority; self.sharesPercent = sharesPercent
        }
    }

    static let fixedManagerDuties = ["hire", "buy"]
    static let fixedExecutiveDuties = ["quality", "coach", "hire"]
    static let hqForRole: [String: String] = ["hr": "hr", "acct": "acc", "lawyer": "law", "analyst2": "ana", "analyst": "ana", "marketer": "mkt", "buyer": "proc", "consult": "strat", "designer": "mkt"]
    static let hqForManager = ["perf", "strat", "proc", "hr"]

    struct Candidate { var co: Company; var n: Person; var isManager: Bool; var pay: Double; var role: String; var skill: Double }

    static func skillOf(_ s: GameState, _ m: StaffMember, _ n: Person, data: GameData) -> Double { StaffTalks.skill(m, n, salesRoles: data.catalog.tables.salesRoles) }

    static func candidate(_ s: GameState, companyID: Int, personID: Int, data: GameData) -> Candidate? {
        guard let co = s.company(companyID), let n = s.people[personID] else { return nil }
        if co.managerID == personID, let bd = data.catalog[co.type] { return Candidate(co: co, n: n, isManager: true, pay: s.managerWage(ofBusiness: co.id), role: "mgr", skill: jsRound(quality(co, bd, people: s.people) * 100)) }
        guard let m = s.staff(of: co).first(where: { $0.id == personID }) else { return nil }
        return Candidate(co: co, n: n, isManager: false, pay: m.monthlyWage, role: m.role, skill: skillOf(s, m, n, data: data))
    }

    static func managerBase(_ s: GameState, _ c: Company, data: GameData) -> Double {
        Wages.market(role: data.catalog[c.type]?.standardStaff.first?.role ?? "helper", company: c, state: s, data: data) * 1.55
    }

    public static func promotionPosts(_ s: GameState, companyID: Int, personID: Int, data: GameData) -> [PromotionPost] {
        guard let c = candidate(s, companyID: companyID, personID: personID, data: data), let bd = data.catalog[c.co.type] else { return [] }
        let tables = data.catalog.tables, co = c.co
        var out: [PromotionPost] = []
        func ask(_ base: Double) -> Double { World(state: s, data: data).currency(co).roundedStep(max(c.pay * 1.12, base * (0.85 + c.skill / 300)), about: 500) }
        if !c.isManager {
            let curBase = tables.roles[c.role]?.baseMonthlyWage ?? 0
            var seen = Set<String>()
            for r in (bd.standardStaff.map { $0.role } + ["lead"]) where seen.insert(r).inserted {
                guard r != c.role, let role = tables.roles[r], role.baseMonthlyWage > curBase * 1.04 else { continue }
                let base = Wages.market(role: r, company: co, state: s, data: data) * (0.8 + c.skill / 200)
                out.append(PromotionPost(id: "role:\(r)", title: role.name, place: co.name, kind: "role", companyID: co.id, base: base, ask: ask(base)))
            }
        }
        let candidates = s.companies.filter { ($0.status == .open || $0.status == .setup) && $0.managerID == nil && data.catalog[$0.type]?.family != "club" }
        for x in ([co] + candidates.filter { $0.id != co.id }.prefix(4)) where x.managerID == nil && !(x.id == co.id && c.isManager) {
            guard let t = data.catalog[x.type] else { continue }
            let base = managerBase(s, x, data: data)
            out.append(PromotionPost(id: "mgr@\(x.id)", title: title(t), place: x.name, kind: "mgr", companyID: x.id, base: base, ask: ask(base)))
        }
        let hk = c.isManager ? hqForManager : (hqForRole[c.role].map { [$0] } ?? [])
        for k in hk {
            guard let r = Headquarters.role(k, data) else { continue }
            let room = Headquarters.room(s, role: k, data: data)
            let off = room == .ok ? "" : room == .have ? "Already filled" : room == .office ? "Needs an office" : room == .homeoffice ? "Needs a bigger main office" : room == .desks ? "No free desk" : room == .locked ? "Opens when you run \(Headquarters.unlockText(k))" : "Not possible"
            let base = playerBase(s, data, r.monthlyPay)
            var p = PromotionPost(id: "hq:\(k)", title: r.title, place: "Your main office", kind: "exec", companyID: co.id, base: base, ask: ask(base))
            p.blocked = off
            out.append(p)
        }
        return out
    }
    static func playerBase(_ s: GameState, _ data: GameData, _ v: Double) -> Double { playerCurrency(s, data).scaledPrice(v) }

    static func promotionNeed(_ post: PromotionPost, terms: PromotionTerms) -> Double {
        var need = post.ask
        if post.kind != "role" { need *= 1 + (terms.authority == 2 ? -0.03 : terms.authority == 0 && post.kind == "exec" ? 0.03 : 0) }
        return need
    }

    static func promotionExtras(_ s: GameState, _ c: Candidate, terms: PromotionTerms, data: GameData) -> Double {
        terms.sharesPercent > 0 ? max(0, Valuation.companyValue(c.co, state: s, trades: data.catalog)) * terms.sharesPercent / 100 / 36 : 0
    }

    public static func offerPromotion(_ s: inout GameState, companyID: Int, personID: Int, post key: String, monthlyWage w: Double, terms: PromotionTerms = PromotionTerms(),
                                      negotiation talk: inout Negotiation.State, data: GameData) -> PromotionOutcome {
        guard let c = candidate(s, companyID: companyID, personID: personID, data: data), let post = promotionPosts(s, companyID: companyID, personID: personID, data: data).first(where: { $0.id == key }) else { return .unavailable("This post is not open.") }
        if !post.blocked.isEmpty { return .unavailable(post.blocked) }
        let first = firstName(c.n.name)
        let need = promotionNeed(post, terms: terms)
        let extras = promotionExtras(s, c, terms: terms, data: data)
        let cur = World(state: s, data: data).currency(c.co)
        func accept(grudging: Bool) -> PromotionOutcome {
            talk = Negotiation.State()
            var msg = applyPromotion(&s, c, post: post, wage: w, terms: terms, data: data)
            if grudging, let ci = s.companyIndex(companyID) {
                msg += " \(first) takes it, but feels underpaid for the job."
                if c.isManager { s.companies[ci].set(CompanyKey.mood, max(0, mood(s.companies[ci]) - 5)) }
                else if let k = s[staffAt: ci].firstIndex(where: { $0.id == personID }) { var st = s[staffAt: ci]; st[k].happyUntilWeek = 0; s[staffAt: ci] = st }
            }
            return .accepted(msg)
        }
        if w + extras >= need { return accept(grudging: false) }
        let t = Hiring.temperament(of: c.n)
        let position = Negotiation.position(reservation: need, direction: .higher, temperament: t, key: "promo:\(personID):\(key)")
        let reply = Negotiation.respond(offer: w + extras, position: position, temperament: t, rank: post.kind == "role" && !c.isManager ? "worker" : "manager",
                                        state: &talk, week: s.week, step: cur.stepSize(about: 500), random: &s.random)
        func wage(for figure: Double) -> Double { max(w, cur.roundedStep(figure - extras, about: 500)) }
        switch reply.answer {
        case .accept: return accept(grudging: false)
        case .counter(let k):
            let ask = wage(for: k.amount)
            return .counter(ask, k.isFinal ? "That is my last word on this: \(cur.amount(ask)) a month." : "I was hoping for more for this job. Make it \(cur.amount(ask)) and we have a deal.")
        case .refuse:
            let ask = wage(for: position.opening)
            return .counter(ask, "That is not much for this much responsibility. I would want \(cur.amount(ask)) a month.")
        case .walkAway: return accept(grudging: true)
        }
    }

    @discardableResult
    static func giveShares(_ s: inout GameState, companyID: Int, personID: Int, percent: Double) -> String {
        guard let i = s.companyIndex(companyID), let n = s.people[personID] else { return "" }
        let total = CapTable.table(s.companies[i]).total
        let moved = CapTable.award(&s, i, percent: min(percent, s.companies[i].ownership - 1), to: n.name, extra: ["npc": .number(Double(personID)), "mood": 70])
        let pct = Double(moved) / Double(total) * 100
        if moved <= 0 { return "" }
        return " \(firstName(n.name)) now owns \(Figures.percentPoints(pct, decimals: 0)) of \(s.companies[i].name)."
    }

    static func applyPromotion(_ s: inout GameState, _ c: Candidate, post: PromotionPost, wage w: Double, terms u: PromotionTerms, data: GameData) -> String {
        guard var n = s.people[c.n.id], let ci = s.companyIndex(c.co.id) else { return "Something went wrong." }
        defer { StaffPromises.noticeChange(&s, companyID: c.co.id) }
        let co = s.companies[ci]
        let first = firstName(n.name)
        let cur = World(state: s, data: data).currency(co)
        let duties: [String] = post.kind == "exec" ? fixedExecutiveDuties : post.kind == "mgr" ? fixedManagerDuties : []
        let k11: JSONValue = .object(["post": .string(post.id), "t": .string(post.title), "wage": .number(w), "duties": .array(duties.map { .string($0) }), "auth": .number(Double(u.authority)),
                                      "w0": .number(Double(s.week)), "from": .object(["co": .number(Double(co.id)), "role": .string(c.role)])])
        let shares = u.sharesPercent > 0 && co.ownership > u.sharesPercent
        if post.kind == "role" {
            let role = String(post.id.dropFirst(5))
            guard let k = s.staff(of: co).firstIndex(where: { $0.id == n.id }) else { return "Something went wrong." }
            var staff = s.staff(of: co)
            staff[k].set("role", role); staff[k].monthlyWage = w; staff[k].set("nr", 8); staff[k].set("promo", staff[k].num("promo") + 1); staff[k].lastRaiseWeek = s.week; StaffTalks.noteRaise(&staff[k], week: s.week)
            s[staffAt: ci] = staff
            n.role = role; n.set("k11", k11); n.set("p11", .null)
            s.people[n.id] = n
            return "\(first) is now \(post.title.lowercased()) at \(co.name)." + (shares ? giveShares(&s, companyID: co.id, personID: n.id, percent: u.sharesPercent) : "")
        }
        if post.id.hasPrefix("mgr@") {
            guard let ti = s.companyIndex(post.companyID), s.companies[ti].managerID == nil else { return "That company already has a manager." }
            if n.value("stats").isNull { ensureStats(&n, role: c.role) }
            n.role = "manager"; n.set("k11", k11); n.set("p11", .null)
            leaveJob(&s, c)
            appoint(&s, companyIndex: ti, person: n, wage: w, data: data)
            setAuthority(&s, companyID: post.companyID, authority: u.level)
            s.companies[ti].set(CompanyKey.mood, max(mood(s.companies[ti]), 62))
            s.note("\(first) now manages \(s.companies[ti].name) on \(cur.amount(w)) a month.", tone: "good", companyID: post.companyID)
            return "\(first) now manages \(s.companies[ti].name)." + (shares ? giveShares(&s, companyID: post.companyID, personID: n.id, percent: u.sharesPercent) : "")
        }
        if n.value("stats").isNull { ensureStats(&n, role: c.role) }
        n.set("k11", k11); n.set("p11", .null)
        s.people[n.id] = n
        let had = c.isManager ? co.name : nil
        leaveJob(&s, c)
        var ok = false
        if post.id.hasPrefix("hq:") {
            let role = String(post.id.dropFirst(3))
            if Headquarters.room(s, role: role, data: data) == .ok {
                var nn = s.people[n.id]!; nn.employerID = -3; s.people[n.id] = nn
                s.hireHeadOfficeStaff(personID: n.id, role: role, name: n.name, monthlyWage: w)
                ok = true
            }
        }
        if !ok {
            var nn = s.people[n.id]!; nn.employerID = 0; s.people[n.id] = nn
            return "Something blocked the move. Check that your office has a free desk."
        }
        var tail = ""
        if let had = had {
            if GrowthPaths.installSuccessor(&s, companyID: co.id, data: data) {  } else if fillManager(&s, companyID: co.id, by: n.name, why: "\(first) moved up to \(post.title.lowercased())", data: data) == nil { s.note("\(had) has no manager now. Find one, or run it yourself.", tone: "bad", companyID: co.id) }
        }
        if shares { tail = giveShares(&s, companyID: co.id, personID: n.id, percent: u.sharesPercent) }
        return "\(first) is now \(post.title)." + tail
    }

    static func leaveJob(_ s: inout GameState, _ c: Candidate) {
        guard let ci = s.companyIndex(c.co.id) else { return }
        if c.isManager {
            s.clearManager(ofBusiness: s.companies[ci].id)
            let a = s.companies[ci].value(CompanyKey.authority)
            s.companies[ci].set(CompanyKey.authority, Authority.record(.asksFirst, chosen: Authority.isChosen(a), keeping: a))
            s.companies[ci].ownerHours = 40
        } else { s[staffAt: ci] = s[staffAt: ci].filter { $0.id != c.n.id } }
        if var n = s.people[c.n.id] { n.employerID = 0; s.people[n.id] = n }
    }

    public struct Estimate: Equatable, Sendable, Identifiable {
        public var id: String
        public var low: Double
        public var high: Double
    }

    public struct PersonFacts: Equatable, Sendable {
        public var isManager = false
        public var cost = 0.0
        public var skill = 0.0
        public var gain = 0.0
        public var warnings = 0
        public var late = 0
        public var salesBefore: Double?
        public var salesNow: Double?
        public var profitBefore: Double?
        public var profitNow: Double?
        public var rating = 0.0
        public var staffMood = ""
        public var staff = 0
        public var estimates: [Estimate] = []
        public var potential: Estimate?
        public var tier: Int?
    }

    public struct PersonReport: Equatable, Sendable {
        public var facts = PersonFacts()
        public var preparedByAnalyst: Bool
        public var sections: [(title: String, lines: [(label: String, value: String)])]
        public var verdict: String
        public static func == (a: PersonReport, b: PersonReport) -> Bool { a.facts == b.facts && a.preparedByAnalyst == b.preparedByAnalyst && a.verdict == b.verdict && a.sections.count == b.sections.count }
    }

    public static func personReport(_ s: GameState, companyID: Int, personID: Int, data: GameData) -> PersonReport? {
        guard let c = candidate(s, companyID: companyID, personID: personID, data: data) else { return nil }
        let ana = Headquarters.has(s, "ana")
        let co = c.co, cur = World(state: s, data: data).currency(co)
        var sections: [(String, [(String, String)])] = []
        var score = 0.0
        var facts = PersonFacts()
        facts.isManager = c.isManager
        facts.cost = c.pay
        facts.skill = c.skill
        if c.isManager {
            let h = co.activityHistory, mi = GameCalendar.monthIndex(week: co.int(CompanyKey.managerStartWeek))
            let bef = Array(h.filter { $0.monthIndex < mi }.suffix(3)), aft = Array(h.filter { $0.monthIndex >= mi }.suffix(3))
            func av(_ L: [ActivityMonth], _ f: (ActivityMonth) -> Double) -> Double? { L.isEmpty ? nil : L.reduce(0) { $0 + f($1) } / Double(L.count) }
            let rb = av(bef) { $0.revenue }, ra = av(aft) { $0.revenue }, pb = av(bef) { $0.profit }, pa = av(aft) { $0.profit }
            sections.append(("Results", [("Revenue before", rb.map { cur.amount($0) } ?? "-"), ("Revenue now", ra.map { cur.amount($0) } ?? "-"), ("Profit before", pb.map { cur.amount($0) } ?? "-"), ("Profit now", pa.map { cur.amount($0) } ?? "-"),
                                          ("Customer rating", NumberStyle.home.number(Pricing.rating(co), decimals: 1)), ("Staff mood", mood(co) < 40 ? "Unhappy" : mood(co) < 60 ? "Uneasy" : mood(co) < 80 ? "Content" : "Happy"), ("Staff", "\(s.staff(of: co).count) people")]))
            facts.salesBefore = rb
            facts.salesNow = ra
            facts.profitBefore = pb
            facts.profitNow = pa
            facts.rating = Pricing.rating(co)
            facts.staffMood = mood(co) < 40 ? "Unhappy" : mood(co) < 60 ? "Uneasy" : mood(co) < 80 ? "Content" : "Happy"
            facts.staff = s.staff(of: co).count
            score = c.skill + (h.suffix(3).allSatisfy { $0.profit > 0 } && !h.isEmpty ? 8 : -8)
        } else if let m = s.staff(of: co).first(where: { $0.id == personID }) {
            sections.append(("Work", [("Costs you", cur.amount(m.monthlyWage) + "/mo"), ("Performance now", StandingWords.reputation(c.skill)), ("Better since they started", m.skillGain >= 5 ? "Clearly better" : m.skillGain > 0.5 ? "A little better" : "No change"),
                                      ("Warnings", "\(m.int("warn"))"), ("Late this quarter", "\(m.int("late"))")]))
            facts.gain = m.skillGain
            facts.warnings = m.int("warn")
            facts.late = m.int("late")
            score = c.skill * 0.6 + leadership(c.n) * 40
        }
        var verdict = ""
        if ana {
            var n = c.n
            if n.value("stats").isNull { ensureStats(&n, role: c.role) }
            let st = n.value("stats")
            func estimate(_ key: String, _ v: Double, _ i: Int) -> Estimate {
                let e = 10.0, r = HashedRandom.first("ar11:\(n.id):\(i):\(s.week / 13)")
                let c0 = v + (r - 0.5) * e
                return Estimate(id: key, low: clamp(c0 - e / 2, 0, 100).rounded(.down), high: clamp(c0 + e / 2, 0, 100).rounded(.down))
            }
            func range(_ v: Double, _ i: Int) -> String {
                let found = estimate("", v, i)
                return "\(Int(found.low))-\(Int(found.high))"
            }
            facts.estimates = ["ops", "people", "sales", "fin", "risk"].enumerated().map { estimate($0.element, st[$0.element].double, $0.offset) }
            facts.potential = c.n.potential.map { estimate("potential", $0, 9) }
            facts.tier = score >= 72 ? 0 : score >= 58 ? 1 : score >= 45 ? 2 : 3
            sections.append(("Leadership estimate", ["ops", "people", "sales", "fin", "risk"].enumerated().map { (teamStatNames[$0.element] ?? $0.element, range(st[$0.element].double, $0.offset)) }))
            if let pot = c.n.potential { sections[sections.count - 1].1.append(("Could reach", range(pot, 9))) }
            verdict = score >= 72 ? "Ready for a bigger job. Strong across the board." : score >= 58 ? "Could grow into a bigger job with support." : score >= 45 ? "Better kept where they are for now." : "Not ready. Results and skills point the other way."
        }
        return PersonReport(facts: facts, preparedByAnalyst: ana, sections: sections.map { ($0.0, $0.1.map { (label: $0.0, value: $0.1) }) }, verdict: verdict)
    }
}
