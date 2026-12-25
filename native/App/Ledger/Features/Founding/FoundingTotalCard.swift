import SwiftUI
import GameCore
import Countries
import Simulation

struct FoundingTotalCard: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var name: String
    var monthly: Double?
    @Binding var signature: SignatureInk
    var onDetails: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.s) {
            sheet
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
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: MB.Space.snug) {
            Text(name).mbFace(22, 700, MB.ink, .title)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            FoundingInAll(plan: plan, currency: currency)
            line("You pay now") { MBMoney(amount: plan.payToday, currency: currency, role: .cardFigure, kind: .cost, countsUp: true) }
            if let quote = plan.firstRun {
                firstRunRows(quote)
            } else {
                line("Left in your account after paying") { MBMoney(amount: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount) }
                if plan.shortfall > 0 {
                    warning("Short by \(currency.amount(plan.shortfall)). The business opens when the money is there.")
                } else if !plan.keepsReserve {
                    warning("That is less than the \(currency.amount(plan.personalReserve)) you should keep for yourself.")
                }
            }
            if let monthly {
                line("You pay each month") { MBMoney(amount: monthly, currency: currency, role: .rowFigure, kind: .cost) }
            }
            MBSignaturePad(ink: $signature)
                .overlay(alignment: .top) { signingLine }
                .coachAnchor(.foundSign, enabled: !signature.isReal)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .background(RoundedRectangle(cornerRadius: MBLandShape.paper, style: .continuous).fill(MBPaperTone.sheet).mbPaperShadow())
        .overlay(alignment: .topTrailing) {
            if signature.isReal { PaperStamp().padding(.trailing, MB.Space.s).allowsHitTesting(false) }
        }
        .mbPhoneStyle(MBAppLook.contractPaper)
    }

    private var signingLine: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Rectangle().fill(MBPaperTone.rule).frame(height: MB.Stroke.hair)
            Text("Sign here").mbFace(12, 500, MB.inkSoft)
        }
        .padding(.horizontal, MB.Space.l)
        .frame(height: MBSignaturePad.height - MB.Space.s, alignment: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func line<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text(label).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: MB.Space.s)
            value()
        }
        .accessibilityElement(children: .combine)
    }

    private func warning(_ text: String) -> some View {
        Text(text).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func firstRunRows(_ quote: FirstRunQuote) -> some View {
        FoundingMoneySources(quote: quote, currency: currency)
        line("Your savings") { MBMoney(amount: quote.savings, currency: currency, role: .rowFigure, kind: .amount) }
        if quote.loan > 0 {
            line(quote.monthlyPayment > 0 ? "Bank loan, about \(currency.amount(quote.monthlyPayment)) a month" : "Bank loan") {
                MBMoney(amount: quote.loan, currency: currency, role: .rowFigure, kind: .cost)
            }
        }
        if quote.grant > 0 {
            line("Start-up grant") { MBMoney(amount: quote.grant, currency: currency, role: .rowFigure, kind: .amount) }
        }
        line("Left in your account") { MBMoney(amount: quote.cashAfter, currency: currency, role: .rowFigure, kind: .amount) }
        if let refusal = quote.refusal { warning(refusal) }
    }
}

private struct FoundingMoneySources: View {
    var quote: FirstRunQuote
    var currency: Currency

    var body: some View {
        let parts: [(String, Double, Color)] = [("You pay", quote.paidFromSavings, MB.brass), ("Bank loan", quote.loan, MB.caution), ("Grant", quote.grant, MB.gain)]
        let total: Double = parts.reduce(0) { $0 + max(0, $1.1) }
        GeometryReader { (g: GeometryProxy) in
            HStack(spacing: MB.Space.xxs) {
                ForEach(parts.indices, id: \.self) { (i: Int) in
                    if parts[i].1 > 0 && total > 0 {
                        Rectangle().fill(MBInk(parts[i].2)).frame(width: max(2, (g.size.width - MB.Space.s) * parts[i].1 / total))
                    }
                }
            }
        }
        .frame(height: MB.Space.m)
        .clipShape(Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You pay \(currency.amount(quote.paidFromSavings)), bank loan \(currency.amount(quote.loan)), grant \(currency.amount(quote.grant))")
    }
}

struct FoundingInAll: View {
    var plan: NewCompanyPlan
    var currency: Currency

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
            Text("It costs in all").mbText(.body, color: MB.inkSoft)
            Spacer(minLength: MB.Space.s)
            MBMoney(amount: plan.price, currency: currency, role: .rowFigure, kind: .cost)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("founding-price")
    }
}

struct FoundingPayParts: View {
    var plan: NewCompanyPlan
    var currency: Currency

    private var words: String {
        if let quote = plan.firstRun {
            return "It costs \(currency.amount(plan.price)) in all: the bank lends \(currency.amount(quote.loan)), a grant gives \(currency.amount(quote.grant)), you pay \(currency.amount(quote.paidFromSavings))."
        }
        return "It costs \(currency.amount(plan.price)) in all. Now: fees \(currency.amount(plan.feesNow)), your money in the company \(currency.amount(plan.ownMoneyIn))."
    }

    var body: some View {
        Text(words)
            .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("founding-to-open")
    }
}
