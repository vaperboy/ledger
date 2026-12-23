import SwiftUI
import GameCore
import Simulation
import Countries

struct SettingsSpending: View {
    @Environment(GameStore.self) private var store
    @State private var askStep = ConfirmThreshold.step

    var body: some View {
        SettingsGroup(inset: 0) {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Spends under this amount go through without asking.")
                    .mbText(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                WrapRow(spacing: MB.Space.s) {
                    ForEach(Array(ConfirmThreshold.sizes.indices), id: \.self) { (i: Int) in
                        MBChip(title: Self.label(i, currency: store.engine?.homeCurrency), isSelected: askStep == i) { askStep = i }
                            .accessibilityIdentifier("ask-step-\(i)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, MB.Space.l)
        }
        .onChange(of: askStep) { _, v in
            ConfirmThreshold.step = v
            store.saved("asking before spending: " + Self.label(v, currency: store.engine?.homeCurrency).lowercased())
        }
    }

    static func label(_ step: Int, currency: Currency?) -> String {
        guard step > 0, let currency else { return "Always ask" }
        return currency.compact(ConfirmThreshold.limit(step: step, currency: currency))
    }
}
