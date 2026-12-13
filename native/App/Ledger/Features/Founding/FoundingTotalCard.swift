import SwiftUI
import Countries
import Simulation

struct FoundingTotalCard: View {
    var plan: NewCompanyPlan
    var currency: Currency
    var onDetails: () -> Void

    private var leftTint: Color { plan.keepsReserve ? MB.gain : MB.caution }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Total price").mbText(.cardTitle, color: MB.ink)
            MBMoney(amount: plan.payToday, currency: currency, role: .displayFigure, kind: .cost, countsUp: true)
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text("Left in your account after paying").mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBMoney(amount: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount, countsUp: true)
            }
            .accessibilityElement(children: .combine)
            if plan.shortfall > 0 {
                Text("Short by \(currency.display(plan.shortfall)). The business opens when the money is there.")
                    .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            } else if !plan.keepsReserve {
                Text("That is less than the \(currency.display(plan.personalReserve)) you should keep for yourself.")
                    .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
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
        .accessibilityIdentifier("founding-total")
    }
}
