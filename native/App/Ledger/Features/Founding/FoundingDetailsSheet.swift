import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

enum FoundingPriceWords {
    struct Group: Identifiable, Equatable {
        var id: String
        var title: String
        var lines: [PlanLine]
        var total: Double { lines.reduce(0) { $0 + $1.amount } }
    }

    static let ids: [(id: String, title: String, lineIDs: [String])] = [
        ("equipment", "Equipment", ["reqEq", "reqVeh", "optEq"]),
        ("fees", "Papers", ["docs", "reg", "abroad"]),
        ("goods", "Opening goods", ["stock"]),
        ("premises", "The place", ["deposit", "fitout", "prem", "property", "wait"]),
        ("kept", "Keep ready in your account", ["payroll", "buffer"]),
    ]

    static func groups(_ lines: [PlanLine]) -> [Group] {
        var known: Set<String> = []
        var out: [Group] = []
        for g in ids {
            known.formUnion(g.lineIDs)
            let rows: [PlanLine] = lines.filter { g.lineIDs.contains($0.id) }
            if !rows.isEmpty { out.append(Group(id: g.id, title: g.title, lines: rows)) }
        }
        let rest: [PlanLine] = lines.filter { !known.contains($0.id) }
        if !rest.isEmpty { out.append(Group(id: "other", title: "Other", lines: rest)) }
        return out
    }
}

struct FoundingDetailsSheet: View {
    var plan: NewCompanyPlan
    var summary: FoundCompanySummary
    var keepingReserve: Bool
    var useAll: () -> Void
    var useReserve: () -> Void
    var apply: (PlanAlternative) -> Void
    var done: () -> Void

    private enum Tab: String, CaseIterable { case open, month, cheaper }

    @State private var tab = Tab.open
    @State private var shown: Set<String> = []
    @State private var way: String?

    private var currency: Currency { summary.currency }

    private var short: Double { plan.shortfall }

