import Foundation
import GameCore
import Countries
import Employees
import Finance

public struct WorkplaceInfo: Equatable, Sendable {
    public var capacity: Int?
    public var used: Int
    public var free: Int?
    public var placeKind: String
    public var note: String
}

public enum Workplaces {
    public static let squareMetresPerPlace = 9.0
    public static let smallestOffice = 2
    public static let homePlaces = 3

    public enum WorkMode: String, Sendable { case onSite, mobile, remote }

    static let mobileRoles: Set<String> = ["cleaner", "plumb", "elec", "labour", "carp", "foreman", "handy", "estate", "instr", "tutor", "event", "av", "engineer",
                                           "guard", "insadv", "mortadv", "sales", "photog", "carwash", "tcons", "consult", "farmh", "courier", "driver", "truckd"]
    static let remoteRoles: Set<String> = ["dev", "designer", "marketer", "acct", "lawyer", "paralegal", "projc", "hr", "architect", "analyst", "ittech"]

    public static func mode(role: String) -> WorkMode { mobileRoles.contains(role) ? .mobile : remoteRoles.contains(role) ? .remote : .onSite }
    public static func needsPlace(role: String) -> Bool { mode(role: role) == .onSite }

    public static func places(kind: String, squareMetres m2: Double) -> Int? {
        switch kind {
        case "office": return max(smallestOffice, Int(saturating: (m2 / squareMetresPerPlace).rounded(.down)))
        case "home": return homePlaces
        default: return nil
        }
    }

    static func kind(_ s: GameState, _ co: Company, _ bd: Trade?) -> String {
        if let bd, PremisesExtras.isHomeTrade(bd) { return PremisesExtras.isAtHome(s, co, bd) ? "home" : PremisesExtras.placeKind(bd) }
        if let k = s.premises(of: co).kind { return k }
        return bd?.premisesKind ?? "none"
    }

    static func area(_ s: GameState, _ co: Company, _ bd: Trade?) -> Double {
        let m2 = s.locationRecords(ofBusiness: co.id).filter { $0.detail[BuildingDetail.movingIn] == nil }.reduce(0) { $0 + s.premises(of: $1).squareMetres }
        if m2 > 0 { return m2 }
        guard let bd else { return 0 }
        return max(10, jsRound(bd.premisesM2 * co.size))
    }

    public static func info(_ state: GameState, _ co: Company, data: GameData) -> WorkplaceInfo {
        let bd = data.catalog[co.type]
        let k = kind(state, co, bd)
        let used = PremisesExtras.onSiteHeads(state, co)
        guard let cap = places(kind: k, squareMetres: area(state, co, bd)) else {
            return WorkplaceInfo(capacity: nil, used: used, free: nil, placeKind: k, note: "No limit on how many people work here.")
        }
        let word = k == "home" ? "places at home" : "office places"
        return WorkplaceInfo(capacity: cap, used: used, free: max(0, cap - used), placeKind: k, note: "\(cap) \(word), \(used) in use.")
    }

    public static func hireBlock(_ state: GameState, _ co: Company, role: String? = nil, data: GameData) -> String? {
        if let role, !needsPlace(role: role) { return nil }
        let i = info(state, co, data: data)
        guard let free = i.free, free <= 0 else { return nil }
        let at = i.placeKind == "home" ? "the home" : "the office"
        return "No free desk: \(at) seats \(i.capacity ?? 0) and all are taken. Move to bigger premises, or hire for a role that works at customers' sites or remotely."
    }

    public static func roomListing(_ s: GameState, companyID: Int, data: GameData) -> CompanySetup.Listing? {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], !s.premises(of: co).owned, !Stores.isMoving(s, businessID: companyID) else { return nil }
        let after = PremisesExtras.isHomeTrade(bd) ? PremisesExtras.placeKind(bd) : kind(s, co, bd)
        let need = PremisesExtras.onSiteHeads(s, co) + 1
        let fits = CompanySetup.listings(for: co, bd, World(state: s, data: data)).filter { l in
            guard let n = places(kind: after, squareMetres: l.squareMetres) else { return true }
            return n >= need && l.squareMetres > s.premises(of: co).squareMetres
        }
        return fits.min { $0.squareMetres * $0.rentFactor < $1.squareMetres * $1.rentFactor }
    }
}

