import SwiftUI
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

    private var mortgage: Double? {
        guard plan.premisesKind == .place, plan.pick?.buy == true,
              let o = plan.options.first(where: { $0.index == (plan.pick?.listingIndex ?? plan.standardIndex) }) else { return nil }
        let rest: Double = o.purchasePrice - o.downPayment
        return rest > 0 ? rest : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            ForEach(parts) { (part: Part) in
                MBCardSection(part.title) {
                    ForEach(Array(part.lines.enumerated()), id: \.element.id) { (n: Int, l: PlanLine) in
                        if n > 0 { MBHairline() }
                        MBRow(title: l.title, subtitle: l.note.isEmpty ? nil : l.note) {
                            MBMoney(amount: l.amount, currency: currency, role: .rowFigure, kind: .cost)
                        }
                    }
                }
            }
            if plan.estimate.shareCapital > 0 {
                MBCardSection("Share capital") {
                    MBRow(title: "Registered as your investment", subtitle: "The money stays in your account.") {
                        MBMoney(amount: plan.estimate.shareCapital, currency: currency, role: .rowFigure, kind: .cost)
                    }
                }
            }
            if let mortgage {
                MBCardSection("What the bank lends") {
                    MBRow(title: "Mortgage on the place", subtitle: "Repaid over 15 years. Not paid today.") {
                        MBMoney(amount: mortgage, currency: currency, role: .rowFigure, kind: .amount)
                    }
                }
            }
            MBCardSection("In total") {
                MBRow(title: "Total price") { MBMoney(amount: plan.payToday, currency: currency, role: .cardFigure, kind: .cost) }
                MBHairline()
                MBRow(title: "You have now") { MBMoney(amount: plan.available, currency: currency, role: .rowFigure, kind: .amount) }
                MBHairline()
                MBRow(title: "Left in your account", subtitle: (plan.keepsReserve ? "Above" : "Below") + " the \(currency.display(plan.personalReserve)) you keep for yourself.") {
                    MBMoney(amount: plan.accountsAfter, currency: currency, role: .rowFigure, kind: .amount)
                }
                if plan.shortfall > 0 {
                    Text("Short by \(currency.display(plan.shortfall)). The paperwork and the place are paid first; the rest waits until the money is there.")
                        .mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
                }
                if customAmount {
                    Button("Keep my reserve") { useReserve() }
                        .buttonStyle(MBQuietButtonStyle())
                } else if plan.shortfall > 0 && plan.available - plan.registrationAndCapital > plan.intoCompany {
                    Text("You can put in all your money, \(currency.display(max(0, plan.available - plan.registrationAndCapital))), and keep no reserve.")
                        .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Button("Use all my money") { useAll() }
                        .buttonStyle(MBQuietButtonStyle())
                }
            }
            if let m = summary.monthly {
                MBCardSection("Each month after opening") {
                    ForEach(Array(m.lines.enumerated()), id: \.element.id) { (n: Int, l: FinanceLine) in
                        if n > 0 { MBHairline() }
                        MBRow(title: l.id == "wages" ? "Wages for \(m.staffCount) \(m.staffCount == 1 ? "person" : "people")" : l.label) {
                            MBMoney(amount: l.amount, currency: currency, role: .rowFigure, kind: .cost)
                        }
                    }
                    MBHairline()
                    MBRow(title: "About") { MBMoney(amount: m.total, currency: currency, role: .rowFigure, kind: .cost) }
                }
            }
            if !plan.alternatives.isEmpty {
                MBCardSection("Cheaper ways to start") {
                    ForEach(Array(plan.alternatives.enumerated()), id: \.element.id) { (n: Int, a: PlanAlternative) in
                        if n > 0 { MBHairline() }
                        MBRow(title: a.title, subtitle: a.detail) { MBChip(title: "Use this") { apply(a) } }
                    }
                }
            }
            Text(summary.taxNote).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .accessibilityIdentifier("founding-details-sheet")
    }
}
