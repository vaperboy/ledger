import SwiftUI
import Countries

struct BankMoneyTile: View {
    var title: String
    var value: Double
    var currency: Currency
    var kind: MBMoneyKind
    var feedback = false
    var tint: Color? = nil
    var short = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(title).mbText(.caption)
            MBRollingFigure(value: value, currency: currency, role: .cardFigure, kind: kind, tint: tint, feedback: feedback)
            if short { MBStatusPill(text: "Short", state: .bad) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbWell()
    }
}

struct BankPartChoice: Identifiable {
    var title: String
    var amount: Double
    var id: String { title }
}

struct BankPartPay: View {
    var choices: [BankPartChoice]
    var total: Double
    var accountBalance: Double
    var currency: Currency
    var verb: String
    var fieldIdentifier: String
    var onPay: (Double) -> Void

    @State private var chosen: Double = 0
    @State private var typed = ""

    private var pay: Double { max(0, min(chosen, total)) }
    private var short: Bool { accountBalance < pay }

    private func choose(_ value: Double) {
        chosen = value
        typed = value > 0 ? String(Int(value.rounded())) : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            WrapRow(spacing: MB.Space.s) {
                ForEach(choices) { (c: BankPartChoice) in
                    MBChip(title: c.title) { choose(c.amount) }
                }
            }
            MBField(text: $typed, prefix: currency.country.currencySymbol, message: nil, isAmount: true)
                .accessibilityIdentifier(fieldIdentifier)
                .onChange(of: typed) { _, new in
                    let cleaned: String = new.filter { $0.isNumber || $0 == "." }
                    let value: Double = Double(cleaned) ?? 0
                    if value != chosen.rounded() { chosen = value }
                }
            HStack(spacing: MB.Space.s) {
                BankMoneyTile(title: "You pay now", value: pay, currency: currency, kind: .cost)
                BankMoneyTile(title: "Left after", value: max(0, total - pay), currency: currency, kind: .cost)
                BankMoneyTile(title: "Balance", value: accountBalance, currency: currency, kind: .amount, tint: short ? MB.loss : nil, short: short)
            }
            MBConfirmButton(title: pay > 0 ? verb + " " + currency.compact(pay) : "Choose an amount", doneTitle: "Paid", tone: .gold,
                            identifier: fieldIdentifier + "-pay", action: { onPay(pay) }).direct()
                .disabled(pay <= 0 || short)
            if short { Text("Not enough in your account.").mbText(.caption, color: MB.loss) }
        }
    }
}
