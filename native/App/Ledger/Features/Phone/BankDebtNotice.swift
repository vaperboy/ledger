import SwiftUI

struct BankDebtNotice: View {
    let summary: HomeDebtSummary

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
                Text(summary.title).mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStatusPill(text: summary.pill, state: .bad)
            }
            Text(summary.warning)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bank-debt-warning")
    }
}
