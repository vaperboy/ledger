import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {
    static func weekly(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices where s.companies[i].status.isLive {
            s.companies[i].set("drift56", attentionDrift(s.companies[i], week: s.week))
            managerRentsPlace(&s, companyIndex: i, data: data)
            LocationStaffing.spread(&s, businessID: s.companies[i].id, data: data)
        }
        assistantCoursesWeekly(&s, data: data)
        openingWait(&s, data: data)
        watchWeekly(&s, data: data)
        if GameCalendar.isMonthEnd(week: s.week) { Headquarters.monthly(&s, data: data) }
    }

    static func openingWait(_ s: inout GameState, data: GameData) {
        for i in s.companies.indices where !s.companies[i].value("open13").isNull && s.companies[i].status == .setup && s.week >= s.companies[i].value("open13").int {
            let r = OpeningChecklist.open(&s, companyIndex: i, data: data)
            let co = s.companies[i]
            if co.status == .open { s.companies[i].set("open13", .null); s.note("\(co.name) opened its doors today.", tone: "good", companyID: co.id); continue }
            s.companies[i].set("open13", s.week + 1)
            if co.value("wait13").isNull {
                s.companies[i].set("wait13", 1)
                var why = ""
                if r == .missing { why = ": things on its opening checklist are missing" } else if case .needsStockCash(let x) = r { why = ": it needs \(World(state: s, data: data).currency(co).short(x)) for its first stock" }
                s.note("\(co.name) could not open yet\(why). It tries again every week.", tone: "bad", companyID: co.id)
            }
        }
    }

    static func assistantCoursesWeekly(_ s: inout GameState, data: GameData) {
        guard s.week % 4 == 1 else { return }
        for co in s.companies where co.status == .open && co.value(CompanyKey.assistant)["npc"].int != 0 && s.people[co.value(CompanyKey.assistant)["npc"].int] != nil && co.quality < 60 && Double(s.week) - (co.value("org56c").isNull ? -99 : co.num("org56c")) >= 26 {
            let cur = World(state: s, data: data).currency(co)
            let cost = cur.roundedStep(cur.scaledPrice(450) * Double(max(1, s.staff(of: co).count)), about: 100)
            if s.cash < cost * 3 { continue }
            guard let ci = s.companyIndex(co.id) else { continue }
            s.companies[ci].set("org56c", s.week)
            if co.managerID != nil, withinBudget(co, amount: cost, s, data: data) {
                Payments.companyPays(&s, companyID: co.id, amount: cost, category: "oth", label: "Staff training")
                s.companies[ci].quality = min(100, s.companies[ci].quality + 4)
                s.note("\(s.people[co.value(CompanyKey.assistant)["npc"].int]?.name ?? "The assistant") (assistant) booked a course for the team at \(co.name), approved by \(s.people[co.managerID!]?.name ?? "the manager"): service had slipped.", tone: "n", companyID: co.id)
            }
        }
    }
}
