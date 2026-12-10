import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct BankTaxSummary: ScreenSummary {
    let currency: Currency
    let rateText: String
    let profit: Double
    let salary: Double
    let lossCarriedOver: Double
    let lossUsed: Double
    let paidSoFar: Double
    let dueAtYearEnd: Double
    let yearEndText: String
    let lines: [TaxLine]

    static func make(_ e: GameEngine) -> BankTaxSummary {
        let page: PlayerTaxPage = e.playerTaxPage
        let cur: Currency = e.homeCurrency
        return BankTaxSummary(
            currency: cur, rateText: NumberStyle.home.percent(page.profitTaxRate, decimals: 1), profit: page.profitThisYear,
            salary: page.salaryThisYear, lossCarriedOver: page.lossCarriedOver, lossUsed: page.lossUsedThisYear,
            paidSoFar: page.breakdown.paidSoFar, dueAtYearEnd: page.dueAtYearEnd, yearEndText: page.yearEndText,
            lines: TaxExplainer.lines(page.breakdown, country: e.homeCountry, money: { (v: Double) -> String in cur.short(v) }))
    }
}

struct BankTaxTab: View {
    @Environment(GameStore.self) var store

    var body: some View {
        if let s = store.summary("bank.tax", { (e: GameEngine) -> BankTaxSummary in BankTaxSummary.make(e) }) {
            VStack(spacing: MB.Space.gutter) {
                dueCard(s)
                figuresCard(s)
                if !s.lines.isEmpty { linesCard(s) }
                Text("One income tax covers all your profit and your salary, at your home country's rate. A loss is carried over and lowers the tax on later profit.")
                    .mbText(.caption, color: MB.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("bank-tax")
        }
    }

    private func dueCard(_ s: BankTaxSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Due at year end").mbText(.cardTitle)
            MBMoney(amount: s.dueAtYearEnd, currency: s.currency, role: .bigFigure, kind: .cost)
            Text(s.dueAtYearEnd > 0 ? "Settled on " + s.yearEndText : "Nothing to settle on " + s.yearEndText)
                .mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-tax-due")
    }

    private func figuresCard(_ s: BankTaxSummary) -> some View {
        let cur: Currency = s.currency
        return MBFigureList(rows: [
            MBFigureItem(label: "Tax on profit", value: s.rateText),
            MBFigureItem(label: "Profit this year", value: cur.short(s.profit, signed: true), tint: MB.change(s.profit)),
            MBFigureItem(label: "Salary this year", value: cur.short(s.salary)),
            MBFigureItem(label: "Losses carried over", value: cur.short(s.lossCarriedOver), note: s.lossUsed > 0 ? cur.short(s.lossUsed) + " used this year" : ""),
            MBFigureItem(label: "Paid so far this year", value: cur.short(s.paidSoFar)),
        ], identifier: "bank-tax-figures")
    }

    private func linesCard(_ s: BankTaxSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("What makes it up").mbText(.cardTitle)
            MBRowStack {
                ForEach(s.lines) { (l: TaxLine) in
                    MBRow(title: l.title, subtitle: l.rule, trailing: { MBMoney(amount: l.amount, currency: s.currency, role: .rowFigure, kind: .cost) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityIdentifier("bank-tax-lines")
    }
}
