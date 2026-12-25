import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct FoundingDetailsSheet: View {
    var plan: NewCompanyPlan
    var summary: FoundCompanySummary
    var customAmount: Bool
    var useAll: () -> Void
    var useReserve: () -> Void
    var apply: (PlanAlternative) -> Void
    var premises: String
    var channel: String

    private struct Part: Identifiable {
        var id: String
        var title: String
        var lines: [PlanLine]
    }

    private static let groups: [(id: String, title: String, lineIDs: [String])] = [
        ("premises", "Premises", ["deposit", "fitout", "prem", "property", "wait"]),
        ("equipment", "Equipment", ["reqEq", "reqVeh", "optEq"]),
        ("goods", "Opening goods", ["stock"]),
        ("fees", "Fees and papers", ["docs", "reg", "abroad"]),
        ("kept", "Keep in your account, not paid now", ["payroll", "buffer"]),
    ]

    private var currency: Currency { summary.currency }

    private var parts: [Part] {
        var known: Set<String> = []
        var out: [Part] = []
        for g in Self.groups {
            known.formUnion(g.lineIDs)
            let rows: [PlanLine] = plan.lines.filter { g.lineIDs.contains($0.id) }
            if !rows.isEmpty { out.append(Part(id: g.id, title: g.title, lines: rows)) }
        }
        let rest: [PlanLine] = plan.lines.filter { !known.contains($0.id) }
        if !rest.isEmpty { out.append(Part(id: "other", title: "Other", lines: rest)) }
        return out
    }

    private var borrowed: (title: String, note: String, amount: Double)? {
        guard plan.premisesKind == .place, let pick = plan.pick, pick.buy,
              let o = plan.options.first(where: { $0.index == pick.listingIndex }) else { return nil }
        if pick.financing == .sellerContract {
            let price: Double = PaymentContract.contractPrice(cashPrice: o.purchasePrice)
            return ("Still to pay the seller", "Paid daily over a year, unless you choose the bank when you sign. Not paid today.",
                    price - PaymentContract.deposit(contractPrice: price))
        }
        let rest: Double = o.purchasePrice - o.downPayment
        return rest > 0 ? ("Mortgage on the place", "Repaid over 15 years. Not paid today.", rest) : nil
    }

    private func detailRow<T: View>(_ title: String, _ subtitle: String?, @ViewBuilder trailing: () -> T) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.vertical, MB.Space.xs)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if let quote = plan.firstRun { firstRunTotals(quote) } else { setupParts }
            monthlySection
            businessSection
            riskSection
            if !plan.alternatives.isEmpty {
                MBCardSection("Cheaper ways to start") {
                    ForEach(Array(plan.alternatives.enumerated()), id: \.element.id) { (n: Int, a: PlanAlternative) in
                        if n > 0 { MBHairline() }
                        detailRow(a.title, a.detail) { MBChip(title: "Use this") { apply(a) } }
                    }
                }
            }
            Text(summary.taxNote).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .accessibilityIdentifier("founding-details-sheet")
    }

    private func firstRunTotals(_ quote: FirstRunQuote) -> some View {
        MBCardSection("In total") {
            detailRow("It costs in all", nil) { MBMoney(amount: plan.price, currency: currency, role: .cardFigure, kind: .cost) }
            MBHairline()
            detailRow("Paid from your savings", nil) { MBMoney(amount: quote.paidFromSavings, currency: currency, role: .cardFigure, kind: .cost) }
            MBHairline()
            detailRow("Bank loan", quote.monthlyPayment > 0 ? "Repaid over five years, about \(currency.amount(quote.monthlyPayment)) a month." : nil) {
                MBMoney(amount: quote.loan, currency: currency, role: .rowFigure, kind: .amount)
            }
            MBHairline()
            detailRow("Start-up grant", "Paid into the company to cover its first weeks of running costs.") {
                MBMoney(amount: quote.grant, currency: currency, role: .rowFigure, kind: .amount)
            }
            MBHairline()
            detailRow("Left in your account", nil) { MBMoney(amount: quote.cashAfter, currency: currency, role: .rowFigure, kind: .amount) }
            if let refusal = quote.refusal {
                Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var businessSection: some View {
        MBCardSection("Your business") {
            detailRow("Premises", nil) { Text(premises).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing) }
            MBHairline()
            detailRow("How you sell", nil) { Text(channel).mbText(.body, color: MB.ink).multilineTextAlignment(.trailing) }
        }
    }

    @ViewBuilder private var riskSection: some View {
        if !plan.risks.isEmpty {
            MBCardSection("Risks") {
                ForEach(Array(plan.risks.enumerated()), id: \.offset) { (_: Int, r: String) in
                    Text(r).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder private var monthlySection: some View {
        if let m = summary.monthly {
                MBCardSection("You pay each month") {
                    ForEach(Array(m.lines.enumerated()), id: \.element.id) { (n: Int, l: FinanceLine) in
                        if n > 0 { MBHairline() }
                        detailRow(l.id == "wages" ? "Wages for \(m.staffCount) \(m.staffCount == 1 ? "person" : "people")" : l.label, nil) {
                            MBMoney(amount: l.amount, currency: currency, role: .rowFigure, kind: .cost)
                        }
                    }
                    MBHairline()
                    detailRow("About", nil) { MBMoney(amount: m.total, currency: currency, role: .rowFigure, kind: .cost) }
                }
            }
    }

    @ViewBuilder private var setupParts: some View {
            ForEach(parts) { (part: Part) in
                MBCardSection(part.title) {
                    ForEach(Array(part.lines.enumerated()), id: \.element.id) { (n: Int, l: PlanLine) in
                        if n > 0 { MBHairline() }
                        detailRow(l.title, l.note.isEmpty ? nil : l.note) {
                            MBMoney(amount: l.amount, currency: currency, role: .rowFigure, kind: .cost)
                        }
                    }
                }
            }
            if plan.estimate.shareCapital > 0 {
                MBCardSection("Share capital") {
                    detailRow("Registered as your investment", "The money stays in your account.") {
                        MBMoney(amount: plan.estimate.shareCapital, currency: currency, role: .rowFigure, kind: .cost)
                    }
                }
            }
            if let borrowed {
                MBCardSection("Paid later") {
                    detailRow(borrowed.title, borrowed.note) {
                        MBMoney(amount: borrowed.amount, currency: currency, role: .rowFigure, kind: .amount)
                    }
                }
            }
            MBCardSection("In total") {
                detailRow("You pay now", nil) { MBMoney(amount: plan.payToday, currency: currency, role: .cardFigure, kind: .cost) }
                FoundingPayParts(plan: plan, currency: currency)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MBHairline()
                detailRow("You have now", nil) { MBMoney(amount: plan.available, currency: currency, role: .rowFigure, kind: .amount) }
                MBHairline()
                detailRow("Left in your account", (plan.keepsReserve ? "Above" : "Below") + " the \(currency.amount(plan.personalReserve)) you keep for yourself.") {
                    MBMoney(amount: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount)
                }
                if plan.shortfall > 0 {
                    Text("Short by \(currency.amount(plan.shortfall)). The paperwork and the place are paid first; the rest waits until the money is there.")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
                if customAmount {
                    Button("Keep my reserve") { useReserve() }
                        .buttonStyle(MBQuietButtonStyle())
                } else if plan.shortfall > 0 && plan.available - plan.registrationAndCapital > plan.intoCompany {
                    Text("You can put in all your money, \(currency.amount(max(0, plan.available - plan.registrationAndCapital))), and keep no reserve.")
                        .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Button("Use all my money") { useAll() }
                        .buttonStyle(MBQuietButtonStyle())
                }
            }
    }
}
