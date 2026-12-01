import SwiftUI

struct MBCashPill: View {
    let label: String
    let amount: Double
    let currencyCode: String
    let spokenOwner: String
    @Environment(GameStore.self) private var store

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            Text(label).mbText(.micro)
            if let e = store.engine {
                MBRollingFigure(value: amount, currency: BrandMoney.currency(currencyCode, in: e), role: .smallFigure, kind: .amount, feedback: false)
            }
        }
        .padding(.horizontal, MB.Space.m)
        .frame(height: 36)
        .mbGlass(Capsule())
        .overlay(Capsule().strokeBorder(MB.brassEdge, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cash of " + spokenOwner)
        .accessibilityValue(amount.formatted())
        .accessibilityIdentifier("cash-pill")
    }
}
