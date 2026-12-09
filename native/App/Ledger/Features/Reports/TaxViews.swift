import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct TaxLine: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var rule: String
    var amount: Double
}

enum TaxExplainer {
    static func lines(_ b: PersonalFinance.TaxBreakdown, country c: Country, money: (Double) -> String) -> [TaxLine] {
        var out: [TaxLine] = []
        if b.incomeTax > 0 || b.withheld > 0 || b.incomeDue != 0 {
            var rule: String = "\(money(b.incomeTax)) on \(money(b.taxableIncome)) of profit and salary"
            if b.lossUsed > 0 { rule += " after \(money(b.lossUsed)) of losses from earlier years" }
            if b.withheld > 0 { rule += ", less \(money(b.withheld)) already withheld or paid in advance" }
            out.append(TaxLine(id: "income", title: b.incomeDue < 0 ? "Income tax refund" : "Income tax", rule: rule + ".", amount: b.incomeDue))
        }
        if b.dividends > 0 || b.dividendTax > 0 {
            var rule: String = "\(NumberStyle.home.percent(c.dividendTax, decimals: 2)) on \(money(b.dividends)) of dividends"
            if b.shield > 0 { rule += " after a \(money(b.shield)) tax-free shield" }
            out.append(TaxLine(id: "dividend", title: "Dividend tax", rule: rule + ".", amount: b.dividendTax))
        }
        if b.gainsTax > 0, c.capitalGainsTax > 0 {
            let base: Double = b.gainsTax / c.capitalGainsTax
            out.append(TaxLine(id: "gains", title: "Tax on gains", rule: "\(NumberStyle.home.percent(c.capitalGainsTax, decimals: 2)) on \(money(base)) of profit from selling investments.", amount: b.gainsTax))
        }
        if b.interestTax > 0, c.savingsInterestTax > 0 {
            let base: Double = b.interestTax / c.savingsInterestTax
            out.append(TaxLine(id: "interest", title: "Tax on interest", rule: "\(NumberStyle.home.percent(c.savingsInterestTax, decimals: 2)) on \(money(base)) of deposit interest.", amount: b.interestTax))
        }
        if b.wealthTax > 0 {
            out.append(TaxLine(id: "wealth", title: "Wealth tax", rule: "\(NumberStyle.home.percent(c.wealthRate, decimals: 2)) a year on the part of your wealth above the allowance.", amount: b.wealthTax))
        }
        return out
    }
}
