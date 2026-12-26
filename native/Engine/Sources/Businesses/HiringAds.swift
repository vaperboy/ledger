import Foundation
import GameCore
import Countries
import Employees
import Finance

public enum JobAds {
    public enum PostResult: Equatable, Sendable {
        case posted(fee: Double, expectedApplicants: Int)
        case notEnoughCash(fee: Double)
        case missingRecord(String)
        case notPossible(String)
    }

    public static let adDays = 28
    public static let keepWeeks = 8

    public static func orgNumber(_ s: GameState, companyID: Int) -> String {
        var r = HashedRandom("\(s.seed):org:\(companyID)")
        func digits(_ n: Int) -> String { (0..<n).map { _ in String(Int(r.next() * 10) % 10) }.joined() }
        return "55" + digits(4) + "-" + digits(4)
    }

    public static func form(_ s: GameState, companyID: Int) -> (companyName: String, orgNumber: String)? {
        guard let co = s.company(companyID) else { return nil }
        return (co.name, co.name.isEmpty ? "" : orgNumber(s, companyID: companyID))
    }

    public static func fee(_ s: GameState, companyID: Int, role: String, data: GameData) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        let cur = World(state: s, data: data).currency(co)
        return jsRound(cur.scaledPrice(800) * sizeFactor(s, co) * roleFactor(role, data: data))
    }

    static func sizeFactor(_ state: GameState, _ co: Company) -> Double { 1 + 0.05 * Double(min(40, PremisesExtras.heads(state, co))) }
    static func roleFactor(_ role: String, data: GameData) -> Double {
        let t = data.catalog.tables.roles
        let ref = max(1, t["helper"]?.baseMonthlyWage ?? 1)
        return clamp((t[role]?.baseMonthlyWage ?? ref) / ref, 0.6, 3)
    }

    public static func expectedApplicants(_ s: GameState, _ co: Company, data: GameData, salt: String = "") -> Int {
        let cur = World(state: s, data: data).currency(co)
        let heads = Double(min(40, PremisesExtras.heads(s, co)))
        let revenue = co.lastWeekRevenue > 0 ? log10(1 + co.lastWeekRevenue / max(1, cur.scaledPrice(1000))) * 1.2 : 0
        var r = HashedRandom("\(s.seed):adn:\(co.id):\(s.week):\(salt)")
        let jitter = Int(r.next() * 3) - 1
        return max(1, Int(saturating: (2 + heads * 0.5 + co.reputation / 25 + revenue).rounded()) + jitter)
    }

    static func list(_ co: Company) -> [JSONValue] { co.value("apl").array }

    public static func applicantIDs(_ s: GameState, companyID: Int) -> [Int] {
        guard let co = s.company(companyID) else { return [] }
        return list(co).compactMap { e in
            guard let p = s.people[e["id"].int], p.employerID == 0, s.week - e["w"].int <= keepWeeks else { return nil }
            return p.id
        }
    }

    public static func post(_ s: inout GameState, companyID: Int, role: String, data: GameData) -> PostResult {
        guard let ci = s.companyIndex(companyID), (s.companies[ci].status == .open || s.companies[ci].status == .setup) else { return .notPossible("This company is not open.") }
        let r = role.trimmingCharacters(in: .whitespaces)
        guard !r.isEmpty else { return .notPossible("Name the role.") }
        guard let f = form(s, companyID: companyID), !f.companyName.isEmpty, !f.orgNumber.isEmpty else { return .missingRecord("The ad needs the company name and organisation number.") }
        if (s.companies[ci].value("ads").array).contains(where: { $0["role"].string == r && s.week * 7 + s.day - $0["d0"].int < adDays }) { return .notPossible("An ad for this role is already running.") }
        let fee = fee(s, companyID: companyID, role: r, data: data)
        guard s.cash >= fee else { return .notEnoughCash(fee: fee) }
        guard Payments.companyPays(&s, companyID: companyID, amount: fee, category: "oth", label: "Job ad: \(r)") else { return .notEnoughCash(fee: fee) }
        let n = expectedApplicants(s, s.companies[ci], data: data, salt: r)
        var rnd = HashedRandom("\(s.seed):adt:\(companyID):\(s.week):\(s.day):\(r)")
        let days = (0..<n).map { _ in 1 + Int(rnd.next() * Double(adDays - 1)) }.sorted()
        var ads = s.companies[ci].value("ads").array
        ads.append(.object(["role": .string(r), "d0": .number(Double(s.week * 7 + s.day)), "at": .array(days.map { .number(Double($0)) }), "got": 0, "fee": .number(fee)]))
        if ads.count > 12 { ads.removeFirst(ads.count - 12) }
        s.companies[ci].set("ads", .array(ads))
        return .posted(fee: fee, expectedApplicants: n)
    }

    static let waitKey = "waits"
    public static let waitDays = 7

    public static func waits(_ co: Company) -> [JSONValue] { co.value(waitKey).array }

    public static func wait(_ s: inout GameState, companyID: Int, role: String, data: GameData) -> Bool {
        guard let ci = s.companyIndex(companyID), !role.isEmpty, !waits(s.companies[ci]).contains(where: { $0["role"].string == role }) else { return false }
        let wage = Wages.market(role: role, company: s.companies[ci], state: s, data: data)
        s.companies[ci].set(waitKey, .array(waits(s.companies[ci]) + [.object(["role": .string(role), "d0": .number(Double(s.week * 7 + s.day)), "wage": .number(wage)])]))
        return true
    }

    static func settleWaits(_ s: inout GameState, data: GameData) {
        let today = s.week * 7 + s.day
        for ci in s.companies.indices where !s.companies[ci].value(waitKey).isNull {
            let held = waits(s.companies[ci])
            let due = held.filter { today - $0["d0"].int >= waitDays }
            if due.isEmpty { continue }
            s.companies[ci].set(waitKey, .array(held.filter { today - $0["d0"].int < waitDays }))
            for one in due {
                let role = one["role"].string
                let now = Wages.market(role: role, company: s.companies[ci], state: s, data: data)
                let world = World(state: s, data: data)
                let money = world.currency(s.companies[ci])
                let title = world.catalog.tables.roles[role]?.name.lowercased() ?? role
                s.note("A week has passed. The going wage for \(title) is now \(money.amount(now)) a month, it was \(money.amount(one["wage"].double)).", companyID: s.companies[ci].id)
            }
        }
    }

    public static func runDay(_ s: inout GameState, data: GameData) {
        settleWaits(&s, data: data)
        let today = s.week * 7 + s.day
        for ci in s.companies.indices where (s.companies[ci].status == .open || s.companies[ci].status == .setup) && !s.companies[ci].value("ads").isNull {
            var ads = s.companies[ci].value("ads").array
            var changed = false
            for k in ads.indices {
                let at = ads[k]["at"].array.map { $0.int }
                var got = ads[k]["got"].int
                let elapsed = today - ads[k]["d0"].int
                while got < at.count, at[got] <= elapsed {
                    arrive(&s, companyIndex: ci, role: ads[k]["role"].string, agency: false, boost: 0, data: data)
                    got += 1; changed = true
                }
                ads[k]["got"] = .number(Double(got))
            }
            let live = ads.filter { $0["got"].int < $0["at"].array.count || today - $0["d0"].int < adDays }
            if changed || live.count != ads.count {
                s.companies[ci].set("ads", .array(live))
            }
        }
    }

    static func arrive(_ s: inout GameState, companyIndex ci: Int, role: String, agency: Bool, boost: Double, data: GameData) {
        let co = s.companies[ci]
        var p = Hiring.generateCandidate(role: role, company: co, tier: agency ? "mid" : nil, faces: true, state: &s, data: data)
        if agency {
            p.skill = min(97, p.skill + boost); p.claimedSkill = min(98, p.claimedSkill + boost)
            p.set("ag", 1)
            s.people[p.id] = p
        }
        var l = s.companies[ci].value("apl").array
        l.append(.object(["id": .number(Double(p.id)), "w": .number(Double(s.week)), "role": .string(role), "ag": .number(agency ? 1 : 0)]))
        l.removeAll { s.week - $0["w"].int > keepWeeks || (s.people[$0["id"].int]?.employerID ?? 0) != 0 }
        s.companies[ci].set("apl", .array(l))
        let roleName = data.catalog.tables.roles[role]?.name ?? role
        let id = s.addDeskNotice("hr", company: s.companies[ci], data: data, from: p.name, title: "\(p.name) applied for \(roleName)", body: "\(p.name) answered your \(agency ? "agency search" : "ad") for \(roleName) at \(s.companies[ci].name). See the applicants.", tone: "n", sev: 1)
        if let k = s.messages.firstIndex(where: { $0.id == id }) { s.messages[k].set("data", .object(["pid": .number(Double(p.id)), "kind": "applicant"])) }
    }
}

