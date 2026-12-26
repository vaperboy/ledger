import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum EquipmentTarget: Identifiable, Hashable {
    case machine(equipmentID: String, unitID: Int)
    case vehicle(equipmentID: String, vehicleID: Int)
    case plan(equipmentID: String)

    var id: String {
        switch self {
        case .machine(let e, let u): return "m\(e)\(u)"
        case .vehicle(let e, let v): return "v\(e)\(v)"
        case .plan(let e): return "p\(e)"
        }
    }

    var equipmentID: String {
        switch self {
        case .machine(let e, _): return e
        case .vehicle(let e, _): return e
        case .plan(let e): return e
        }
    }
}

struct EquipmentDetailSummary {
    struct Line: Identifiable {
        var label: String
        var value: String
        var id: String { label }
    }

    var companyName: String
    var tradeID: String
    var currency: Currency
    var name: String
    var kind: String
    var value: Double
    var condition: Double?
    var status: String
    var state: MBStatusPill.State
    var lines: [Line]
    var inRepairDays: Int = 0
    var leased: Bool = false
    var canService: Bool = false
    var serviceCost: Double = 0
    var count: Int = 1
    var hasLicence: Bool = false
    var outdated: Bool = false
    var leasedUnits: Int = 0
    var leaseMonthly: Double = 0
    var perk: Bool = false
    var garageID: Int? = nil
    var saleProblem: String? = nil
    var risk: Double? = nil
    var servicedRisk: Double? = nil
    var weekly: Double = 0
    var servicedWeekly: Double = 0
    var servicedCondition: Double = 0
    var weeksToCare: Int = 0
    var newPrice: Double = 0
    var newWeekly: Double = 0
    var managerName: String? = nil
    var managerOrders: Bool = false

    var choosable: Bool { canService && inRepairDays == 0 }

    static func span(weeks: Int) -> String {
        if weeks <= 0 { return "Due for another service now" }
        if weeks >= 104 { return "Next service in about \(weeks / 52) years" }
        return "Next service in about \(weeks) " + (weeks == 1 ? "week" : "weeks")
    }

