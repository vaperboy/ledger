import Foundation
import GameCore
import Countries
import Employees

public enum CompanyFigures {
    public static func equipmentBookValue(_ co: Company, in s: GameState) -> Double {
        var t = 0.0
        for (_, e) in s.equipmentRecords(of: co.id).object.sorted(by: { $0.key < $1.key }) { t += e["bv"].double }
        for v in s.vehicles(of: co.id) { t += v["bv"].double }
        return t
    }

    static func propertyValue(_ co: Company) -> Double {
        co.value("props").array.reduce(0) { $0 + $1["val"].double }
    }

    public static func assets(_ co: Company, in s: GameState) -> Double {
        let prem = co.value(CompanyKey.premises)
        let owned = prem["owned"].bool ? prem["val"].double : 0
        let fm = co.value(CompanyKey.tradeModel)
        return s.bills.totalReceivable(of: co.id)
            + co.inventory
            + prem["dep"].double
            + equipmentBookValue(co, in: s)
            + owned
            + propertyValue(co)
            + co.num("luxBV")
            + (fm["assets"].isNull ? 0 : fm["assets"].double)
    }

    public static func fixedAssets(_ co: Company, in s: GameState) -> Double {
        let prem = co.value(CompanyKey.premises)
        return equipmentBookValue(co, in: s) + (prem["owned"].bool ? prem["val"].double : 0) + propertyValue(co) + co.inventory + co.num("luxBV")
    }

    public static func debts(_ co: Company, loans: [Loan], bills: PlayerBills) -> Double {
        let loanSum = loans.filter { $0.companyID == co.id }.reduce(0) { $0 + $1.balance }
        return loanSum + billsOwed(co, bills: bills)
    }

    public static func billsOwed(_ co: Company, bills: PlayerBills) -> Double {
        let p = bills.owed(by: co.id)
        let fm = co.value(CompanyKey.tradeModel)
        var total: Double = p["wages"] ?? 0
        total += p["other"] ?? 0
        total += p["inv"] ?? 0
        total += p["rent"] ?? 0
        total += p["tax"] ?? 0
        total += p["legal"] ?? 0
        total += p["warr"] ?? 0
        if !fm["liab"].isNull { total += fm["liab"].double }
        return total
    }

    public static func yearlyProfitEstimate(_ co: Company, currentWeek: Int) -> Double {
        let h = Array(co.activityHistory.suffix(12))
        if h.count < 3 {
            let y = co.activity.year
            guard let rev = y["rev"], rev != 0 else { return 0 }
            return (rev - PeriodTotals.expenses(y)) * (52 / max(4, Double(currentWeek - co.foundedWeek + 1)))
        }
        return h.reduce(0) { $0 + $1.profit } * (12 / Double(h.count))
    }

    public static func weeklyCostEstimate(_ co: Company, staff: [StaffMember], fixedCost: Double, country: Country) -> Double {
        let payroll = Payroll.weeklyCost(staff, country: country)
        let prem = co.value(CompanyKey.premises)
        let rent = (!prem.isNull && !prem["owned"].bool && prem["m2"].double > 0) ? prem["rent"].double * prem["m2"].double / 52 : 0
        let marketing = co.value(CompanyKey.marketing).object.sorted(by: { $0.key < $1.key }).reduce(0) { $0 + $1.value["b"].double }
        return payroll + rent + fixedCost * pow(co.size, 0.6) + marketing + co.lastWeek.cogs * 0.5
    }

    public static let runwayCapWeeks = 260.0

    public static func weeksOfCash(cash: Double, weeklyCost: Double) -> Double { weeklyCost > 0 ? min(runwayCapWeeks, max(0, cash) / weeklyCost) : 0 }
    public static func runwayWeeks(cash: Double, weeklyLoss: Double) -> Double? { weeklyLoss > 0 ? min(runwayCapWeeks, max(0, cash) / weeklyLoss) : nil }

    public static func runwayText(weeks: Double) -> String {
        if weeks >= runwayCapWeeks { return "5+ years" }
        let n = Int(weeks.rounded(.down))
        if n >= 104 { return "\(n / 52) years" }
        return n == 1 ? "1 week" : "\(n) weeks"
    }

    public static let runwayHorizonWeeks = 52.0

    public static func runwayWithinYear(_ weeks: Double?) -> Int? {
        guard let weeks, weeks.isFinite, weeks <= runwayHorizonWeeks else { return nil }
        return Int(weeks.rounded(.down))
    }

    public static func overdraftRoom(weeklyCost: Double) -> Double { max(0, weeklyCost * 3) }
}