public struct WorkerPromise: Equatable, Sendable, Identifiable {
    public var id: Int
    public var personID: Int
    public var companyID: Int
    public var kind: String
    public var text: String
    public var dueWeek: Int
    public var dueDate: GameCalendar.Date
    public var waits: Int
    public var patienceLeft: Int
    public var status: String
    public var isOpen: Bool
}

public enum PromiseReminders {
    public static let action = "prmr"
    public static let reminderWeeks = 2
    public static let waitWeeks = 3
    public static let maxWaits = 2
    public static let quitChance = 0.3

    static func worker(_ p: StaffPromises.Promise) -> WorkerPromise {
        WorkerPromise(id: p.id, personID: p.personID, companyID: p.companyID, kind: p.kind.title, text: p.text, dueWeek: p.dueWeek, dueDate: p.dueDate,
                      waits: p.renegotiations, patienceLeft: p.isOpen ? max(0, maxWaits - p.renegotiations) : 0, status: p.status.rawValue, isOpen: p.isOpen)
    }

    public static func promises(_ s: GameState, personID: Int, companyID: Int) -> [WorkerPromise] {
        StaffPromises.promises(s, personID: personID).filter { $0.companyID == companyID }.map(worker)
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        let ids = s.people.values.filter { $0.raw[StaffPromises.key] != nil }.map { $0.id }.sorted()
        for id in ids {
            guard let n = s.people[id] else { continue }
            let seen = Set(n.value("prmR").array.map { $0.string })
            var fresh: [String] = []
            for (p, _) in StaffPromises.records(n) where p.isOpen && p.companyID != 0 && s.week >= p.dueWeek - reminderWeeks {
                let tag = "\(p.id):\(p.dueWeek)"
                guard !seen.contains(tag), let co = s.company(p.companyID), (co.status == .open || co.status == .setup),
                      !StaffPromises.isGroup(s, companyID: p.companyID, personID: id),
                      co.managerID == id || s.staff(of: co).contains(where: { $0.id == id }) else { continue }
                fresh.append(tag)
                let left = max(0, maxWaits - p.renegotiations)
                let first = ManagerModelNames.first(n.name)
                var options: [JSONValue] = [.option("Keep it now", "Do what was promised.", effects: ["rep": .number(2)])]
                options.append(left > 0
                               ? .option("Ask to wait", "Moves the date by \(waitWeeks) weeks. \(first) loses some patience: \(left) wait\(left == 1 ? "" : "s") left.", effects: ["rep": .number(-1)])
                               : .option("Let it slide", "\(first) has waited long enough. They will feel let down and may leave.", effects: ["rep": .number(-5)]))
                s.postEvent(kind: "ask", from: n.name, title: "\(first) asks about your promise",
                             body: "\(first) was promised: \(p.text) It is due \(GameCalendar.dateString(week: p.dueWeek)).\(left == 0 ? " They have already waited twice." : "")",
                             companyID: p.companyID, tone: "n", status: "open", options: options, action: action,
                             data: .object(["pid": .number(Double(id)), "prid": .number(Double(p.id))]))
            }
            if !fresh.isEmpty, var n2 = s.people[id] {
                var all = n2.value("prmR").array
                all.append(contentsOf: fresh.map { .string($0) })
                if all.count > 24 { all.removeFirst(all.count - 24) }
                n2.set("prmR", .array(all))
                s.people[id] = n2
            }
        }
    }

    public static func answer(_ s: inout GameState, message m: Message, option idx: Int, data: GameData) {
        let d = m.value("data")
        let pid = d["pid"].int, prid = d["prid"].int
        if idx == 0 { _ = keepNow(&s, personID: pid, promiseID: prid, data: data) } else { _ = askToWait(&s, personID: pid, promiseID: prid, data: data) }
    }

    public enum Outcome: Equatable, Sendable { case kept, waited(newDueWeek: Int, patienceLeft: Int), letSlide, notPossible(String) }

