import Foundation
import GameCore
import Countries

public enum PersonalFinance {
    public static func monthly(_ s: inout GameState, context: FinanceContext) {
        if s.cash < 0 {
            let home = context.homeCountry(s)
            let interest = -s.cash * Banking.overdraftRate(state: s, country: home, home: home, personal: true) / 12
            Ledger.move(&s, -interest, why: "Overdraft interest")
            s.credit = clamp(s.credit - 0.4, 0, 100)
        }
        Banking.collectMonthlyInstalments(state: &s, context: context)
        MachineLeases.collectMonthly(&s)
        if s.cash >= 0 && Banking.totalDebt(s) > 0 { s.credit = clamp(s.credit + 0.35, 0, 100) }
        if s.loans.isEmpty { s.credit = clamp(s.credit + 0.1, 0, 100) }
    }

    public static func withholdNow(_ s: inout GameState, context: FinanceContext) {
        let c = context.homeCountry(s)
        let t = s.tax
        let dividend = withhold(&s, owed: Taxes.dividendTax(t.dividends, shield: t.dividendShield, in: c), paid: t.paidDividend)
        let gains = withhold(&s, owed: Taxes.capitalGainsTax(t.gains, in: c), paid: t.paidGains)
        let interest = withhold(&s, owed: Taxes.savingsInterestTax(t.interest, in: c), paid: t.paidInterest)
        s.tax.paidDividend += dividend
        s.tax.paidGains += gains
        s.tax.paidInterest += interest
    }

    public static func withholdWealthTax(_ s: inout GameState, context: FinanceContext, netWorth: Double, ownedCompanyValue: Double) {
        guard context.homeCountry(s).wealthRate > 0 else { return }
        let annual = breakdown(s, context: context, netWorth: netWorth, ownedCompanyValue: ownedCompanyValue).wealthTax
        let months = Double(GameCalendar.monthIndex(week: s.week) % 12 + 1)
        let added = withhold(&s, owed: annual * months / 12, paid: s.tax.paidWealth)
        s.tax.paidWealth += added
    }

    private static func withhold(_ s: inout GameState, owed: Double, paid: Double) -> Double {
        let more = jsRound(owed - paid)
        guard more > 0 else { return 0 }
        TaxBills.accrue(&s, more)
        return more
    }

    public struct TaxBreakdown: Equatable, Sendable {
        public var week = 0
        public var taxableIncome = 0.0
        public var profitTaxable = 0.0
        public var lossUsed = 0.0
        public var incomeTax = 0.0
        public var withheld = 0.0
        public var incomeDue = 0.0
        public var dividends = 0.0
        public var shield = 0.0
        public var dividendTax = 0.0
        public var gainsTax = 0.0
        public var interestTax = 0.0
        public var wealthTax = 0.0
        public var paidDividend = 0.0
        public var paidGains = 0.0
        public var paidInterest = 0.0
        public var paidWealth = 0.0
        public var annual: Double { incomeTax + dividendTax + gainsTax + interestTax + wealthTax }
        public var paidSoFar: Double { withheld + paidDividend + paidGains + paidInterest + paidWealth }
        public var total: Double { incomeDue + (dividendTax - paidDividend) + (gainsTax - paidGains) + (interestTax - paidInterest) + (wealthTax - paidWealth) }

        public init() {}

        public var json: JSONValue {
            .object(["week": .number(Double(week)), "income": .number(incomeTax), "dividend": .number(dividendTax), "gains": .number(gainsTax),
                     "interest": .number(interestTax), "wealth": .number(wealthTax), "withheld": .number(withheld), "total": .number(total),
                     "due": .number(incomeDue), "taxable": .number(taxableIncome), "profit": .number(profitTaxable), "lossUsed": .number(lossUsed), "dividends": .number(dividends), "shield": .number(shield),
                     "pDiv": .number(paidDividend), "pGain": .number(paidGains), "pInt": .number(paidInterest), "pWealth": .number(paidWealth)])
        }
        public init?(json j: JSONValue?) {
            guard let j, !j.isNull else { return nil }
            week = j["week"].int; incomeTax = j["income"].double; dividendTax = j["dividend"].double; gainsTax = j["gains"].double
            interestTax = j["interest"].double; wealthTax = j["wealth"].double; withheld = j["withheld"].double; incomeDue = j["due"].double
            taxableIncome = j["taxable"].double; profitTaxable = j["profit"].double; lossUsed = j["lossUsed"].double; dividends = j["dividends"].double; shield = j["shield"].double
            paidDividend = j["pDiv"].double; paidGains = j["pGain"].double; paidInterest = j["pInt"].double; paidWealth = j["pWealth"].double
        }
    }

