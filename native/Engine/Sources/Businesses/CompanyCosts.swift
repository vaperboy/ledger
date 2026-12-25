import Foundation
import GameCore
import Countries
import Employees
import Finance
import LateGame

public enum CompanyCosts {

    static func commission(_ s: inout GameState, companyIndex ci: Int, _ bd: Trade, _ w: World) -> Double {
        let co = s.companies[ci]
        let salesRoles = w.catalog.tables.salesRoles
        var staff = s.staff(of: co)
        let sellerIdx = staff.indices.filter { PayPlans.sells(staff[$0], salesRoles: salesRoles) }
        if sellerIdx.isEmpty { return 0 }
        let usedCar = bd.id == UsedCarDealer.tradeID
        let rev = usedCar ? co.num("ucg") * UsedCarDealer.profitShareMultiple : co.lastWeekRevenue
        let skills = sellerIdx.map { usedCar && staff[$0].role == "buyer" ? 0 : StaffModel.skill(staff[$0], person: w.state.people[staff[$0].id], salesRoles: salesRoles) + 10 }
        let total = skills.reduce(0, +)
        let daily = DailyTrade.tradesDaily(co, bd)
        var c = 0.0
        for (n, i) in sellerIdx.enumerated() {
            var s = staff[i]
            guard let mode = s.commissionMode, mode != "fix" else { continue }
            let rate = s.commissionRate
            let own = usedCar && s.role == "buyer" ? co.num("ucbb") * UsedCarDealer.profitShareMultiple * rate
                : daily ? ((s.value("lw")["w"].int == w.week) ? s.value("lw")["r"].double : 0) * rate
                            : rev * skills[n] / max(1, total) * rate
            let ema = s.raw["commEma"].map { $0.isNull ? own : $0.double } ?? own
            s.set("commEma", ema * 0.9 + own * 0.1)
            s.set("lastComm", own)
            staff[i] = s
            c += own
        }
        s[staffAt: ci] = staff
        return c
    }

    @discardableResult
    public static func wages(_ s: inout GameState, companyIndex i: Int, _ bd: Trade, data: GameData, factor f: Double = 1) -> Double {
        var co = s.companies[i]
        let w = World(state: s, data: data)
        let country = w.country(co)
        let commissionPay = co.status == .closed ? 0 : commission(&s, companyIndex: i, bd, w)
        let factor = Payroll.averageFactor(s.payrollMembers(of: co), country: country)
        let cost = (Payroll.weeklyCost(s.payrollMembers(of: co), country: country, sickWeek: s.week, capScale: w.inflationIndex) + commissionPay * factor) * f
        let bonus = co.num("bnPend") * factor
        if bonus != 0 { co.raw.removeValue(forKey: "bnPend") }
        s.bills.add("wages", by: co.id, cost + bonus)
        var b = co.activity; b.add("wages", cost + bonus); co.activity = b
        s.books.add("wages", cost + bonus)
        co.lastWages = cost
        s.companies[i] = co
        s.stats.wagesPaid += cost + bonus
        return cost + bonus
    }

    public static func rent(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        PremisesLease.accrue(&s, companyIndex: i, data: data)
    }

    public static func fixedOverhead(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let size06 = pow(co.size, 0.6) * overheadIndex(w.city(co))
        return (bd.fixedWeekly * size06 + Stores.overhead(co, bd, w) + Knobs.effect(co, bd, "w", w, sum: true)) * w.inflationIndex
    }

    static let overheadRentWeight = 0.3

    static let groupCostCategories = ["wages", "rent", "mkt", "ins", "oth", "acc"]

    public static func groupCostBase(_ co: Company) -> Double {
        let week = co.activity.week
        return max(0, groupCostCategories.reduce(0) { $0 + (week[$1] ?? 0) } - co.num(groupCostKey))
    }

    public static let groupCostKey = "grpW"

    static func groupOverhead(_ s: inout GameState, companyIndex i: Int) {
        s.companies[i].raw.removeValue(forKey: groupCostKey)
        let rate = s.groupCostRate
        guard rate > 0 else { return }
        let amount = jsRound(groupCostBase(s.companies[i]) * rate)
        guard amount > 0 else { return }
        Payments.companyPays(&s, companyID: s.companies[i].id, amount: amount, category: "oth", note: "Share of head office costs")
        s.companies[i].set(groupCostKey, amount)
    }

    static func overheadIndex(_ c: Country.City?) -> Double {
        guard let c, c.price > 0, c.rent > 0 else { return 1 }
        return c.price * pow(c.rent / c.price, overheadRentWeight)
    }

    static func leaseInstalments(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let id = s.companies[i].id
        for (_, monthly) in s.equipmentLeaseMonthly(of: s.companies[i].id).object.sorted(by: { $0.key < $1.key }) where monthly.double > 0 {
            let amount = LeaseTerms.weekly(monthly: monthly.double)
            Payments.companyPays(&s, companyID: id, amount: amount, category: "oth", note: "Leased equipment")
            Vat.input(&s, companyIndex: i, net: amount, data: data)
        }
        for v in s.vehicles(of: s.companies[i].id) where v["mode"].string == "lease" {
            let amount = LeaseTerms.weekly(monthly: v["lease"].double)
            Payments.companyPays(&s, companyID: id, amount: amount, category: "oth", note: "Leased vehicles")
            Vat.input(&s, companyIndex: i, net: amount, data: data)
        }
    }