    static func make(_ e: GameEngine, _ co: Company, _ target: EquipmentTarget) -> EquipmentDetailSummary? {
        let cid: Int = co.id
        let cur: Currency = e.currency(for: co)
        guard let o = e.ownedEquipment(companyID: cid).first(where: { (x: EquipmentMarket.Owned) -> Bool in x.equipmentID == target.equipmentID }) else { return nil }
        let need: EquipmentMarket.Need? = e.equipmentNeeds(companyID: cid).first(where: { (n: EquipmentMarket.Need) -> Bool in n.equipmentID == target.equipmentID })
        let life: Double = need?.lifeYears ?? 0
        let manager: String? = co.managerID.flatMap { e.state.people[$0]?.name }
        var use: String = ""
        if let s = e.tradeInfo(companyID: cid)?.allEquipment.first(where: { $0.id == target.equipmentID }) {
            var parts: [String] = []
            if s.isRequired { parts.append("Needed to trade") }
            if s.limitsCapacity { parts.append("Sets capacity") }
            if s.affectsQuality { parts.append("Lifts quality") }
            use = parts.joined(separator: " \u{00B7} ")
        }
        var lines: [Line] = []
        switch target {
        case .machine(let eq, let uid):
            guard let u = o.units.first(where: { (x: EquipmentMarket.UnitRow) -> Bool in x.id == uid }) else { return nil }
            if u.year > 0 { lines.append(Line(label: "Built", value: "\(u.year)")) }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            lines.append(Line(label: "Wear", value: u.daysInRepair > 0 ? "In repair \(Figures.counted(u.daysInRepair, "day", "days"))" : u.wear))
            if o.serviceCost > 0 && o.subscription == nil && o.licence == nil { lines.append(Line(label: "Service", value: cur.compact(o.serviceCost) + " each time")) }
            lines.append(Line(label: "Warranty", value: u.warranty))
            if u.boughtUsed { lines.append(Line(label: "Bought", value: "Used")) }
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            let down: Int = u.daysInRepair
            let serviceable: Bool = down == 0 && o.subscription == nil && o.licence == nil && u.seenCondition < 1
            let afterService: Double? = serviceable ? EquipmentMarket.breakChance(u.servicedBreakChance) : nil
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: u.name.isEmpty ? o.name : u.name, kind: o.kind, value: o.bookValue / max(1, o.count),
                                          condition: u.seenCondition, status: down > 0 ? "In repair" : u.seenCondition < 0.48 ? "Needs service" : "Good",
                                          state: down > 0 ? .bad : u.seenCondition < 0.48 ? .tight : .ok, lines: lines, inRepairDays: down,
                                          canService: o.subscription == nil && o.licence == nil && o.count > 0, serviceCost: o.serviceCost, count: Int(o.count),
                                          saleProblem: down == 0 ? e.unitSaleProblem(companyID: cid, equipmentID: eq, unitID: uid) : "In repair",
                                          risk: down > 0 ? nil : EquipmentMarket.breakChance(u.weeklyBreakChance),
                                          servicedRisk: afterService,
                                          weekly: u.weeklyBreakChance, servicedWeekly: u.servicedBreakChance,
                                          servicedCondition: u.servicedCondition, weeksToCare: u.weeksToCare,
                                          newPrice: need?.newPrice ?? 0, newWeekly: EquipmentMarket.newBreakChance,
                                          managerName: manager, managerOrders: e.managerOrdersServices(companyID: cid))
        case .vehicle(_, let vid):
            guard let v = o.vehicles.first(where: { (x: EquipmentMarket.VehicleRow) -> Bool in x.id == vid }) else { return nil }
            let perk: Bool = o.equipmentID == CompanyCarPerk.equipmentID
            if !v.driver.isEmpty { lines.append(Line(label: "Driver", value: v.driver)) }
            if v.kilometres > 0 { lines.append(Line(label: "Distance", value: "\(v.kilometres.whole) km")) }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            lines.append(Line(label: "Wear", value: v.daysInRepair > 0 ? "In repair \(Figures.counted(v.daysInRepair, "day", "days"))" : v.wear))
            lines.append(Line(label: "Ownership", value: v.mode == "fin" ? "Financed" : v.mode == "lease" ? "Leased" : "Owned"))
            if v.mode == "lease" || perk { lines.append(Line(label: "Lease", value: cur.compact(v.monthlyLease) + " a month")) }
            if v.fuelPerWeek > 0 { lines.append(Line(label: "Fuel", value: cur.compact(v.fuelPerWeek) + " a week")) }
            lines.append(Line(label: "Warranty", value: v.warranty))
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: v.name, kind: "veh", value: v.bookValue, condition: v.seenCondition,
                                          status: v.daysInRepair > 0 ? "In repair" : v.seenCondition < 0.48 ? "Needs service" : "Good",
                                          state: v.daysInRepair > 0 ? .bad : v.seenCondition < 0.48 ? .tight : .ok, lines: lines, inRepairDays: v.daysInRepair,
                                          leased: v.mode == "lease", perk: perk, garageID: e.carRepairGarages(for: cid).first,
                                          saleProblem: v.daysInRepair == 0 && v.mode != "lease" ? e.vehicleSaleProblem(companyID: cid, vehicleID: vid) : "Unavailable",
                                          risk: v.daysInRepair > 0 ? nil : EquipmentMarket.breakChance(v.weeklyBreakChance), weekly: v.weeklyBreakChance)
        case .plan:
            var status: String = "Leased"
            var state: MBStatusPill.State = .closed
            if let s = o.subscription {
                lines.append(Line(label: "Plan", value: s))
                lines.append(Line(label: "Running cost", value: cur.compact(o.subscriptionMonthly) + " a month"))
                status = "Active"; state = .ok
            } else if let l = o.licence {
                lines.append(Line(label: "Licence", value: l))
                lines.append(Line(label: "Version", value: o.outdated ? "Outdated" : "Current"))
                status = o.outdated ? "Outdated" : "Current"; state = o.outdated ? .tight : .ok
            }
            if o.leasedCount > 0 {
                lines.append(Line(label: "On lease", value: "\(Int(o.leasedCount))"))
                lines.append(Line(label: "Lease cost", value: cur.compact(o.leaseMonthly) + " a month"))
            }
            if life > 0 { lines.append(Line(label: "Expected life", value: "about \(Int(saturating: life.rounded())) years")) }
            if !use.isEmpty { lines.append(Line(label: "Used for", value: use)) }
            return EquipmentDetailSummary(companyName: co.name, tradeID: co.type, currency: cur, name: o.name, kind: o.kind, value: o.bookValue, condition: nil, status: status, state: state,
                                          lines: lines, hasLicence: o.licence != nil, outdated: o.outdated,
                                          leasedUnits: Int(o.leasedCount), leaseMonthly: o.leaseMonthly)
        }
    }
}