    @discardableResult
    public static func keepNow(_ s: inout GameState, personID: Int, promiseID: Int, data: GameData) -> Outcome {
        guard let n = s.people[personID], let rec = StaffPromises.records(n).first(where: { $0.0.id == promiseID && $0.0.isOpen }) else { return .notPossible("That promise is not open.") }
        let p = rec.0
        if let ci = s.companyIndex(p.companyID), s[staffAt: ci].contains(where: { $0.id == personID }) {
            switch p.kind {
            case .salaryReview: StaffTalks.keptPromiseRaise(&s, companyIndex: ci, staffID: personID, percent: 0.05, data: data)
            case .promotion, .responsibility: StaffTalks.keptPromiseRaise(&s, companyIndex: ci, staffID: personID, percent: 0.04, data: data)
            case .training:
                if let c = StaffProfile.courses(s.companies[ci], data: data).first { _ = StaffProfile.takeCourse(&s, companyID: p.companyID, staffID: personID, courseID: c.id, data: data) }
            default: break
            }
        }
        StaffPromises.noticeChange(&s, companyID: p.companyID)
        if let n2 = s.people[personID] {
            var list = StaffPromises.records(n2)
            if let i = list.firstIndex(where: { $0.0.id == promiseID && $0.0.isOpen }) {
                var q = list[i].0
                q.status = .fulfilled; q.resolvedWeek = s.week
                list[i].0 = q
                StaffPromises.store(list, &s, personID: personID)
                StaffPromises.kept(&s, q, n2)
            }
        }
        return .kept
    }

    @discardableResult
    public static func askToWait(_ s: inout GameState, personID: Int, promiseID: Int, data: GameData) -> Outcome {
        guard let n = s.people[personID] else { return .notPossible("This person is gone.") }
        var list = StaffPromises.records(n)
        guard let i = list.firstIndex(where: { $0.0.id == promiseID && $0.0.isOpen }) else { return .notPossible("That promise is not open.") }
        var p = list[i].0
        if p.renegotiations >= maxWaits { return letSlide(&s, personID: personID, promiseID: promiseID, data: data) }
        p.renegotiations += 1
        p.dueWeek = max(p.dueWeek, s.week) + waitWeeks
        p.status = .pending
        if let r = p.text.range(of: " by ") { p.text = String(p.text[..<r.lowerBound]) + " by " + GameCalendar.dateString(week: p.dueWeek) + " (moved)." }
        list[i].0 = p
        StaffPromises.store(list, &s, personID: personID)
        let left = maxWaits - p.renegotiations
        if let ci = s.companyIndex(p.companyID), let k = s[staffAt: ci].firstIndex(where: { $0.id == personID }) {
            var st = s[staffAt: ci]
            st[k].happyUntilWeek = min(st[k].happyUntilWeek, s.week)
            if left == 0 { st[k].set("denied", max(1, s.week)) }
            s[staffAt: ci] = st
            if left == 0 {
                s.note("\(n.name) has run out of patience with the promise made to them.", tone: "bad", companyID: p.companyID)
                maybeQuit(&s, companyIndex: ci, personID: personID, promiseID: promiseID, data: data)
            }
        }
        return .waited(newDueWeek: p.dueWeek, patienceLeft: left)
    }

    @discardableResult
    static func letSlide(_ s: inout GameState, personID: Int, promiseID: Int, data: GameData) -> Outcome {
        guard let n = s.people[personID] else { return .notPossible("This person is gone.") }
        var list = StaffPromises.records(n)
        guard let i = list.firstIndex(where: { $0.0.id == promiseID && $0.0.isOpen }) else { return .notPossible("That promise is not open.") }
        var p = list[i].0
        p.status = .broken; p.resolvedWeek = s.week
        list[i].0 = p
        StaffPromises.store(list, &s, personID: personID)
        StaffPromises.broken(&s, p, n)
        if let ci = s.companyIndex(p.companyID) { maybeQuit(&s, companyIndex: ci, personID: personID, promiseID: promiseID, data: data) }
        return .letSlide
    }

