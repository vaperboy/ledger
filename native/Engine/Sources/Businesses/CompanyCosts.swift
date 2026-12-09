import Foundation
import GameCore
import Countries
import Employees
import Finance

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
        var co = s.companies[i]
        let prem = co.value(CompanyKey.premises)
        if prem.isNull || prem["owned"].bool || prem["m2"].double <= 0 { return }
        let w = World(state: s, data: data)
        let currency = w.currency(co)
        if s.week > 0 && s.week % 52 == 0 {
            var p = prem
            p["rent"] = .number(currency.tidy(prem["rent"].double * (1 + max(0, s.economy.inflation))))
            co.set(CompanyKey.premises, p)
        }
        var r = co.value(CompanyKey.premises)["rent"].double * prem["m2"].double / 52
        let r27 = co.value(CompanyKey.flags)["rent27"]
        if !r27.isNull, s.week < r27["until"].int, r27["m"].double > 0 { r *= r27["m"].double }
        s.bills.add("rent", by: co.id, r)
        var b = co.activity; b.add("rent", r); co.activity = b
        s.books.add("rent", r)
        s.companies[i] = co
        PremisesExtras.rentToLandlord(&s, tenantIndex: i, rent: r)
    }

    public static func fixedOverhead(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let size06 = pow(co.size, 0.6) * overheadIndex(w.city(co))
        return (bd.fixedWeekly * size06 + Knobs.effect(co, bd, "w", w, sum: true)) * w.inflationIndex
    }

    static let overheadRentWeight = 0.3

    static func overheadIndex(_ c: Country.City?) -> Double {
        guard let c, c.price > 0, c.rent > 0 else { return 1 }
        return c.price * pow(c.rent / c.price, overheadRentWeight)
    }

    static func leaseInstalments(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        let id = s.companies[i].id
        for (_, monthly) in s.equipmentLeaseMonthly(of: s.companies[i].id).object.sorted(by: { $0.key < $1.key }) where monthly.double > 0 {
            let amount = monthly.double / 4.33
            Payments.companyPays(&s, companyID: id, amount: amount, category: "oth")
            Vat.input(&s, companyIndex: i, net: amount, data: data)
        }
        for v in s.vehicles(of: s.companies[i].id) where v["mode"].string == "lease" {
            let amount = v["lease"].double * 12 / 52
            Payments.companyPays(&s, companyID: id, amount: amount, category: "oth")
            Vat.input(&s, companyIndex: i, net: amount, data: data)
        }
    }

    public static func filings(_ co: Company, _ w: World) -> Double {
        let monthly = w.currency(co).scaledPrice(180) * max(1, pow(co.size, 0.5))
        return monthly * w.inflationIndex * 12 / 52
    }

    public static func insurancePremium(_ co: Company, product k: String, rate: Double, _ w: World) -> Double {
        let base: Double
        if k == "prop" {
            let prem = co.value(CompanyKey.premises)
            base = max(w.currency(co).scaledPrice(100000), CompanyFigures.equipmentBookValue(co, in: w.state) + co.inventory + (prem["owned"].bool ? prem["val"].double * 0.5 : 0))
        } else {
            let yearRev = co.activity.year["rev"] ?? 0
            base = max(w.currency(co).scaledPrice(120000), yearRev != 0 ? yearRev : (co.lastWeek.revenue * 52))
        }
        let riskUp = co.value(CompanyKey.flags)["riskUp"].bool ? 0.4 : 0
        return jsRound(base * rate / 52 * (1 + riskUp) * Advisers.premiumFactor(co))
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
            fuel += run.fuel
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
            let fixDisc = Suppliers.repairDiscount(s, company: co, data: data)
            let net = upkeep * (1 - fixDisc)
            Payments.companyPays(&s, companyID: co.id, amount: net, category: "oth", label: nil)
            Vat.input(&s, companyIndex: i, net: net, data: data)
        }
    }

    public static func premisesValue(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        var co = s.companies[i]
        var prem = co.value(CompanyKey.premises)
        guard prem["owned"].bool, prem["val"].double > 0 else { return }
        let housing = s.economy.housing
        let h0 = prem["hw"].isNull || prem["hw"].double == 0 ? housing : prem["hw"].double
        prem["val"] = .number(prem["val"].double * housing / h0)
        prem["hw"] = .number(housing)
        co.set(CompanyKey.premises, prem)
        s.companies[i] = co
        let upkeep = prem["val"].double * 0.01 / 52
        Payments.companyPays(&s, companyID: co.id, amount: upkeep, category: "oth")
        Vat.input(&s, companyIndex: i, net: upkeep, data: data)
    }
}