public enum Agency {
    public enum EngageResult: Equatable, Sendable {
        case engaged(fee: Double, suggestions: [Int])
        case notEnoughCash(fee: Double)
        case missingRecord(String)
        case notPossible(String)
    }

    public static let salaryShare = 0.08
    public static let months = 24
    public static let immediate = 3
    public static let laterWeeks = 3
    public static let skillBoostImmediate = 6.0
    public static let skillBoostLater = 12.0

    public static let feeMultiple = 8.0
    public static func fee(_ s: GameState, companyID: Int, role: String, data: GameData) -> Double {
        jsRound(JobAds.fee(s, companyID: companyID, role: role, data: data) * feeMultiple)
    }

    public static func engage(_ s: inout GameState, companyID: Int, role: String, data: GameData) -> EngageResult {
        guard let ci = s.companyIndex(companyID), (s.companies[ci].status == .open || s.companies[ci].status == .setup) else { return .notPossible("This company is not open.") }
        let r = role.trimmingCharacters(in: .whitespaces)
        guard !r.isEmpty else { return .notPossible("Name the role.") }
        guard let f = JobAds.form(s, companyID: companyID), !f.companyName.isEmpty else { return .missingRecord("The agency needs the company name and organisation number.") }
        let fee = fee(s, companyID: companyID, role: r, data: data)
        guard s.cash >= fee, Payments.companyPays(&s, companyID: companyID, amount: fee, category: "oth", label: "Agency: \(r)") else { return .notEnoughCash(fee: fee) }
        var ids: [Int] = []
        for _ in 0..<immediate {
            let before = Set(s.people.keys)
            JobAds.arrive(&s, companyIndex: ci, role: r, agency: true, boost: skillBoostImmediate, data: data)
            ids.append(contentsOf: s.people.keys.filter { !before.contains($0) })
        }
        var ag = s.companies[ci].value("agency").array
        ag.append(.object(["role": .string(r), "d0": .number(Double(s.week * 7 + s.day)), "got": 0]))
        if ag.count > 8 { ag.removeFirst(ag.count - 8) }
        s.companies[ci].set("agency", .array(ag))
        return .engaged(fee: fee, suggestions: ids.sorted())
    }

