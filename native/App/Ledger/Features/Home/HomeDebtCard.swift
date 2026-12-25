import SwiftUI

struct HomeDebtCard: View {
    let summary: HomeDebtSummary
    @Environment(GameStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) {
                    title
                    Spacer(minLength: MB.Space.s)
                    MBStatusPill(text: summary.pill, state: .bad)
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    title
                    MBStatusPill(text: summary.pill, state: .bad)
                }
            }
            Text(summary.warning)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Button("See ways out") {
                MBHaptics.play(.tick)
                store.push(.moneyTrouble, here: true)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            .accessibilityIdentifier("home-debt-bank")
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbGlassPanel()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-debt-warning")
    }

    private var title: some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
            Text(summary.title).mbText(.cardTitle, color: MB.ink)
        }
    }
}
