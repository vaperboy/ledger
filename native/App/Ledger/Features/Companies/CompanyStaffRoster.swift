import SwiftUI
import GameCore
import Countries
import Employees
import Businesses
import Simulation

func roleLabel(_ id: String) -> String { id.prefix(1).uppercased() + id.dropFirst() }

enum StaffIssue {
    static func list(_ m: StaffMember) -> [String] {
        var out: [String] = []
        if m.noticeWeeks > 0 { out.append("on notice") }
        if let f = m.value("flag").isNull ? nil : m.str("flag"), let t = StaffProfile.problemText[f] { out.append(t) }
        if m.sickUntilWeek != nil { out.append("off sick") }
        if m.tiredness > 60 { out.append("tired") }
        if m.int("warn") > 0 { out.append("\(m.int("warn")) warning\(m.int("warn") == 1 ? "" : "s")") }
        return out
    }
    static func firstProblem(_ m: StaffMember) -> String? { list(m).first { !$0.hasSuffix("warning") && !$0.hasSuffix("warnings") } }
}

enum MoodScale {
    static func value(_ word: String) -> Double? {
        switch word {
        case "Happy": return 0.9
        case "Content": return 0.7
        case "Mixed": return 0.45
        case "Unhappy": return 0.2
        case "Leaving": return 0.1
        default: return nil
        }
    }
}

struct TeamWallSummary: ScreenSummary {
    struct Face: Equatable, Sendable, Identifiable {
        let id: Int
        var name: String
        var firstName: String
        var role: String
        var roleName: String
        var face: String?
        var mood: Double?
        var moodWord: String
        var monthlyWage: Double
        var onNotice: Bool
        var issue: String?
    }

    struct RoleGroup: Equatable, Sendable, Identifiable {
        let id: String
        var name: String
        var members: [Face]
        var monthlyWage: Double
    }

    var companyID: Int
    var currencyCode: String
    var headcount: Int
    var monthlyCost: Double
    var wagesLine: String
    var manager: Face?
    var toCheck: [Face]
    var everyone: [Face]
    var groups: [RoleGroup]
    var hireBlock: String?
    var placesLine: String
    var perksOn: Int
    var perksMonthly: Double
    var canLayOff: Bool
    var layoffCounts: [Int]

    static func make(_ e: GameEngine, companyID: Int) -> TeamWallSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let metrics = e.teamMetrics(companyID: companyID)
        let faces: [Face] = co.staff.map { m in
            let person = e.state.people[m.id]
            let name = person?.name ?? roleLabel(m.role)
            let profile = e.workerProfile(companyID: companyID, employeeID: m.id)
            return Face(id: m.id, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: m.role,
                        roleName: profile?.roleName ?? roleLabel(m.role), face: person?.faceKey, mood: MoodScale.value(profile?.mood ?? ""),
                        moodWord: profile?.mood ?? "", monthlyWage: m.monthlyWage, onNotice: m.noticeWeeks > 0, issue: StaffIssue.firstProblem(m))
        }
        let ordered = faces.sorted { ($0.role, $0.name) < ($1.role, $1.name) }
        let everyone = ordered.filter { $0.issue == nil }
        var groups: [RoleGroup] = []
        if co.staff.count > 12 {
            groups = Dictionary(grouping: everyone, by: { $0.role }).map { key, members in
                RoleGroup(id: key, name: members.first?.roleName ?? roleLabel(key), members: members, monthlyWage: members.reduce(0) { $0 + $1.monthlyWage })
            }.sorted { $0.members.count != $1.members.count ? $0.members.count > $1.members.count : $0.name < $1.name }
        }
        var manager: Face?
        if let mid = co.managerID {
            let person = e.state.people[mid]
            let name = person?.name ?? "Manager"
            manager = Face(id: mid, name: name, firstName: name.split(separator: " ").first.map(String.init) ?? name, role: "manager", roleName: "Manager",
                           face: person?.faceKey, mood: nil, moodWord: "", monthlyWage: co.managerMonthlyWage, onNotice: false, issue: nil)
        }
        var wages = ""
        if let t = metrics, t.workers > 0 {
            wages = "Wages \(cur.tidyShort(t.grossMonthlyWages)) plus taxes and cover \u{00B7} \(Int(saturating: t.totalHoursPerWeek.rounded())) h a week"
        }
        var places = ""
        if let w = e.workplaces(companyID: companyID), let cap = w.capacity, let free = w.free {
            let taken = co.staff.isEmpty && co.managerID == nil && co.ownerHours > 0 && free < cap ? ", you work in one" : ""
            places = (free == 1 ? "1 of \(cap) places is free" : "\(free) of \(cap) places are free") + taken
        }
        let perksOn = e.staffPerkOptions.filter { e.staffPerkIsOn(companyID: companyID, perk: $0.id) }.count
        return TeamWallSummary(
            companyID: companyID, currencyCode: cur.country.currencyCode, headcount: co.staff.count, monthlyCost: metrics?.totalMonthlyCost ?? 0,
            wagesLine: wages, manager: manager, toCheck: ordered.filter { $0.issue != nil }, everyone: everyone, groups: groups,
            hireBlock: e.hireBlock(companyID: companyID), placesLine: places, perksOn: perksOn,
            perksMonthly: e.staffPerksMonthlyTotal(companyID: companyID), canLayOff: co.staff.count > 1,
            layoffCounts: [1, 2, 3, 5].filter { $0 < co.staff.count })
    }
}