    public static func runDay(_ s: inout GameState, data: GameData) {
        let today = s.week * 7 + s.day
        for ci in s.companies.indices where (s.companies[ci].status == .open || s.companies[ci].status == .setup) && !s.companies[ci].value("agency").isNull {
            var ag = s.companies[ci].value("agency").array
            for k in ag.indices {
                var got = ag[k]["got"].int
                let elapsed = today - ag[k]["d0"].int
                while got < laterWeeks, elapsed >= 7 * (got + 1) {
                    JobAds.arrive(&s, companyIndex: ci, role: ag[k]["role"].string, agency: true, boost: skillBoostLater + 2 * Double(got), data: data)
                    got += 1
                }
                ag[k]["got"] = .number(Double(got))
            }
            s.companies[ci].set("agency", .array(ag.filter { $0["got"].int < laterWeeks }))
        }
    }

    static func markHire(_ m: inout StaffMember, person n: Person, week: Int) {
        guard !n.value("ag").isNull, n.int("ag") == 1 else { return }
        m.set("agPct", salaryShare)
        m.set("agEnd", week + Int(saturating: (Double(months) * 52 / 12).rounded()))
    }

    public static func monthly(_ s: inout GameState, data: GameData) {
        for ci in s.companies.indices where (s.companies[ci].status == .open || s.companies[ci].status == .setup) {
            let due = s[staffAt: ci].filter { $0.num("agPct") > 0 && s.week < $0.int("agEnd") }
            for m in due {
                let amount = jsRound(m.monthlyWage * m.num("agPct"))
                guard amount > 0 else { continue }
                let name = s.people[m.id]?.name ?? "staff"
                Payments.companyPays(&s, companyID: s.companies[ci].id, amount: amount, category: "oth", label: "Agency fee: \(name)")
            }
        }
    }
}
