import SwiftUI
import GameCore
import Countries
import Simulation

struct FoundingTotalCard: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var toOpen: Double?
    var onDetails: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("You pay now").mbText(.cardTitle, color: MB.ink)
            MBMoney(amount: plan.payToday, currency: currency, role: .displayFigure, kind: .cost, countsUp: true)
            FoundingOpenCost(toOpen: toOpen, payNow: plan.payToday, staysWithYou: plan.firstRun == nil, currency: currency)
            if let quote = plan.firstRun {
                firstRunRows(quote)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                    Text("Left in your account after paying").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBMoney(amount: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount, countsUp: true)
                }
                .accessibilityElement(children: .combine)
                if plan.shortfall > 0 {
                    Text("Short by \(currency.amount(plan.shortfall)). The business opens when the money is there.")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                } else if !plan.keepsReserve {
                    Text("That is less than the \(currency.amount(plan.personalReserve)) you should keep for yourself.")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
            }
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                onDetails()
            } label: {
                MBRow(title: "See details", chevron: true)
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("founding-details")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    @ViewBuilder private func firstRunRows(_ quote: FirstRunQuote) -> some View {
        VStack(spacing: MB.Space.xs) {
            MBRow(title: "Your savings") { MBMoney(amount: quote.savings, currency: currency, role: .rowFigure, kind: .amount) }
            MBRow(title: "Bank loan", subtitle: quote.monthlyPayment > 0 ? "about \(currency.amount(quote.monthlyPayment)) a month" : nil) {
                MBMoney(amount: quote.loan, currency: currency, role: .rowFigure, kind: .cost)
            }
            MBRow(title: "Start-up grant") { MBMoney(amount: quote.grant, currency: currency, role: .rowFigure, kind: .amount) }
            MBRow(title: "Left in your account") { MBMoney(amount: quote.cashAfter, currency: currency, role: .rowFigure, kind: .amount) }
        }
        if let refusal = quote.refusal {
            Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FoundingOpenCost: View {
    var toOpen: Double?
    var payNow: Double
    var staysWithYou: Bool
    var currency: Currency

    var body: some View {
        if let toOpen {
            let kept: Double = staysWithYou ? max(0, toOpen - payNow) : 0
            Text(kept >= 1 ? "To open: \(currency.amount(toOpen)). \(currency.amount(kept)) of it stays in your account." : "To open: \(currency.amount(toOpen)).")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("founding-to-open")
        }
    }
}
