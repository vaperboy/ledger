import Foundation
import GameCore
import Countries

public enum ProfitTax {
    public struct Assessment: Equatable, Sendable {
        public var profit = 0.0
        public var concealed = 0.0
        public var lossUsed = 0.0
        public var taxable = 0.0
        public var tax = 0.0
    }

    public static let label = "Income tax on profit"

    public static func rate(in country: Country) -> Double { country.profitTax }

    public static func concealed(_ s: GameState) -> Double {
        let year = GameCalendar.year(week: s.week)
        return s.companies.reduce(0) { sum, co in
            let ev = co.value("evade")
            return sum + (ev["y"].int == year ? ev["c"].double + ev["l"].double : 0)
        }
    }

    public static func carry(_ s: GameState) -> LossCarry { LossCarry(json: s.rest[StateKey.taxLossLots]) }

    public static func assess(_ s: GameState, context: FinanceContext) -> Assessment {
        let country = context.homeCountry(s)
        let profit = s.books.profit(.year)
        let concealed = min(max(0, profit), concealed(s))
        let beforeLosses = max(0, profit - concealed)
        let used = carry(s).usable(against: beforeLosses, in: country)
        var a = Assessment()
        a.profit = profit
        a.concealed = concealed
        a.lossUsed = used
        a.taxable = max(0, beforeLosses - used)
        a.tax = a.taxable * rate(in: country)
        return a
    }

    public static func withholdMonthly(_ s: inout GameState, context: FinanceContext) {
        let pay = jsRound(assess(s, context: context).tax - s.tax.withheld)
        guard pay > 0 else { return }
        Payments.playerPays(&s, pay, label: label)
        s.tax.withheld += pay
        s.stats.taxPaid += pay
    }

    public static func rollYear(_ s: inout GameState, context: FinanceContext) {
        let a = assess(s, context: context)
        var lots = carry(s)
        lots.roll(used: a.lossUsed, newLoss: max(0, -a.profit), year: GameCalendar.year(week: s.week), in: context.homeCountry(s))
        s.rest[StateKey.taxLossLots] = lots.json
    }
}
