import SwiftUI
import GameCore
import Simulation

struct SettingsSpending: View {
    @Environment(GameStore.self) private var store
    @State private var askStep = ConfirmThreshold.step

    var body: some View {
        MBCardSection("Ask before spending") {
            Text("Spends under this amount go through without asking.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            WrapRow(spacing: MB.Space.s) {
                ForEach(Array(ConfirmThreshold.sizes.indices), id: \.self) { (i: Int) in
                    MBChip(title: label(i), isSelected: askStep == i) { askStep = i }
                        .accessibilityIdentifier("ask-step-\(i)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: askStep) { _, v in
            ConfirmThreshold.step = v
            store.saved("asking before spending: " + label(v).lowercased())
        }
    }

    private func label(_ step: Int) -> String {
        guard step > 0, let cur = store.engine?.homeCurrency else { return "Always ask" }
        return cur.compact(ConfirmThreshold.limit(step: step, currency: cur))
    }
}