    static func maybeQuit(_ s: inout GameState, companyIndex ci: Int, personID: Int, promiseID: Int, data: GameData) {
        guard s[staffAt: ci].contains(where: { $0.id == personID && $0.noticeWeeks == 0 }) else { return }
        if HashedRandom.first("prq:\(promiseID):\(personID)") < quitChance { StaffRoutine.handle(&s, companyIndex: ci, .quit(staffID: personID), data: data) }
    }
}

public struct RoleOption: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var isCore: Bool
    public var effect: String
    public var filled: Bool
}

public enum RoleEffects {
    public static let guardLossFactor = 0.35
    public static let marketingGain = 0.15
    public static let marketingGainOwnerAway = 0.30
    public static let ownerAwayHours = 20.0
    public static let accountantInspection = 0.10
    public static let cleanerInspection = 0.08
    public static let receptionistGain = 0.08

    struct Extra { var id: String; var effect: String }
    static func points(_ v: Double) -> Int { Int((v * 100).rounded()) }

    static let pairedRoles: [String: (other: String, words: String)] = [
        "acct": ("cleaner", " Adds to the cleaner's help."), "cleaner": ("acct", " Adds to the accountant's help.")]

    static let table: [String: Extra] = [
        "guard": Extra(id: "guard", effect: "Cuts losses from theft and shrinkage by 65%."),
        "marketer": Extra(id: "marketer", effect: "Ads reach \(points(marketingGain))% more people. \(points(marketingGainOwnerAway))% more if you work here under \(Int(ownerAwayHours)) hours a week."),
        "advisor": Extra(id: "advisor", effect: "Shows what a new product or service would do to profit and market share. Does not set prices."),
        "acct": Extra(id: "acct", effect: "Safety checks fine you less often (\(points(accountantInspection)) fewer in 100)."),
        "cleaner": Extra(id: "cleaner", effect: "Safety checks fine you less often (\(points(cleanerInspection)) fewer in 100)."),
        "recept": Extra(id: "recept", effect: "Ads and word of mouth make \(points(receptionistGain))% more people hear of you."),
    ]

    public static func extraIDs(forTrade bd: Trade) -> [String] {
        var out: [String]
        switch bd.family {
        case "svc": out = ["marketer", "acct", "recept", "cleaner"]
        case "venue": out = ["guard", "cleaner", "marketer", "recept", "acct"]
        case "retail": out = ["guard", "marketer", "cleaner", "acct"]
        case "logi", "rent": out = ["guard", "acct", "marketer", "recept"]
        case "project", "prod": out = ["acct", "marketer", "guard", "cleaner"]
        default: out = ["acct", "marketer", "recept"]
        }
        if !["fin", "energy"].contains(bd.family) { out.append("advisor") }
        return out
    }

    public static func filled(_ state: GameState, _ co: Company, _ roleID: String) -> Bool {
        state.staff(of: co).contains { $0.noticeWeeks == 0 && ($0.role == roleID || $0.str("duty") == roleID) }
    }

    public static func catalog(_ state: GameState, for co: Company, data: GameData) -> [RoleOption] {
        guard let bd = data.catalog[co.type] else { return [] }
        let t = data.catalog.tables.roles
        var seen = Set<String>()
        var out: [RoleOption] = []
        for (r, _) in bd.standardStaff where seen.insert(r).inserted {
            out.append(RoleOption(id: r, name: t[r]?.name ?? r, isCore: true, effect: "", filled: state.staff(of: co).contains { $0.role == r }))
        }
        let extras = extraIDs(forTrade: bd)
        for r in extras where seen.insert(r).inserted {
            let pair = pairedRoles[r].flatMap { extras.contains($0.other) ? $0.words : nil } ?? ""
            out.append(RoleOption(id: r, name: t[r]?.name ?? r, isCore: false, effect: (table[r]?.effect ?? "") + pair, filled: filled(state, co, r)))
        }
        return out
    }

    public static func shrinkFactor(_ state: GameState, _ co: Company) -> Double { filled(state, co, "guard") ? guardLossFactor : 1 }
    public static func awarenessFactor(_ state: GameState, _ co: Company) -> Double {
        var f = 1.0
        if filled(state, co, "marketer") { f += co.ownerHours < ownerAwayHours ? marketingGainOwnerAway : marketingGain }
        if filled(state, co, "recept") { f += receptionistGain }
        return f
    }
    public static func inspectionRelief(_ state: GameState, _ co: Company) -> Double { (filled(state, co, "acct") ? accountantInspection : 0) + (filled(state, co, "cleaner") ? cleanerInspection : 0) }
    public static func theftGrowthFactor(_ state: GameState, _ co: Company) -> Double { filled(state, co, "guard") ? 0.5 : 1 }