    public static func filings(_ co: Company, _ w: World) -> Double {
        let monthly = w.currency(co).scaledPrice(180) * max(1, pow(co.size, 0.5))
        return monthly * w.inflationIndex * w.state.directorFeeShare * 12 / 52
    }

    public static func equipmentWeek(_ s: inout GameState, companyIndex i: Int, utilisation util: Double, _ bd: Trade, data: GameData) {
        var co = s.companies[i]
        var books = co.activity
        let mm = 1.0
        let mc = RentalUnits.upkeepRate
        var total = 0.0, weight = 0.0, eqv = 0.0
        var upkeep = 0.0
        var eq = s.equipmentRecords(of: co.id)
        for (id, r) in eq.object.sorted(by: { $0.key < $1.key }) {
            if id == "fit" && r["bv"].double > 0 {
                let d = min(r["bv"].double, r["cost"].double / ((r["life"].isNull ? 10 : r["life"].double) * 52))
                eq[id]["bv"] = .number(r["bv"].double - d)
                books.add("dep", d)
                s.books.add("dep", d)
                continue
            }
            guard let spec = bd.allEquipment.first(where: { $0.id == id }), r["n"].double > 0 else { continue }
            let used = r["used"].bool
            let dep = r["cost"].double / max(1, spec.lifeYears * (used ? 0.6 : 1)) / 52
            let d = min(r["bv"].double, dep)
            eq[id]["bv"] = .number(r["bv"].double - d)
            books.add("dep", d)
            s.books.add("dep", d)
            let rel = r["rel"].isNull ? 1 : r["rel"].double
            var cond = clamp(r["cond"].double - 0.0012 * mm * rel * (0.4 + util), 0.05, 1)
            total += cond * r["cost"].double
            weight += r["cost"].double
            eqv += r["cost"].double
            upkeep += r["cost"].double * mc / 52
            eq[id]["cond"] = .number(cond)
        }
        var vehicles = s.vehicles(of: co.id)
        let runCountry = World(state: s, data: data).country(co), runCurrency = World(state: s, data: data).currency(co)
        var fuel = 0.0
        for (n, v) in vehicles.enumerated() {
            let kind = data.catalog.tables.vehicles[v["model"].string]?.kind ?? ""
            let depRate: Double = ["plane": 0.05, "ship": 0.05, "bus": 0.1, "truck": 0.12, "plant": 0.1, "van": 0.15, "car": 0.16, "bike": 0.2][kind] ?? 0.15
            let d = min(v["bv"].double, v["cost"].double * depRate / 52)
            vehicles[n]["bv"] = .number(v["bv"].double - d)
            books.add("dep", d)
            s.books.add("dep", d)
            let rel = v["rel"].isNull ? 1 : v["rel"].double
            vehicles[n]["cond"] = .number(clamp(v["cond"].double - 0.0014 * mm * rel * (0.4 + util), 0.05, 1))
            total += vehicles[n]["cond"].double * v["cost"].double
            weight += v["cost"].double
            eqv += v["cost"].double
            let run = VehicleRunning.vehicleWeek(v, bd: bd, util: util, tables: data.catalog.tables, country: runCountry, currency: runCurrency, fuelIndex: s.economy.fuel)
            vehicles[n]["km"] = .number(v["km"].double + run.km)
            fuel += v["perk"].isNull ? run.fuel * CityWork.travelShare(co, week: s.week) : run.fuel
            if v["mode"].string != "lease" { upkeep += v["cost"].double * mc * 1.3 / 52 }
        }
        s.setEquipmentRecords(eq, for: co.id)
        s.setVehicles(vehicles, for: co.id)
        co.activity = books
        co.set("eqc", weight != 0 ? total / weight : 1)
        co.set("eqv", eqv)
        s.companies[i] = co
        if fuel > 0 { Payments.companyPays(&s, companyID: co.id, amount: fuel, category: "oth", label: "Fuel"); Vat.input(&s, companyIndex: i, net: fuel, data: data) }
        if upkeep > 0 {
            let net = upkeep
            Payments.companyPays(&s, companyID: co.id, amount: net, category: "oth", label: nil, note: "Upkeep of equipment and vehicles")
            Vat.input(&s, companyIndex: i, net: net, data: data)
        }
    }

    public static func premisesValue(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let id = s.companies[i].id
        for prem in s.locations(ofBusiness: id) {
            guard prem.owned, prem.value > 0, let building = prem.building else { continue }
            let housing = s.economy.housing
            let h0 = prem.housingAtValuation == 0 ? housing : prem.housingAtValuation
            let value = prem.value * housing / h0
            s.setBuildingDetail(building, BuildingDetail.value, .number(value))
            s.setBuildingDetail(building, BuildingDetail.housing, .number(housing))
            let upkeep = value * 0.01 / 52
            Payments.companyPays(&s, companyID: id, amount: upkeep, category: "oth", note: "Upkeep of your building")
            Vat.input(&s, companyIndex: i, net: upkeep, data: data)
        }
    }
}