    public static func breakdown(_ s: GameState, context: FinanceContext, netWorth: Double, ownedCompanyValue: Double) -> TaxBreakdown {
        let c = context.homeCountry(s)
        let t = s.tax
        let wage = t.salary
        var b = TaxBreakdown()
        b.week = s.week
        let profit = ProfitTax.assess(s, context: context)
        b.taxableIncome = wage + profit.taxable
        b.profitTaxable = profit.taxable
        b.lossUsed = profit.lossUsed
        b.incomeTax = Taxes.personalIncomeTax(wage, in: c) + profit.tax
        b.withheld = t.withheld
        b.incomeDue = b.incomeTax - t.withheld
        b.dividends = t.dividends
        b.shield = t.dividendShield
        b.dividendTax = Taxes.dividendTax(t.dividends, shield: t.dividendShield, in: c)
        b.gainsTax = Taxes.capitalGainsTax(t.gains, in: c)
        b.interestTax = Taxes.savingsInterestTax(t.interest, in: c)
        let wealthBase = netWorth - ownedCompanyValue * (1 - c.wealthCompanyShare) - c.wealthThreshold
        b.wealthTax = max(0, wealthBase) * c.wealthRate
        b.paidDividend = t.paidDividend; b.paidGains = t.paidGains; b.paidInterest = t.paidInterest; b.paidWealth = t.paidWealth
        return b
    }

    public static func storedEstimate(_ s: GameState) -> TaxBreakdown? { TaxBreakdown(json: s.rest["taxEst"]) }
    public static func lastAssessment(_ s: GameState) -> TaxBreakdown? { TaxBreakdown(json: s.rest["taxLast"]) }

    public static func weeksToYearEnd(week: Int) -> Int {
        var n = 0
        while n < 54, !GameCalendar.isYearEnd(week: week + n) { n += 1 }
        return n
    }

    public static let dueAction = "taxdue"

    public static func yearEnd(_ s: inout GameState, context: FinanceContext, netWorth: Double, ownedCompanyValue: Double) {
        TaxBills.adoptOldBalance(&s)
        let b = breakdown(s, context: context, netWorth: netWorth, ownedCompanyValue: ownedCompanyValue)
        let total = jsRound(b.total)
        let cur = context.homeCurrency(s)
        TaxBills.settleYear(&s, total)
        s.rest["taxLast"] = b.json
        ProfitTax.rollYear(&s, context: context)
        s.note(assessmentNote(annual: b.annual, addedEarlier: b.paidSoFar, due: total, income: b.taxableIncome, incomeTax: b.incomeTax, withheld: b.withheld, gains: b.gainsTax,
                              dividends: b.dividends, shield: b.shield, dividendTax: b.dividendTax, interest: b.interestTax, wealth: b.wealthTax, currency: cur), tone: "n")
        s.tax = PersonalTaxYear(raw: ["wage": 0, "ytdDiv": 0, "withheld": 0, "gain": 0, "int": 0, "shield": 0])
        s.stats.yearsPlayed += 1
    }

    public static func creditLine(_ s: GameState, base: Double, netWorth: Double) -> Double {
        let f: Double = s.credit >= 80 ? 0.05 : s.credit >= 65 ? 0.04 : s.credit >= 50 ? 0.025 : s.credit >= 35 ? 0.01 : 0
        return max(base, jsRound(max(0, netWorth) * f))
    }

    static func assessmentNote(annual: Double, addedEarlier: Double, due: Double, income: Double, incomeTax: Double, withheld: Double, gains: Double, dividends: Double, shield: Double,
                               dividendTax: Double, interest: Double, wealth: Double, currency cur: Currency) -> String {
        var parts: [String] = []
        if incomeTax > 0 || withheld > 0 {
            parts.append("income tax \(cur.amount(incomeTax)) on \(cur.amount(income))" + (withheld != 0 ? " (\(cur.amount(withheld)) already counted)" : ""))
        }
        if dividendTax > 0 {
            parts.append("dividend tax \(cur.amount(dividendTax)) on \(cur.amount(dividends))" + (shield > 0 ? " (\(cur.amount(shield)) tax-free)" : ""))
        }
        if gains > 0 { parts.append("tax on gains \(cur.amount(gains))") }
        if interest > 0 { parts.append("tax on interest \(cur.amount(interest))") }
        if wealth > 0 { parts.append("wealth tax \(cur.amount(wealth))") }
        let settle = due < 0 ? "\(cur.amount(-due)) comes back to you" : "the last \(cur.amount(due)) is added to your tax bill"
        return "Personal tax for the year: \(cur.amount(annual)), of which \(cur.amount(addedEarlier)) was added to your tax bill during the year, so \(settle)"
            + (parts.isEmpty ? "" : ". " + parts.joined(separator: ", ")) + "."
    }
}
