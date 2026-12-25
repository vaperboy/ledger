import SwiftUI

struct HomeDebtCard: View {
    let summary: HomeDebtSummary
    let look: PlayerLook
    @Environment(GameStore.self) private var store
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                ForEach(0..<max(1, summary.weeks), id: \.self) { (i: Int) in
                    Capsule().fill(i < max(1, summary.weeksUsed) ? look.loss : look.tile).frame(height: 6)
                }
            }
            .accessibilityHidden(true)
            let layout: AnyLayout = type.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: MB.Space.xxs))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: MB.Space.s))
            layout {
                Text(summary.timeTitle).mbText(.cardTitle, color: look.ink).fixedSize(horizontal: false, vertical: true)
                if !type.isAccessibilitySize { Spacer(minLength: MB.Space.s) }
                if !summary.until.isEmpty { Text("until " + summary.until).mbText(.caption, color: look.soft) }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(summary.rules, id: \.self) { (rule: String) in
                    Text(rule).mbText(.body, color: look.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                MBHaptics.play(.tick)
                store.push(.moneyTrouble, here: true)
            } label: {
                Text("See ways out").frame(maxWidth: .infinity)
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("home-debt-bank")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home-debt-warning")
    }
}
