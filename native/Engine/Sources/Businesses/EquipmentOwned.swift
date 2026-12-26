import Foundation
import GameCore
import Countries
import Finance

public extension EquipmentMarket {
    struct UnitRow: Identifiable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var year: Int
        public var boughtUsed: Bool
        public var warranty: String
        public var wear: String
        public var seenCondition: Double
        public var daysInRepair: Int
        public var weeklyBreakChance: Double = 0
        public var servicedBreakChance: Double = 0
        public var servicedCondition: Double = 0
        public var weeksToCare: Int = 0
    }

    struct VehicleRow: Identifiable, Equatable, Sendable {
        public var id: Int
        public var name: String
        public var mode: String
        public var kilometres: Int
        public var warranty: String
        public var wear: String
        public var seenCondition: Double
        public var daysInRepair: Int
        public var monthlyLease: Double
        public var bookValue: Double
        public var driver: String = ""
        public var fuelPerWeek: Double = 0
        public var weeklyBreakChance: Double = 0
    }

    struct Owned: Identifiable, Equatable, Sendable {
        public var id: String { equipmentID }
        public var equipmentID: String
        public var name: String
        public var kind: String
        public var count: Double
        public var leasedCount: Double
        public var leaseMonthly: Double
        public var units: [UnitRow]
        public var vehicles: [VehicleRow]
        public var subscription: String?
        public var licence: String?
        public var subscriptionMonthly: Double
        public var outdated: Bool
        public var bookValue: Double
        public var serviceCost: Double
    }

    private static func warrantyText(_ u: JSONValue, week: Int) -> String {
        if u["src"].string == "lease" || u["mode"].string == "lease" { return "Service included in lease" }
        if u["warr"].double > 0 && Double(week) < u["warr"].double { return "Warranty to " + GameCalendar.monthString(week: Int(u["warr"].double)) }
        return u["src"].string == "used" ? "Sold as seen, no warranty" : "Warranty ended"
    }

    static let serviceLift = 0.3
    static let careCondition = 0.48
    static let wearPerWeek = 0.0012
    static var newBreakChance: Double { EquipmentUnits.machineBreakChance(.object(["tc": 1]), condition: 1, week: 0) }

    static func weeksUntilCare(condition: Double, reliability: Double, utilisation: Double) -> Int {
        let wear = 2 * wearPerWeek * max(0.1, reliability) * (0.4 + max(0, utilisation))
        return max(0, Int(saturating: ((condition - careCondition) / wear).rounded(.down)))
    }
    static let riskWeeks = 4
    static func breakChance(_ weekly: Double, over weeks: Int = riskWeeks) -> Double { EquipmentUnits.chance(weekly, over: weeks) }

    static func owned(_ s: GameState, companyID: Int, data: GameData) -> [Owned] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return [] }
        let tables = data.catalog.tables
        var out: [Owned] = []
        let world = World(state: s, data: data), country = world.country(co), cur = world.currency(co)
        let week = co.lastWeek
        let utilisation = co.hasLastWeek && week.capacity > 0 ? min(1, week.demand / week.capacity) : 0.6
        func row(_ v: JSONValue, perk: Bool) -> VehicleRow {
            let fuel = perk ? VehicleRunning.fuelPerKm(model: v["model"].string, tables: tables, country: country, currency: cur, fuelIndex: s.economy.fuel) * tables.raw["RUNNING"]["defaultKmPerWeek"].double
                : VehicleRunning.weeklyFuel(model: v["model"].string, bd: bd, util: 1, tables: tables, country: country, currency: cur, fuelIndex: s.economy.fuel)
            return VehicleRow(id: v["id"].int, name: v["name"].string, mode: v["mode"].string, kilometres: v["km"].int, warranty: warrantyText(v, week: s.week),
                              wear: wearWord(seen(v)), seenCondition: seen(v), daysInRepair: v["down"].int, monthlyLease: v["lease"].double, bookValue: v["bv"].double,
                              driver: v["driver"].string, fuelPerWeek: fuel,
                              weeklyBreakChance: EquipmentUnits.vehicleBreakChance(v, condition: seen(v), week: s.week))
        }
        for e in bd.allEquipment where e.id != "fit" {
            if let _ = e.vehicleModels {
                let rows = s.vehicles(of: co.id).filter { $0["eq"].string == e.id }.map { row($0, perk: false) }
                if !rows.isEmpty { out.append(Owned(equipmentID: e.id, name: e.name, kind: "veh", count: Double(rows.count), leasedCount: 0, leaseMonthly: 0, units: [], vehicles: rows,
                                                    subscription: nil, licence: nil, subscriptionMonthly: 0, outdated: false, bookValue: rows.reduce(0) { $0 + $1.bookValue }, serviceCost: 0)) }
                continue
            }
            let rec = s.equipmentRecords(of: co.id)[e.id]
            let leased = s.leasedEquipment(of: co.id)[e.id].double
            if rec.isNull && leased == 0 { continue }
            let units = rec.isNull || !rec["sub"].isNull || !rec["soft"].isNull ? [] : s.equipmentUnits(of: co.id)[e.id].array.map { u in
                UnitRow(id: u["u"].int, name: (u["nm"].string.isEmpty ? e.name : u["nm"].string), year: u["yr"].int, boughtUsed: u["src"].string == "used",
                        warranty: warrantyText(u, week: s.week), wear: wearWord(seen(u)), seenCondition: seen(u), daysInRepair: u["down"].int,
                        weeklyBreakChance: EquipmentUnits.machineBreakChance(u, condition: seen(u), week: s.week),
                        servicedBreakChance: EquipmentUnits.machineBreakChance(u, condition: min(1, seen(u) + serviceLift), week: s.week),
                        servicedCondition: min(1, seen(u) + serviceLift),
                        weeksToCare: weeksUntilCare(condition: min(1, seen(u) + serviceLift), reliability: u["rel"].isNull ? 1 : u["rel"].double, utilisation: utilisation))
            }
            var licence: String?, sub: String?
            if !rec["sub"].isNull {
                let tier = book["plans"][rec["sub"]["tier"].int]["name"].string
                sub = "\(rec["sub"]["nm"].string) · \(tier) plan"
            } else if !rec["soft"].isNull {
                licence = rec["soft"].string == "svc" ? "Done" : rec["soft"].string == "upfront" ? "Licence with yearly updates" : "Licence owned"
            }
            out.append(Owned(equipmentID: e.id, name: e.name, kind: kind(e, tradeID: bd.id, tables: tables), count: rec["n"].double, leasedCount: leased,
                             leaseMonthly: s.equipmentLeaseMonthly(of: co.id)[e.id].double, units: units, vehicles: [], subscription: sub, licence: licence,
                             subscriptionMonthly: rec["sub"]["fee"].double, outdated: (rec["perf"].isNull ? 1 : rec["perf"].double) < 0.95 && !rec["soft"].isNull,
                             bookValue: rec["bv"].double, serviceCost: jsRound(rec["cost"].double * 0.04)))
        }
        let perkRows = s.vehicles(of: co.id).filter { !$0["perk"].isNull }.map { row($0, perk: true) }
        if !perkRows.isEmpty {
            out.append(Owned(equipmentID: CompanyCarPerk.equipmentID, name: "Company cars (perk)", kind: "veh", count: Double(perkRows.count), leasedCount: 0, leaseMonthly: 0, units: [], vehicles: perkRows,
                             subscription: nil, licence: nil, subscriptionMonthly: 0, outdated: false, bookValue: 0, serviceCost: 0))
        }
        return out
    }

    @discardableResult
    static func serviceAll(_ s: inout GameState, companyID: Int, equipmentID: String, data: GameData) -> Result {
        guard let i = s.companyIndex(companyID) else { return .notPossible }
        let rec = s.equipmentRecords(of: s.companies[i].id)[equipmentID]
        guard !rec.isNull else { return .notPossible }
        let c = jsRound(rec["cost"].double * 0.04)
        if s.cash < c { return .notEnoughCash }
        Payments.companyPays(&s, companyID: companyID, amount: c, category: "oth", label: "Equipment service")
        Vat.input(&s, companyIndex: i, net: c, data: data)
        var eq = s.equipmentRecords(of: s.companies[i].id)
        eq[equipmentID]["cond"] = .number(min(1, eq[equipmentID]["cond"].double + serviceLift))
        s.setEquipmentRecords(eq, for: s.companies[i].id)
        return .ok
    }
}