    @discardableResult
    public static func setDuty(_ s: inout GameState, companyID: Int, employeeID: Int, duty: String?, data: GameData) -> Bool {
        guard let ci = s.companyIndex(companyID), let k = s[staffAt: ci].firstIndex(where: { $0.id == employeeID }) else { return false }
        var st = s[staffAt: ci]
        if let d = duty, !d.isEmpty {
            guard catalog(s, for: s.companies[ci], data: data).contains(where: { $0.id == d }) else { return false }
            st[k].set("duty", d)
        } else {
            st[k].set("duty", .null)
        }
        s[staffAt: ci] = st
        return true
    }
}

public enum WorkVerdict: Equatable, Sendable {
    case better, expected, below

    public var sentence: String {
        switch self {
        case .better: return "Doing better than the pay leads you to expect."
        case .expected: return "About what the pay leads you to expect."
        case .below: return "Below what the pay leads you to expect."
        }
    }
}

public struct WorkerProfile: Equatable, Sendable {
    public var employeeID: Int
    public var name: String
    public var role: String
    public var roleName: String
    public var duty: String?
    public var monthlyWage: Double
    public var payBasis: String
    public var contract: EmploymentContract.Summary?
    public var hoursPerWeek: Double
    public var hoursWorked: Double
    public var weeksEmployed: Int
    public var promises: [WorkerPromise]
    public var mood: String
    public var moodGood: [String]
    public var moodBad: [String]
    public var performance: Double
    public var expectedPerformance: Double
    public var verdict: WorkVerdict
    public var meetsExpectation: Bool { verdict != .below }
    public var performanceNote: String
    public var skillStars: Int
    public var lastWeekHours: Double?
}

public enum WorkerProfiles {
    public static func expected(wage: Double, market: Double) -> Double { clamp(55 * wage / max(1, market), 20, 90) }

    public static func verdict(performance: Double, expected: Double) -> WorkVerdict {
        performance >= expected + 10 ? .better : performance >= expected - 5 ? .expected : .below
    }

    public static func profile(_ s: GameState, companyID: Int, employeeID: Int, data: GameData) -> WorkerProfile? {
        guard let co = s.company(companyID), let m = s.staff(of: co).first(where: { $0.id == employeeID }), let n = s.people[employeeID] else { return nil }
        let mood = StaffProfile.mood(s, companyID: companyID, staffID: employeeID, data: data)
        let hours = m.weeklyHours ?? StaffModel.fullWeekHours
        let weeks = max(0, s.week - m.hiredWeek)
        let perf = StaffModel.skill(m, person: n, salesRoles: data.catalog.tables.salesRoles)
        let market = StaffProfile.marketPay(s, co, m, data: data)
        let exp = expected(wage: m.monthlyWage + m.num("bnEma"), market: market)
        let result = verdict(performance: perf, expected: exp)
        return WorkerProfile(employeeID: employeeID, name: n.name, role: m.role, roleName: data.catalog.tables.roles[m.role]?.name ?? m.role,
                             duty: m.value("duty").isNull ? nil : m.str("duty"), monthlyWage: m.monthlyWage, payBasis: m.payBasis,
                             contract: EmploymentContract.summary(s, companyID: companyID, personID: employeeID, data: data), hoursPerWeek: hours,
                             hoursWorked: Double(weeks) * hours, weeksEmployed: weeks, promises: PromiseReminders.promises(s, personID: employeeID, companyID: companyID),
                             mood: mood?.word ?? "Content", moodGood: mood?.good ?? [], moodBad: mood?.bad ?? [], performance: perf, expectedPerformance: exp,
                             verdict: result, performanceNote: result.sentence,
                             skillStars: StaffProfile.stars(perf), lastWeekHours: m.lastWeekHours)
    }
}
