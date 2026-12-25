import SwiftUI

struct BankDebtNotice: View {
    let summary: HomeDebtSummary
    @Environment(GameStore.self) private var store

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            store.push(.moneyTrouble, here: true)
        } label: {
            BankWarningCard(title: summary.title, pill: summary.pill, text: summary.warning, identifier: "bank-debt-warning")
                .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityHint("Shows ways out")
    }
}

struct BankWarningCard: View {
    let title: String
    let pill: String
    let text: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
                Text(title).mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                MBStatusPill(text: pill, state: .bad)
            }
            Text(text)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
        .mbPhoneStyle(.bankNotice)
    }
}
