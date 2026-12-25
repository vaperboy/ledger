import Employees
import Foundation
import GameCore
import Countries
import Finance

public enum ManagerOpening {
    static let windowWeeks = 8

    static func expectedShare(_ co: Company, week: Int) -> Double {
        let age = max(0, week - (co.openedWeek ?? co.foundedWeek))
        return min(1, 0.5 + 0.1 * Double(age) + (ManagerModel.direction(of: co) == .grow ? 0.2 : 0))
    }

    public static func runDay(_ s: inout GameState, data: GameData) {
        for ci in s.companies.indices {
            let co = s.companies[ci]
            if co.status == .setup { hireMissingTeam(&s, ci, data: data); continue }
            guard co.status == .open, co.managerID != nil, let bd = data.catalog[co.type],
                  s.week - (co.openedWeek ?? co.foundedWeek) < windowWeeks else { continue }
            if !bd.hasTrait("noStaff"), bd.family != "rent", StaffingPlan.openingFill(&s, companyIndex: ci, data: data) { continue }
            if buyEquipment(&s, ci, bd, data: data) { continue }
        }
    }

    private static func hireMissingTeam(_ s: inout GameState, _ ci: Int, data: GameData) {
        let co = s.companies[ci]
        guard co.managerID != nil, let bd = data.catalog[co.type], let need = CompanySetup.minimumTeam(co, bd),
              OpeningChecklist.items(co, bd, World(state: s, data: data)).contains(where: { $0.id == "team" && !$0.isDone }),
              Workplaces.hireBlock(s, co, role: need.role, data: data) == nil, let boss = StaffingPlan.hirer(s, co, data: data) else { return }
        let outlay = StaffingPlan.hireOutlay(s, co, role: need.role, data: data)
        guard case .go = ManagerModel.gate(s, co, power: .hire, amount: outlay, authority: boss.authority, data: data) else { return }
        let found = Hiring.search(role: need.role, company: co, mode: .network, faces: false, state: &s, data: data)
        guard !found.isEmpty, let person = AutoHire.hireWorker(role: need.role, companyID: co.id, candidates: found, hirer: AutoHire.hirer(of: co, state: s), state: &s, data: data) else { return }
        StaffingPlan.hired(&s, companyIndex: ci, role: need.role, data: data)
        let role = (data.catalog.tables.roles[need.role]?.name ?? need.role).lowercased()
        s.note("\(co.name): \(person.name) hired as \(role) by the manager before opening.", tone: "n", companyID: co.id)
        ManagerModel.recordAction(&s, companyIndex: ci, kind: "hire", title: "Hired \(person.name) as \(role)", amount: outlay, reason: "Needed before opening")
    }

    private static func buyEquipment(_ s: inout GameState, _ ci: Int, _ bd: Trade, data: GameData) -> Bool {
        let co = s.companies[ci]
        if FarmFactory.handles(bd.id) && !FarmFactory.missingRecipes(s, co).isEmpty && !s.productionSites(ofBusiness: co.id).isEmpty {
            let cost = FarmFactory.lineCost(s, co)
            if case .go = ManagerModel.gate(s, co, power: .equipment, amount: cost, data: data), FarmFactory.setUpLines(&s, companyID: co.id) {
                ManagerModel.recordAction(&s, companyIndex: ci, kind: "equipment", title: "Set up the production line", amount: cost, reason: "Nothing can be made without it")
                return true
            }
            if ManagerModel.asksFirst(co, kind: "equipment") {
                ManagerModel.askOwner(&s, companyIndex: ci, kind: "lines", cost: cost, title: "Set up the production line at \(co.name)", reason: "Nothing can be made without it", data: data)
            }
        }
        let w = World(state: s, data: data)
        let share = expectedShare(co, week: s.week)
        let std = CompanySetup.standardEquipment(bd, size: co.size)
        for e in bd.equipment where CompanySetup.opensTheTrade(e, bd, tables: data.catalog.tables) {
            let full = std[e.id] ?? 1
            let want = e.isRequired && full * share < 1 ? 1 : (full * share).rounded(.up)
            let missing = want - CapacityModel.equipmentCount(s, co, e)
            guard missing > 0 else { continue }
            let unit = CompanySetup.equipmentPrice(e, company: co, w)
            let reason = "\(e.name) is needed for the customers expected"
            switch ManagerModel.gate(s, co, power: .equipment, amount: unit * missing, data: data) {
            case .go:
                let before = s
                guard CompanySetup.buyEquipment(&s, companyID: co.id, equipmentID: e.id, quantity: missing, data: data) else { continue }
                ManagerModel.recordAction(&s, companyIndex: ci, kind: "equipment", title: "Bought \(Int(missing)) x \(e.name)", amount: unit * missing, reason: reason,
                                          gain: WeekEstimate.gain(from: before, to: s, companyID: co.id, data: data))
                return true
            case .ask:
                ManagerModel.askOwner(&s, companyIndex: ci, kind: "eq", id: e.id, qty: Int(missing), cost: unit * missing, title: "Buy \(e.name) for \(co.name)", reason: reason, data: data)
            case .hold:
                continue
            }
        }
        return false
    }
}
