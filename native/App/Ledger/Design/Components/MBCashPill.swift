import SwiftUI

struct MBCashPill: View {
    let label: String
    let amount: Double
    let currencyCode: String
    @Environment(GameStore.self) private var store
    @Environment(\.mbInHeader) private var inHeader

    var body: some View {
        let currency = MBReceiptMoney.currency(currencyCode, store)
        HStack(spacing: MB.Space.xs) {
            if !inHeader { Text(label).mbText(.micro) }
            if let currency {
                MBRollingFigure(value: amount, currency: currency, role: .smallFigure, kind: .amount, feedback: false)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, MB.Space.m)
        .frame(minHeight: 36)
        .mbGlass(Capsule())
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cash in your account")
        .accessibilityValue(currency.map { MBMoneyFormat.parts(amount, currency: $0, signed: false, short: false).spoken } ?? "")
        .accessibilityIdentifier("cash-pill")
    }
}
