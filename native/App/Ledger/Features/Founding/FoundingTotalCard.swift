import SwiftUI
import GameCore
import Countries
import Simulation

struct FoundingTotalCard: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var onDetails: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("It costs in all").mbText(.cardTitle, color: MB.ink)
            MBMoney(amount: plan.price, currency: currency, role: .displayFigure, kind: .cost, countsUp: true)
                .accessibilityIdentifier("founding-price")
            FoundingPriceRows(plan: plan, currency: currency)
            if let quote = plan.firstRun {
                MBRow(title: "Left in your account") { MBMoney(amount: quote.cashAfter, currency: currency, role: .rowFigure, kind: .amount) }
                if let refusal = quote.refusal {
                    Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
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
}

struct FoundingPriceRows: View {
    var plan: NewCompanyPlan
    var currency: Currency

    var body: some View {
        if let quote = plan.firstRun {
            VStack(spacing: MB.Space.xs) {
                MBRow(title: "The bank lends", subtitle: quote.monthlyPayment > 0 ? "about \(currency.amount(quote.monthlyPayment)) a month" : nil) {
                    MBMoney(amount: quote.loan, currency: currency, role: .rowFigure, kind: .amount)
                }
                MBRow(title: "Start-up grant") { MBMoney(amount: quote.grant, currency: currency, role: .rowFigure, kind: .amount) }
                MBRow(title: "You pay", subtitle: "of your \(currency.amount(quote.savings)) savings") {
                    MBMoney(amount: quote.paidFromSavings, currency: currency, role: .rowFigure, kind: .cost)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBRow(title: "You pay now") { MBMoney(amount: plan.payToday, currency: currency, role: .rowFigure, kind: .cost) }
                FoundingOpenCost(toOpen: plan.price, payNow: plan.payToday, staysWithYou: true, currency: currency)
            }
        }
    }
}

struct FoundingPriceCard: View {
    var plan: NewCompanyPlan
    var currency: Currency

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            MBRow(title: "It costs in all") {
                MBMoney(amount: plan.price, currency: currency, role: .cardFigure, kind: .cost)
            }
            .accessibilityIdentifier("founding-price")
            FoundingPriceRows(plan: plan, currency: currency)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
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
