import Foundation
import GameCore
import Countries
import Finance

public enum CustomerPayments {
    static let lateChanceBase = 0.3
    static let lateChanceRelationship = 0.25
    static let weakEconomyFactor = 1.6
    static let lateWeeks = 1...6
    static let repeatNotice = 3
    static let defaultMonthlyInterest = 0.02

    public static func lateAnnualRate(country: Country, policyRate: Double) -> Double {
        let rule = country.pack["commerce"]["latePayment"]
        if !rule["annual"].isNull { return max(0, rule["annual"].double) }
        if !rule["margin"].isNull { return max(0, policyRate + rule["margin"].double) }
        return defaultMonthlyInterest * 12
    }

    static func lateness(_ s: GameState, companyID: Int, accountID: Int, relationship r: Double) -> Int {
        var h = HashedRandom("\(s.seed):cpay:\(s.week):\(companyID):\(accountID)")
        var p = max(0, lateChanceBase - lateChanceRelationship * min(100, r) / 100)
        if s.economy.demand < 0.97 { p *= weakEconomyFactor }
        guard h.next() < p else { return 0 }
        return lateWeeks.lowerBound + Int(h.next() * Double(lateWeeks.count))
    }

    static func paid(_ s: inout GameState, companyIndex i: Int, paid: [(account: Int, late: Int, amount: Double)], country: Country) {
        guard !paid.isEmpty else { return }
        let rate = lateAnnualRate(country: country, policyRate: s.economy.policyRate) / 52
        for p in paid {
            var list = s.companies[i].value(CompanyKey.keyAccounts).array
            guard let k = list.firstIndex(where: { $0["id"].int == p.account }) else { continue }
            if p.late > 0 {
                list[k]["lc"] = .number(list[k]["lc"].double + 1)
                list[k]["lw"] = .number(list[k]["lw"].double + Double(p.late))
                let interest = jsRound(p.amount * rate * Double(p.late))
                if interest > 0 {
                    Payments.companyReceives(&s, companyID: s.companies[i].id, amount: interest, category: nil, label: nil)
                    Payments.book(&s, companyID: s.companies[i].id, category: "int", amount: -interest)
                }
                if list[k]["lc"].int == repeatNotice {
                    s.note("\(list[k]["name"].string) keeps paying \(s.companies[i].name) late. The cash comes in weeks after the sale.", tone: "warn", companyID: s.companies[i].id)
                }
            } else if list[k]["lc"].double > 0 {
                list[k]["lc"] = .number(0)
            }
            s.companies[i].set(CompanyKey.keyAccounts, .array(list))
        }
    }
}
