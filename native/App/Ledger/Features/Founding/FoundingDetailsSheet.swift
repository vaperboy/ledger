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

    static func haveNow(_ plan: NewCompanyPlan) -> Double { plan.firstRun?.savings ?? plan.available }

    static func shownLines(_ plan: NewCompanyPlan) -> [PlanLine] {
        plan.firstRun == nil ? plan.lines : plan.lines.filter { $0.kind != .workingCapital }
    }

    static func openRows(_ plan: NewCompanyPlan) -> [(id: String, title: String, amount: Double)] {
        var out: [(id: String, title: String, amount: Double)] = []
        if plan.estimate.shareCapital > 0 { out.append(("capital", "Money you put in", plan.estimate.shareCapital)) }
        for g in groups(shownLines(plan)) { out.append((g.id, g.title, g.total)) }
        return out
    }

    static func extraPutIn(_ plan: NewCompanyPlan) -> Double { max(0, plan.intoCompany - plan.neededNow) }

    static func missing(_ plan: NewCompanyPlan, price: Double, keepingReserve: Bool) -> Double {
        max(0, plan.openingShort(price: price, keepingReserve: keepingReserve))
    }

    static func shortNow(_ plan: NewCompanyPlan, keepingReserve: Bool) -> Double {
        max(missing(plan, price: plan.price, keepingReserve: keepingReserve), plan.shortfall)
    }

    static func canPick(_ a: PlanAlternative, _ plan: NewCompanyPlan, keepingReserve: Bool) -> Bool {
        missing(plan, price: a.price, keepingReserve: keepingReserve) <= 0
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

    private enum Tab: String, CaseIterable { case cheaper, open, month }

    @State private var picked: Tab?
    @State private var shown: Set<String> = []
    @State private var way: String?

    private var currency: Currency { summary.currency }

    private var short: Double { FoundingPriceWords.shortNow(plan, keepingReserve: keepingReserve) }

    private var hasCheaper: Bool { short > 0 || !plan.alternatives.isEmpty || !keepingReserve }

    private var tabs: [Tab] {
        var out: [Tab] = [.open]
        if summary.monthly != nil { out.append(.month) }
        if hasCheaper { out.insert(.cheaper, at: short > 0 ? 0 : out.count) }
        return out
    }

    private var tab: Tab {
        let asked: Tab = picked ?? (short > 0 ? .cheaper : .open)
        return tabs.contains(asked) ? asked : .open
    }

    private var chosenWay: PlanAlternative? {
        plan.alternatives.first { $0.id == way && FoundingPriceWords.canPick($0, plan, keepingReserve: keepingReserve) }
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
            headline
            if tabs.count > 1 {
                MBSegmented(selection: Binding(get: { tab }, set: { picked = $0 }), items: tabs,
                            title: { $0 == .open ? "To open" : $0 == .month ? "Each month" : "Cheaper ways" }, label: "Price",
                            identifier: { "price-tab-" + $0.rawValue })
            }
            MBTabPages(items: tabs, selection: Binding(get: { tab }, set: { picked = $0 }), spacing: MB.Space.m) { t in
                switch t {
                case .open: openTab
                case .month: monthTab
                case .cheaper: cheaperTab
                }
            }
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.bottom, MB.Space.l)
        .accessibilityIdentifier("founding-details-sheet")
    }

    @ViewBuilder private var headline: some View {
        let usable: Double = plan.usable(keepingReserve: keepingReserve)
        switch tab {
        case .month:
            if let m = summary.monthly {
                CityPageHeading(title: "About \(currency.amount(m.total)) each month", text: "You start paying this when you open.")
            }
        case .cheaper:
            if let chosen = chosenWay, plan.firstRun == nil {
                CityPageHeading(title: "Now you have enough", text: "\(chosen.title) costs \(currency.amount(chosen.price)) to open.")
                gauge(usable: usable, price: chosen.price)
            } else if short > 0 {
                CityPageHeading(title: "You are \(currency.amount(short)) short", text: "It costs \(currency.amount(plan.price)) to open.")
                gauge(usable: usable, price: plan.price)
            } else {
                CityPageHeading(title: "Now you have enough", text: "These ways cost less still.")
            }
        case .open:
            if let quote = plan.firstRun {
                CityPageHeading(title: "You pay \(currency.amount(quote.paidFromSavings)) yourself",
                                text: "The bank and a grant pay the rest of the \(currency.amount(plan.price)).")
            } else if short > 0 {
                CityPageHeading(title: "\(currency.amount(plan.price)) to open",
                                text: "You can use \(currency.amount(usable)). Papers and place are paid first, the rest waits.")
            } else {
                CityPageHeading(title: "You pay \(currency.amount(plan.payToday)) now",
                                text: "It costs \(currency.amount(plan.price)) to open." + (plan.keptBack > 0 ? " You keep \(currency.amount(plan.keptBack)) of it." : ""))
            }
        }
    }

    private func gauge(usable: Double, price: Double) -> some View {
        let missing: Double = max(0, price - usable)
        let whole: Double = max(1, max(price, usable))
        return VStack(spacing: MB.Space.xs) {
            GeometryReader { (g: GeometryProxy) in
                ZStack(alignment: .leading) {
                    Capsule().fill(MBInk(missing > 0 ? MB.caution : MB.well))
                    Capsule().fill(MB.brass).frame(width: g.size.width * min(1, (missing > 0 ? usable : price) / whole))
                }
            }
            .frame(height: MB.Space.s)
            HStack {
                Text("You can use \(currency.amount(usable))").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text(missing > 0 ? "Missing \(currency.amount(missing))" : "To spare \(currency.amount(usable - price))").mbText(.caption, color: MB.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var openTab: some View {
        if let quote = plan.firstRun {
            FoundingMoneySources(quote: quote, currency: currency)
            row("Paid from your savings", "You have \(currency.amount(FoundingPriceWords.haveNow(plan))) now", quote.paidFromSavings)
            if quote.loan > 0 {
                row("Bank loan", quote.monthlyPayment > 0 ? "About \(currency.amount(quote.monthlyPayment)) a month for 5 years" : nil, quote.loan)
            }
            if quote.grant > 0 { row("Start-up grant", "A gift for the first weeks of running costs.", quote.grant) }
            row("Left in your account", nil, quote.cashAfter)
        }
        if plan.estimate.shareCapital > 0 {
            row("Money you put in", "Still yours. The company starts with it.", plan.estimate.shareCapital)
        }
        ForEach(FoundingPriceWords.groups(FoundingPriceWords.shownLines(plan))) { (g: FoundingPriceWords.Group) in group(g) }
        MBHairline()
        row("To open", nil, plan.price)
        if plan.firstRun == nil && FoundingPriceWords.extraPutIn(plan) > 0.5 {
            row("Extra you put in", "Still yours. More than opening needs.", FoundingPriceWords.extraPutIn(plan))
        }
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
        if !keepingReserve { reserveChoice }
        Text(summary.taxNote).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        Button("Back to the paper") { done() }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("price-back")
    }

    @ViewBuilder private var monthTab: some View {
        if let m = summary.monthly {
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
        ForEach(plan.alternatives, id: \.id) { (a: PlanAlternative) in wayRow(a) }
        if plan.firstRun == nil && plan.personalReserve > 0 { reserveChoice }
        Button(chosenWay == nil ? "Pick a way first" : "Use this way") {
            if let chosen = chosenWay {
                apply(chosen)
                way = nil
                picked = .open
            }
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .disabled(chosenWay == nil)
        .accessibilityIdentifier("way-use")
    }

    private func wayRow(_ a: PlanAlternative) -> some View {
        let usable: Double = plan.usable(keepingReserve: keepingReserve)
        let enough: Bool = FoundingPriceWords.canPick(a, plan, keepingReserve: keepingReserve)
        let gap: Double = FoundingPriceWords.missing(plan, price: a.price, keepingReserve: keepingReserve)
        let chosen: Bool = chosenWay?.id == a.id
        return Button {
            MBHaptics.play(.select)
            way = a.id
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: MB.Space.s) {
                Circle()
                    .strokeBorder(chosen ? MB.brass : MB.inkFaint, lineWidth: chosen ? MB.Space.xs : MB.Stroke.rim)
                    .frame(width: MB.Icon.m, height: MB.Icon.m)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(a.title).mbText(.name, color: enough ? MB.ink : MB.inkSoft)
                    Text("\(currency.amount(a.price)) to open").mbText(.caption, color: MB.inkSoft)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(enough ? "Enough" : "Not enough").mbText(.name, color: enough ? MB.gain : MB.caution)
                    if plan.firstRun == nil {
                        Text(enough ? "\(currency.amount(max(0, usable - a.price))) to spare" : "\(currency.amount(gap)) short").mbText(.caption, color: MB.inkSoft)
                    }
                }
            }
            .padding(.vertical, MB.Space.s)
            .frame(minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(!enough)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("way-" + a.id)
    }

    private var reserveChoice: some View {
        let price: Double = chosenWay?.price ?? plan.price
        let withAll: Double = max(0, price - plan.available)
        let left: String = "After you open, \(currency.amount(max(0, plan.available - price))) is left in your account."
        let line: String = !keepingReserve ? "Nothing is kept back."
            : short > 0 && chosenWay == nil ? "Use it all and nothing is kept back. " + (withAll > 0 ? "Then \(currency.amount(withAll)) is still missing." : "Then you have enough.")
            : left
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text("Money you keep for yourself").mbText(.name)
            MBSegmented(selection: Binding(get: { keepingReserve }, set: { $0 ? useReserve() : useAll() }), items: [true, false],
                        title: { $0 ? "Keep \(currency.compact(plan.personalReserve))" : "Use all \(currency.compact(plan.available))" }, label: "Money you keep",
                        identifier: { "keep-\($0)" })
            Text(line).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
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
