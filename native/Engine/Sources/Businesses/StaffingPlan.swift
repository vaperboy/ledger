import Employees
import Foundation
import GameCore
import Countries
import Finance

public enum StaffingPlan {
    public static let searchWeeks = 2
    static let recruitingFeeMonths = 0.4
    static let seasonalFeeMonths = 0.2
    static let maxTarget = 30
    public static let managerRole = "manager"
    static let seasonalKey = "seas"

    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String { seasonal ? "seasonal" : role }
        public var role: String
        public var roleName: String
        public var target: Int
        public var filled: Int
        public var leaving: Int
        public var vacancies: Int { max(0, target - filled) }
        public var weeksOpen: Int
        public var ownerSet: Bool
        public var seasonal: Bool
        public var hirerName: String
    }

    public struct OpenRole: Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var count: Int
    }

    public struct Places: Equatable, Sendable {
        public var filled: Int
        public var total: Int
        public var open: [OpenRole]
    }

    public static func places(_ rows: [Row]) -> Places? {
        let total = rows.reduce(0) { $0 + max(0, $1.target) }
        guard total > 0 else { return nil }
        let filled = rows.reduce(0) { $0 + min(max(0, $1.filled), max(0, $1.target)) }
        let open = rows.filter { $0.vacancies > 0 }.map { OpenRole(id: $0.id, name: $0.roleName, count: $0.vacancies) }
        return Places(filled: filled, total: total, open: open)
    }

    struct Hirer {
        var name: String
        var authority: Authority
        var mayGrow: Bool { authority.actsAlone }
    }

    static func hirer(_ s: GameState, _ co: Company, data: GameData) -> Hirer? {
        if let mid = co.managerID {
            let n = s.people[mid]
            let mayHire = n.map { ManagerModel.dutyAllows($0, "hire") } ?? true
            return Hirer(name: n?.name ?? "The manager", authority: mayHire ? ManagerModel.authority(of: co) : .asksFirst)
        }
        return nil
    }

    static func ownerTargets(_ co: Company) -> [String: JSONValue] { co.value(CompanyKey.staffingPlan)["t"].object }

    static func isStaffRole(_ role: String, data: GameData) -> Bool { data.catalog.tables.roles[role] != nil && Appointments.classify(role) != .assistant }

    static func targets(_ s: GameState, _ co: Company, _ bd: Trade, _ h: Hirer?, data: GameData) -> [String: Int] {
        var out: [String: Int] = [:]
        for (idx, st) in CompanySetup.standardStaff(bd, size: co.size).enumerated() where isStaffRole(st.role, data: data) {
            var n = st.count
            if idx == 0 && bd.ownerFillsFirstPost && co.managerID == nil && co.ownerHours >= 20 { n = max(0, n - 1) }
            out[st.role] = max(out[st.role] ?? 0, n)
        }
        for (role, want) in co.value("mgrBase")["roles"].object where isStaffRole(role, data: data) { out[role] = max(out[role] ?? 0, want.int) }
        let owner = ownerTargets(co)
        if let h = h, ManagerHiring.demandLimited(co), let role = ManagerModel.bottleneckRole(s, co, bd, data: data),
           isStaffRole(role, data: data), owner[role] == nil, ManagerHiring.heads(s, co, role: role).count >= (out[role] ?? 0) {
            let wage = Wages.market(role: role, company: co, state: s, data: data)
            if h.mayGrow, ManagerModel.hireShort(s, co, cost: wage * 12, data: data) <= 0 { out[role] = (out[role] ?? 0) + 1 }
        }
        for (role, v) in owner where role != seasonalKey && isStaffRole(role, data: data) { out[role] = v.int }
        if FarmFactory.handles(co.type), let first = bd.standardStaff.first?.role, owner[first] == nil {
            let others = out.filter { $0.key != first && FarmFactory.productionRoles.contains($0.key) }.reduce(0) { $0 + $1.value }
            let own = co.ownerHours >= FarmFactory.ownerHoursForAWorker ? 1 : 0
            out[first] = max(out[first] ?? 0, FarmFactory.workersNeeded(s, companyID: co.id) - others - own)
        }
        return out
    }

    static func permanentRows(_ s: GameState, _ co: Company, _ bd: Trade, _ h: Hirer?, data: GameData) -> [Row] {
        let tgt = targets(s, co, bd, h, data: data)
        let p = co.value(CompanyKey.staffingPlan)
        return tgt.keys.sorted().compactMap { role in
            let all = ManagerHiring.heads(s, co, role: role)
            let leaving = all.filter { ManagerHiring.departure(s, $0) != nil }.count
            let filled = all.count - leaving
            let target = tgt[role] ?? 0
            let opened = p["o"][role]
            let ownerSet = !p["t"][role].isNull
            guard target > 0 || filled > 0 || ownerSet else { return nil }
            return Row(role: role, roleName: data.catalog.tables.roles[role]?.name ?? role, target: target, filled: filled, leaving: leaving,
                       weeksOpen: target > filled && !opened.isNull ? max(0, s.week - opened.int) : 0, ownerSet: ownerSet, seasonal: false, hirerName: h?.name ?? "")
        }
    }

    static func seasonalRow(_ s: GameState, _ co: Company, _ bd: Trade, _ h: Hirer?, data: GameData) -> Row? {
        let cap = co.lastWeek.capacity
        let plan = ManagerModel.seasonalPlan(s, companyID: co.id, capacity: cap, data: data)
        let now = StaffTalks.month1(s.week), ahead = StaffTalks.month1(s.week + 3)
        let crew = s.staff(of: co).filter { m in m.value("seas").array.contains { $0.int == ahead || $0.int == now } }
        guard plan != nil || !crew.isEmpty, let role = plan?.role ?? crew.first?.role else { return nil }
        let set = co.value(CompanyKey.staffingPlan)["t"][seasonalKey]
        let target = plan.map { p in set.isNull ? ((h?.mayGrow ?? false) ? p.count : 0) : set.int } ?? crew.count
        return Row(role: role, roleName: data.catalog.tables.roles[role]?.name ?? role, target: target, filled: crew.count, leaving: 0, weeksOpen: 0,
                   ownerSet: !set.isNull, seasonal: true, hirerName: h?.name ?? "")
    }

    static func managerRow(_ s: GameState, _ co: Company, _ bd: Trade, _ h: Hirer?, data: GameData) -> Row? {
        let open = ManagerModel.needsManager(s, co, data: data)
        guard open || (co.managerID != nil && co.ownerHours <= 0) else { return nil }
        return Row(role: managerRole, roleName: ManagerModel.title(bd), target: 1, filled: open ? 0 : 1, leaving: 0,
                   weeksOpen: 0, ownerSet: false, seasonal: false, hirerName: "")
    }

    public static func plan(_ s: GameState, companyID: Int, data: GameData) -> [Row] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type], !bd.hasTrait("noStaff"), bd.family != "rent" else { return [] }
        let h = hirer(s, co, data: data)
        var rows = permanentRows(s, co, bd, h, data: data)
        if let r = seasonalRow(s, co, bd, h, data: data) { rows.append(r) }
        if let r = managerRow(s, co, bd, h, data: data) { rows.append(r) }
        return rows
    }

    static func write(_ s: inout GameState, _ ci: Int, _ change: (inout [String: JSONValue]) -> Void) {
        var d = s.companies[ci].value(CompanyKey.staffingPlan).object
        change(&d)
        s.companies[ci].set(CompanyKey.staffingPlan, d.isEmpty ? JSONValue.null : JSONValue.object(d))
    }

    @discardableResult
    public static func setTarget(_ s: inout GameState, companyID: Int, role: String, target: Int, seasonal: Bool = false, data: GameData) -> Bool {
        guard let ci = s.companyIndex(companyID), seasonal || isStaffRole(role, data: data) else { return false }
        let key = seasonal ? seasonalKey : role
        write(&s, ci) { d in
            var t = d["t"]?.object ?? [:]
            t[key] = .number(Double(min(maxTarget, max(0, target))))
            d["t"] = .object(t)
        }
        return true
    }

    @discardableResult
    public static func resetTarget(_ s: inout GameState, companyID: Int, role: String, seasonal: Bool = false) -> Bool {
        guard let ci = s.companyIndex(companyID) else { return false }
        let key = seasonal ? seasonalKey : role
        write(&s, ci) { d in
            var t = d["t"]?.object ?? [:]
            t[key] = nil
            if t.isEmpty { d["t"] = nil } else { d["t"] = .object(t) }
        }
        return true
    }

    static func searchDone(_ s: GameState, _ co: Company, role: String) -> Bool {
        let p = co.value(CompanyKey.staffingPlan)
        if !p["h"].isNull, p["h"].int == s.week { return false }
        let opened = p["o"][role]
        return !opened.isNull && s.week - opened.int >= searchWeeks
    }

    static func hired(_ s: inout GameState, companyIndex ci: Int, role: String, data: GameData) {
        let week = Double(s.week)
        write(&s, ci) { $0["h"] = .number(week) }
        payRecruiting(&s, companyID: s.companies[ci].id, role: role, months: recruitingFeeMonths, data: data)
    }

    public static func findingFee(_ s: GameState, companyID: Int, role: String, seasonal: Bool, data: GameData) -> Double {
        guard let co = s.company(companyID) else { return 0 }
        return jsRound(Wages.market(role: role, company: co, state: s, data: data) * (seasonal ? seasonalFeeMonths : recruitingFeeMonths))
    }

    public static func usualTarget(_ s: GameState, companyID: Int, role: String, data: GameData) -> Int {
        var plain = s
        resetTarget(&plain, companyID: companyID, role: role)
        return plan(plain, companyID: companyID, data: data).first { $0.role == role && !$0.seasonal }?.target ?? 0
    }

    public static func busyMonths(_ s: GameState, companyID: Int, data: GameData) -> [Int] {
        guard let co = s.company(companyID) else { return [] }
        return ManagerModel.seasonalBusyMonths(co, data: data)
    }

    public static func managerAsksFirst(_ s: GameState, companyID: Int, data: GameData) -> Bool {
        guard let co = s.company(companyID), let boss = hirer(s, co, data: data) else { return false }
        return boss.authority == .asksFirst || ManagerModel.asksFirst(co, kind: "hire")
    }

    static func payRecruiting(_ s: inout GameState, companyID: Int, role: String, months: Double, data: GameData) {
        guard let co = s.company(companyID) else { return }
        let fee = jsRound(Wages.market(role: role, company: co, state: s, data: data) * months)
        if fee > 0 { Payments.companyPays(&s, companyID: companyID, amount: fee, category: "oth", label: "Recruiting") }
    }

    public static func weekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices {
            let co = s.companies[i]
            guard co.status == .open, let bd = data.catalog[co.type], !bd.hasTrait("noStaff"), bd.family != "rent" else { continue }
            let h = hirer(s, co, data: data)
            let rows = permanentRows(s, co, bd, h, data: data)
            track(&s, i, rows)
            guard let boss = h else { continue }
            if trimOne(&s, i, rows, data: data) { continue }
            let owner = ownerTargets(co)
            let standing = Delegation.autoRehire(s, co)
            guard standing || !owner.isEmpty, !s.staff(of: co).isEmpty || !owner.isEmpty || FarmFactory.handles(co.type) else { continue }
            if !fillOne(&s, i, rows, boss, standing: standing, waitForSearch: true, data: data) { seasonalStep(&s, i, boss, data: data) }
        }
    }

    public static func openingFill(_ s: inout GameState, companyIndex ci: Int, data: GameData) -> Bool {
        let co = s.companies[ci]
        guard let bd = data.catalog[co.type], let boss = hirer(s, co, data: data) else { return false }
        let rows = permanentRows(s, co, bd, boss, data: data).filter { $0.vacancies > 0 }
        return fillOne(&s, ci, rows, boss, standing: true, waitForSearch: false, data: data)
    }

    static let idleUtilisation = 0.45
    static let idleWeeksBeforeTrim = 8
    static let idleKey = "lo"

    private static func trimOne(_ s: inout GameState, _ ci: Int, _ rows: [Row], data: GameData) -> Bool {
        let co = s.companies[ci]
        guard co.managerID != nil else { return false }
        let lw = co.lastWeek
        let idle = co.hasLastWeek && lw.capacity > 0 && lw.utilization < idleUtilisation
        let before = co.value(CompanyKey.staffingPlan)[idleKey].int
        let weeks = idle ? before + 1 : 0
        if weeks != before { write(&s, ci) { d in d[idleKey] = weeks > 0 ? JSONValue.number(Double(weeks)) : nil } }
        guard weeks >= idleWeeksBeforeTrim, let row = rows.filter({ $0.filled > $0.target }).max(by: { ($0.filled - $0.target, $1.role) < ($1.filled - $1.target, $0.role) }) else { return false }
        let crew = ManagerHiring.heads(s, co, role: row.role).filter { $0.noticeWeeks <= 0 }
        guard let leaver = crew.min(by: { (s.people[$0.id]?.skill ?? 0) < (s.people[$1.id]?.skill ?? 0) }) else { return false }
        let name = s.people[leaver.id]?.name ?? "A team member"
        write(&s, ci) { d in d[idleKey] = nil }
        ManagerModel.askOwner(&s, companyIndex: ci, kind: "letgo", staffID: leaver.id, cost: 0, title: "Let \(name) go from \(co.name)",
                              reason: "Customers filled under \(Figures.percent(idleUtilisation, decimals: 0)) of what the \(row.roleName.lowercased()) team can serve for \(idleWeeksBeforeTrim) weeks, so the extra hand is not needed", data: data)
        return true
    }

    static func track(_ s: inout GameState, _ ci: Int, _ rows: [Row]) {
        let before = s.companies[ci].value(CompanyKey.staffingPlan)["o"].object
        var open: [String: JSONValue] = [:]
        for r in rows where r.vacancies > 0 { open[r.role] = before[r.role] ?? .number(Double(s.week)) }
        guard open != before else { return }
        write(&s, ci) { d in if open.isEmpty { d["o"] = nil } else { d["o"] = .object(open) } }
    }

    static func hireOutlay(_ s: GameState, _ co: Company, role: String, data: GameData) -> Double {
        Wages.market(role: role, company: co, state: s, data: data) * (1 + recruitingFeeMonths)
    }

    private static func gapReason(_ row: Row) -> String {
        "the plan wants \(row.target) \(row.roleName.lowercased()) and \(row.filled) \(row.filled == 1 ? "is" : "are") in post"
    }

    private static func fillOne(_ s: inout GameState, _ ci: Int, _ rows: [Row], _ boss: Hirer, standing: Bool, waitForSearch: Bool, data: GameData) -> Bool {
        let co = s.companies[ci]
        let waiting = rows.filter { $0.vacancies > 0 && (!waitForSearch || $0.weeksOpen >= searchWeeks) && (standing || $0.ownerSet) }.sorted { ($0.weeksOpen, $1.role) > ($1.weeksOpen, $0.role) }
        guard let row = waiting.first(where: { ManagerHiring.verdict(s, companyID: co.id, role: $0.role, target: $0.target, data: data).allowed }) else { return false }
        let outlay = hireOutlay(s, co, role: row.role, data: data)
        switch ManagerModel.gate(s, co, power: .hire, amount: outlay, authority: boss.authority, data: data) {
        case .ask:
            ManagerModel.askOwner(&s, companyIndex: ci, kind: "fill", role: row.role, cost: outlay, title: "Hire a \(row.roleName.lowercased()) for \(co.name)", reason: gapReason(row), data: data)
            return false
        case .hold:
            let p = co.value(CompanyKey.staffingPlan)
            if p["w"].isNull || s.week - p["w"].int > 8 {
                let week = Double(s.week)
                write(&s, ci) { $0["w"] = .number(week) }
                s.note("\(co.name) is short of \(row.roleName.lowercased()) but cannot afford to take someone on yet.", tone: "bad", companyID: co.id)
            }
            return false
        case .go:
            return hire(&s, ci, row, waitForSearch: waitForSearch, data: data)
        }
    }

    @discardableResult
    static func hire(_ s: inout GameState, _ ci: Int, _ row: Row, waitForSearch: Bool, data: GameData) -> Bool {
        let co = s.companies[ci]
        let outlay = hireOutlay(s, co, role: row.role, data: data)
        let before = s
        guard let r = ManagerHiring.fill(&s, companyID: co.id, role: row.role, target: row.target, waitForSearch: waitForSearch, data: data) else { return true }
        s.note("\(co.name): \(r.person.name) hired as \(row.roleName.lowercased()) by the manager\(ManagerHiring.earlyNote(r.verdict)).", tone: "n", companyID: co.id)
        ManagerModel.recordAction(&s, companyIndex: ci, kind: "hire", title: "Hired \(r.person.name) as \(row.roleName.lowercased())", amount: outlay, reason: gapReason(row),
                                  gain: WeekEstimate.gain(from: before, to: s, companyID: co.id, data: data))
        return true
    }

    static func approvedHire(_ s: inout GameState, companyIndex ci: Int, role: String, data: GameData) {
        let co = s.companies[ci]
        guard let bd = data.catalog[co.type], let boss = hirer(s, co, data: data),
              let row = permanentRows(s, co, bd, boss, data: data).first(where: { $0.role == role && $0.vacancies > 0 }) else { return }
        hire(&s, ci, row, waitForSearch: false, data: data)
    }

    private static func seasonalStep(_ s: inout GameState, _ ci: Int, _ boss: Hirer, data: GameData) {
        let co = s.companies[ci]
        let cap = co.lastWeek.capacity
        guard let plan = ManagerModel.seasonalPlan(s, companyID: co.id, capacity: cap, data: data) else { return }
        let stamp = Double(GameCalendar.year(week: s.week + 3) * 12 + StaffTalks.month1(s.week + 3))
        var fl = co.value(CompanyKey.flags)
        guard fl["seasAt"].isNull || fl["seasAt"].double != stamp else { return }
        let set = co.value(CompanyKey.staffingPlan)["t"][seasonalKey]
        let count = set.isNull ? plan.count : set.int
        let monthly = plan.monthlyCost / Double(max(1, plan.count)) * Double(count)
        func done() { fl["seasAt"] = .number(stamp); s.companies[ci].set(CompanyKey.flags, fl) }
        if count <= 0 { done(); return }
        if ManagerModel.hireShort(s, co, cost: monthly / Double(count) * Double(plan.months.count), data: data) > 0 { return }
        done()
        let roleName = (data.catalog.tables.roles[plan.role]?.name ?? plan.role).lowercased()
        let when = StaffTalks.seasonText(plan.months)
        guard !set.isNull || ManagerModel.gate(s, co, power: .hire, amount: monthly, authority: boss.authority, data: data) == .go else {
            s.note("A busy season is coming at \(co.name) (\(when)). \(boss.name) would need \(count) seasonal \(roleName)\(count > 1 ? "s" : ""); set the crew size in the staffing plan to go ahead.", tone: "n", companyID: co.id)
            return
        }
        let got = ManagerModel.hireSeasonalCrew(&s, companyID: co.id, role: plan.role, months: plan.months, count: count, data: data)
        guard got > 0 else { return }
        let cur = World(state: s, data: data).currency(co)
        s.note("\(boss.name) hired \(got) seasonal \(roleName)\(got > 1 ? "s" : "") for the busy \(when) months at \(co.name): about \(cur.amount(monthly / Double(count) * Double(got))) a month while they work.", tone: "n", companyID: co.id)
    }
}
