import SwiftUI

struct DebtNotice: View {
    enum Surface { case home, bank }

    let summary: HomeDebtSummary
    let surface: Surface
    @Environment(GameStore.self) private var store

    var body: some View {
        switch surface {
        case .home:
            VStack(alignment: .leading, spacing: MB.Space.m) {
                warning
                Button("See ways out") { open() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("home-debt-bank")
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbGlassPanel()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home-debt-warning")
        case .bank:
            Button { open() } label: {
                BankWarningCard(title: summary.title, pill: summary.pill, text: summary.warning, identifier: "bank-debt-warning")
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityHint("Shows ways out")
        }
    }

    private var warning: some View {
        DebtWarningText(title: summary.title, pill: summary.pill, text: summary.warning)
    }

    private func open() {
        MBHaptics.play(.tick)
        store.push(.moneyTrouble, here: true)
    }
}

struct DebtWarningText: View {
    let title: String
    let pill: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: MB.Space.s) {
                    heading
                    Spacer(minLength: MB.Space.s)
                    MBStatusPill(text: pill, state: .bad)
                }
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    heading
                    MBStatusPill(text: pill, state: .bad)
                }
            }
            Text(text)
                .mbText(.body, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var heading: some View {
        HStack(spacing: MB.Space.s) {
            MBIconView(.warning, size: MB.Icon.m, color: MB.loss)
            Text(title).mbText(.cardTitle, color: MB.ink)
        }
    }
}

struct BankWarningCard: View {
    let title: String
    let pill: String
    let text: String
    let identifier: String

    var body: some View {
        DebtWarningText(title: title, pill: pill, text: text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard(lift: .flat)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
            .mbPhoneStyle(.bankNotice)
    }
}