    private var tabs: [Tab] {
        var out: [Tab] = [.open]
        if summary.monthly != nil { out.append(.month) }
        if short > 0 || !plan.alternatives.isEmpty { out.append(.cheaper) }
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

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if tabs.count > 1 {
                MBSegmented(selection: $tab, items: tabs, title: { $0 == .open ? "To open" : $0 == .month ? "Each month" : "Cheaper ways" }, label: "Price",
                            identifier: { "price-tab-" + $0.rawValue })
            }
            switch tab {
            case .open: openTab
            case .month: monthTab
            case .cheaper: cheaperTab
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .accessibilityIdentifier("founding-details-sheet")
    }

    @ViewBuilder private var openTab: some View {
        if let quote = plan.firstRun {
            CityPageHeading(title: "You pay \(currency.amount(quote.paidFromSavings)) yourself",
                            text: "The bank and a grant pay the rest of the \(currency.amount(plan.price)).")
            FoundingMoneySources(quote: quote, currency: currency)
            row("Paid from your savings", "You have \(currency.amount(plan.available)) now", quote.paidFromSavings)
            if quote.loan > 0 {
                row("Bank loan", quote.monthlyPayment > 0 ? "About \(currency.amount(quote.monthlyPayment)) a month for 5 years" : nil, quote.loan)
            }
            if quote.grant > 0 { row("Start-up grant", "A gift for the first weeks of running costs.", quote.grant) }
            row("Left in your account", nil, quote.cashAfter)
        } else {
            CityPageHeading(title: "You pay \(currency.amount(plan.payToday)) now",
                            text: "It costs \(currency.amount(plan.price)) to open." + (plan.keptBack > 0 ? " You keep \(currency.amount(plan.keptBack)) of it." : ""))
        }
        if plan.ownMoneyIn > 0 {
            row("Money you put in", "Still yours. The company starts with it.", plan.ownMoneyIn)
        }
        ForEach(FoundingPriceWords.groups(plan.lines)) { (g: FoundingPriceWords.Group) in group(g) }
        if plan.estimate.shareCapital > 0 {
            row("Share capital", "Registered as your investment. The money stays in your account.", plan.estimate.shareCapital)
        }
        MBHairline()
        row("To open", nil, plan.price)
        if let borrowed { row(borrowed.title, borrowed.note, borrowed.amount) }
        if plan.firstRun == nil {
            card {
                row("You have", nil, plan.available)
                row("You pay now", nil, plan.payToday)
                row("Left", (plan.keepsReserve ? "Above" : "Below") + " the \(currency.amount(plan.personalReserve)) you keep for yourself.", plan.accountsAfter)
            }
        } else if let refusal = plan.firstRun?.refusal {
            Text(refusal).mbText(.caption, color: MB.caution).fixedSize(horizontal: false, vertical: true)
        }
        if !plan.risks.isEmpty {
            MBCardSection("Risks") {
                ForEach(Array(plan.risks.enumerated()), id: \.offset) { (_: Int, r: String) in
                    Text(r).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        Text(summary.taxNote).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        Button("Back to the paper") { done() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("price-back")
    }

    @ViewBuilder private var monthTab: some View {
        if let m = summary.monthly {
            CityPageHeading(title: "About \(currency.amount(m.total)) each month", text: "You start paying this when you open.")
            ForEach(m.lines, id: \.id) { (l: FinanceLine) in
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    row(l.id == "wages" ? "Wages for \(m.staffCount) \(m.staffCount == 1 ? "person" : "people")" : l.label, nil, l.amount)
                    GeometryReader { (g: GeometryProxy) in
                        Capsule().fill(MB.brass).frame(width: max(2, g.size.width * (m.total > 0 ? min(1, max(0, l.amount / m.total)) : 0)))
                    }
                    .frame(height: MB.Space.xs)
                    .accessibilityHidden(true)
                }
            }
            MBHairline()
            row("In all, about", nil, m.total)
        }
    }

    @ViewBuilder private var cheaperTab: some View {
        let usable: Double = plan.usable(keepingReserve: keepingReserve)
        let chosen: PlanAlternative? = plan.alternatives.first { $0.id == way }
        CityPageHeading(title: short > 0 ? "You are \(currency.amount(short)) short" : "Now you have enough",
                        text: short > 0 ? "Pick a way to start with less." : "These ways cost less still.")
        row("You can use", nil, usable)
        ForEach(plan.alternatives, id: \.id) { (a: PlanAlternative) in
            MBChoiceRow(title: a.title, subtitle: (a.needed <= usable ? "Enough. " : "Not enough. ") + a.detail, trailing: currency.compact(a.needed), selected: way == a.id) { way = a.id }
                .accessibilityIdentifier("way-" + a.id)
        }
        if plan.firstRun == nil && plan.personalReserve > 0 {
            Text("Money you keep for yourself").mbText(.name)
            MBSegmented(selection: Binding(get: { keepingReserve }, set: { $0 ? useReserve() : useAll() }), items: [true, false],
                        title: { $0 ? "Keep \(currency.compact(plan.personalReserve))" : "Use all" }, label: "Money you keep", identifier: { "keep-\($0)" })
        }
        Button(chosen == nil ? "Pick a way first" : "Use this way") {
            if let chosen {
                apply(chosen)
                way = nil
                tab = .open
            }
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .disabled(chosen == nil)
        .accessibilityIdentifier("way-use")
    }

    @ViewBuilder private func group(_ g: FoundingPriceWords.Group) -> some View {
        let open: Bool = shown.contains(g.id)
        Button {
            MBHaptics.play(.tick)
            if open { shown.remove(g.id) } else { shown.insert(g.id) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Text(g.title).mbText(.name, color: MB.ink).multilineTextAlignment(.leading)
                Spacer(minLength: MB.Space.s)
                Text(currency.amount(g.total)).mbText(.rowFigure, color: MB.ink)
                MBIconView(.chevronUpChevronDown, size: MB.Icon.s, color: MB.inkFaint)
            }
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("price-group-" + g.id)
        if open {
            ForEach(g.lines, id: \.id) { (l: PlanLine) in
                row(l.title, l.note.isEmpty ? nil : l.note, l.amount).padding(.leading, MB.Space.m)
            }
        }
    }

    private func row(_ title: String, _ subtitle: String?, _ amount: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.name, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(currency.amount(amount)).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.vertical, MB.Space.xs)
        .accessibilityElement(children: .combine)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
    }
}

private struct FoundingMoneySources: View {
    var quote: FirstRunQuote
    var currency: Currency

    var body: some View {
        let parts: [(String, Double, Color)] = [("Savings", quote.paidFromSavings, MB.brass), ("Bank loan", quote.loan, MB.caution), ("Grant", quote.grant, MB.gain)]
        let total: Double = parts.reduce(0) { $0 + max(0, $1.1) }
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            GeometryReader { (g: GeometryProxy) in
                HStack(spacing: MB.Space.xxs) {
                    ForEach(parts.indices, id: \.self) { (i: Int) in
                        if parts[i].1 > 0 && total > 0 {
                            Rectangle().fill(MBInk(parts[i].2)).frame(width: max(2, (g.size.width - MB.Space.s) * parts[i].1 / total))
                        }
                    }
                }
            }
            .frame(height: MB.Space.m)
            .clipShape(Capsule())
            WrapRow(spacing: MB.Space.m) {
                ForEach(parts.indices, id: \.self) { (i: Int) in
                    if parts[i].1 > 0 {
                        HStack(spacing: MB.Space.xxs) {
                            Circle().fill(MBInk(parts[i].2)).frame(width: MB.Space.s, height: MB.Space.s)
                            Text("\(parts[i].0) \(currency.compact(parts[i].1))").mbText(.caption, color: MB.inkSoft)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
