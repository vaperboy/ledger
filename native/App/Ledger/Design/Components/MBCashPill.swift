import SwiftUI
import Countries

struct MBCashPill: View {
    let label: String
    let amount: Double
    let currencyCode: String
    @Environment(GameStore.self) private var store

    var body: some View {
        let currency = MBReceiptMoney.currency(currencyCode, store)
        ViewThatFits(in: .horizontal) {
            content(currency, showsLabel: true)
            content(currency, showsLabel: false)
        }
        .layoutPriority(0)
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: 36)
        .mbGlass(Capsule())
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cash in your account")
        .accessibilityValue(currency.map { MBMoneyFormat.parts(amount, currency: $0, signed: false, short: false).spoken } ?? "")
        .accessibilityIdentifier("cash-pill")
    }

    private func content(_ currency: Currency?, showsLabel: Bool) -> some View {
        HStack(spacing: MB.Space.xs) {
            if showsLabel { Text(label).mbText(.micro) }
            if let currency {
                MBRollingFigure(value: amount, currency: currency, role: .smallFigure, kind: .amount, feedback: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
