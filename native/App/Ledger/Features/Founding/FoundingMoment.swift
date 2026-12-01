import SwiftUI
import Countries

struct FoundingMoment: View {
    struct Summary: Equatable {
        var companyName: String
        var tradeID: String
        var tradeName: String
        var cityName: String
        var cost: Double
        var cashBefore: Double
        var cashAfter: Double
        var loan: Double
        var currency: Currency
        var dateText: String
        var first: Bool
        var companyID: Int?
        var opensLine: String
    }

    var summary: Summary
    var onContinue: () -> Void

    var body: some View {
        VStack(spacing: MB.Space.l) {
            Text("Company founded").mbText(.momentTitle, color: MB.ink)
            Text(summary.companyName).mbText(.screenTitle, color: MB.ink)
            Text(summary.tradeName + " · " + summary.cityName).mbText(.caption, color: MB.inkSoft)
            MBMoney(amount: summary.cost, currency: summary.currency, role: .displayFigure, kind: .cost)
            Text(summary.opensLine).mbText(.caption, color: MB.inkSoft)
            Button("Continue", action: onContinue)
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("founding-continue")
        }
        .padding(MB.Space.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MB.ground)
        .accessibilityAddTraits(.isModal)
    }
}
