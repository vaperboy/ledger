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
            currency: cur, rateText: Figures.percent(page.profitTaxRate, decimals: 1), profit: page.profitThisYear,
            salary: page.salaryThisYear, lossCarriedOver: page.lossCarriedOver, lossUsed: page.lossUsedThisYear,
            paidSoFar: page.breakdown.paidSoFar, dueAtYearEnd: page.dueAtYearEnd, yearEndText: page.yearEndText,
            lines: TaxExplainer.lines(page.breakdown, country: e.homeCountry, money: { (v: Double) -> String in cur.compact(v) }))
    }
}

struct BankTaxTab: View {
    @Environment(GameStore.self) var store

    var body: some View {
        if let s = store.summary("bank.tax", { (e: GameEngine) -> BankTaxSummary in BankTaxSummary.make(e) }) {
            VStack(spacing: MB.Space.l) {
                due(s)
                paidCard(s)
                figuresCard(s)
                if !s.lines.isEmpty { linesCard(s) }
                Text("One income tax covers all your profit and your salary, at your home country's rate. A loss is carried over and lowers the tax on later profit.")
                    .mbText(.caption, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func due(_ s: BankTaxSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBHeadline(label: "Due at year end") {
                MBMoney(amount: s.dueAtYearEnd, currency: s.currency, role: .dashFigure, kind: .cost, countsUp: true)
            }
            Text(s.dueAtYearEnd > 0 ? "Settled on " + s.yearEndText : "Nothing to settle on " + s.yearEndText)
                .mbText(.caption, color: MB.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-tax-due")
    }

    private func paidCard(_ s: BankTaxSummary) -> some View {
        let total: Double = s.paidSoFar + s.dueAtYearEnd
        return MBCardSection(title: "Paid so far", trailing: {
            Text("\(s.currency.compact(s.paidSoFar)) of \(s.currency.compact(total))").mbText(.caption, color: MB.inkSoft)
        }) {
            MBProgressBar(fraction: total > 0 ? s.paidSoFar / total : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-tax-paid")
    }

    private func figuresCard(_ s: BankTaxSummary) -> some View {
        let cur: Currency = s.currency
        return MBFigureGrid(items: [
            MBFigureItem(label: "Profit this year", value: cur.change(s.profit, compact: true), tint: MB.change(s.profit)),
            MBFigureItem(label: "Salary this year", value: cur.compact(s.salary)),
            MBFigureItem(label: "Tax on profit", value: s.rateText),
            MBFigureItem(label: "Losses carried over", value: cur.compact(s.lossCarriedOver), note: s.lossUsed > 0 ? cur.compact(s.lossUsed) + " used this year" : ""),
        ])
        .mbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-tax-figures")
    }

    private func linesCard(_ s: BankTaxSummary) -> some View {
        MBCardSection("What makes it up") {
            MBRowStack {
                ForEach(s.lines) { (l: TaxLine) in
                    MBRow(title: l.title, subtitle: l.rule, leading: { MBIconWell(icon: .document) },
                          trailing: { MBMoney(amount: l.amount, currency: s.currency, role: .rowFigure, kind: .cost) })
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bank-tax-lines")
    }
}
