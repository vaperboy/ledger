import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum AtlasTab: String, CaseIterable, Hashable {
    case cover = "Cover", claims = "Claims"
}

struct AtlasApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    @State private var tab: AtlasTab = .cover
    @State private var quoting: AtlasPolicy?
    @State private var covering: AtlasPolicy?
    @State private var choosing: Advisers.Kind?
    @State private var choosingCompany = 0
    @State private var shownActive = 0
    @State private var locking = false
    @State private var seal = false
    private let center = MBReceiptCenter.shared
    private let app = PhoneApp.atlas

    private var summary: AtlasSummary? {
        store.summary("atlas") { (e: GameEngine) -> AtlasSummary in AtlasSummary.make(e) }
    }

    private var currency: Currency? {
        guard let s = summary else { return nil }
        return MBReceiptMoney.currency(s.currencyCode, store)
    }

    private var accent: Color { app.mbAccent.color }

    var body: some View {
        content
            .mbScreen(title: app.title, accent: app.mbAccent, showsBack: true, pinned: {
                MBSegmented(selection: $tab, items: AtlasTab.allCases, title: { (t: AtlasTab) -> String in t.rawValue },
                            style: .tabs, label: "Insurance", identifier: { (t: AtlasTab) -> String in "atlas-tab-\(t.rawValue)" })
                    .padding(.horizontal, MB.Space.page)
                    .padding(.bottom, MB.Space.s)
            }, trailing: { EmptyView() })
            .mbSheet(item: $quoting, title: { (p: AtlasPolicy) -> String in p.name }, detent: .fit) { (p: AtlasPolicy) in quoteSheet(p) }
            .mbSheet(item: $covering, title: { (p: AtlasPolicy) -> String in p.name }, detent: .fit) { (p: AtlasPolicy) in policySheet(p) }
            .onAppear { start() }
            .onChange(of: store.appRequest) { _, _ in take() }
            .onChange(of: summary?.activeCount) { _, _ in sync() }
            .onChange(of: center.current?.id) { _, id in
                if id == nil, locking { lock() }
            }
    }

    @ViewBuilder private var content: some View {
        if store.engine == nil {
            VStack(spacing: MB.Space.l) {
                MBSkeletonCard(kind: .hero)
                HStack(spacing: MB.Space.m) {
                    MBSkeletonCard(kind: .half)
                    MBSkeletonCard(kind: .half)
                }
            }
            .padding(.horizontal, MB.Space.page)
        } else if let s = summary, !s.companies.isEmpty || !s.buildings.isEmpty || !s.claims.isEmpty {
            MBPager(items: AtlasTab.allCases, selection: $tab) { (t: AtlasTab) in
                MBScroll {
                    page(t, s)
                }
            }
        } else {
            MBEmptyState(drawing: .emptyPolicies, title: "Once you run a company, you insure it here.")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-policies")
        }
    }

    @ViewBuilder private func page(_ t: AtlasTab, _ s: AtlasSummary) -> some View {
        switch t {
        case .cover:
            cover(s)
        case .claims:
            if let cur = currency { AtlasClaimsPage(summary: s, currency: cur) }
        }
    }

    private func cover(_ s: AtlasSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            shieldCard(s)
            if let cur = currency, !s.covered.isEmpty || !s.buildings.isEmpty {
                MBFigureGrid(items: figures(s, cur))
                    .mbCard()
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("atlas-figures")
                policiesCard(s, cur)
            }
            if !s.uncovered.isEmpty { uncoveredCard(s) }
            ForEach(s.companies.filter { $0.hasOverview }) { (c: AtlasCompany) in
                AtlasProtection(companyID: c.id, choosing: $choosing, choosingCompany: $choosingCompany, showsName: s.companies.count > 1)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("atlas-home")
    }

    private func figures(_ s: AtlasSummary, _ cur: Currency) -> [MBFigureItem] {
        var out = [MBFigureItem(label: "A month", value: cur.compact(s.monthlyTotal)),
                   MBFigureItem(label: "Insured for", value: cur.compact(s.insuredTotal))]
        if let day = s.nextRenewal {
            let days = max(0, day - s.today)
            out.append(MBFigureItem(label: "Next renewal", value: AtlasSummary.dayText(day), note: days == 0 ? "today" : "in \(days) \(days == 1 ? "day" : "days")"))
        }
        return out
    }

    private func policiesCard(_ s: AtlasSummary, _ cur: Currency) -> some View {
        MBCardSection(title: "Your policies", trailing: {
            Text("\(s.covered.count + s.buildings.count)").mbText(.caption, color: MB.inkSoft)
        }) {
            MBRowStack {
                ForEach(s.covered) { (p: AtlasPolicy) in coveredRow(p, cur, showsCompany: s.companies.count > 1) }
                ForEach(s.buildings) { (b: BuildingCoverRow) in
                    MBRow(title: b.name, subtitle: "Up to \(cur.compact(b.insuredAmount))",
                          leading: { MBIconWell(icon: .shield, color: accent) },
                          trailing: { premium(cur.compact(b.weeklyPremium * 52 / 12)) })
                }
            }
        }
    }

    private func premium(_ text: String) -> some View {
        VStack(alignment: .trailing, spacing: MB.Space.xxs) {
            Text(text).mbText(.rowFigure)
            Text("a month").mbText(.micro, color: MB.inkSoft)
        }
    }

    private func coveredRow(_ p: AtlasPolicy, _ cur: Currency, showsCompany: Bool) -> some View {
        var words = "Up to \(cur.compact(p.insured))"
        if let day = p.renewalDay { words += ", renews \(AtlasSummary.dayText(day))" }
        if showsCompany { words = p.companyName + " \u{00B7} " + words }
        return Button {
            MBHaptics.play(.tick)
            covering = p
        } label: {
            MBRow(title: p.name, subtitle: words, leading: { art(p, size: MBRowMetrics.slot) }, trailing: { premium(cur.compact(p.monthly)) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("atlas-cancel-\(p.product)")
    }

    private func uncoveredCard(_ s: AtlasSummary) -> some View {
        MBCardSection("Not covered") {
            MBRowStack {
                ForEach(s.uncovered) { (p: AtlasPolicy) in uncoveredRow(p, showsCompany: s.companies.count > 1) }
            }
        }
    }

    private func uncoveredRow(_ p: AtlasPolicy, showsCompany: Bool) -> some View {
        var words = currency.map { "From \($0.compact(p.monthly)) a month" } ?? "Not covered"
        if showsCompany { words = p.companyName + " \u{00B7} " + words }
        return Button {
            MBHaptics.play(.tick)
            quoting = p
        } label: {
            MBRow(title: p.name, subtitle: words, leading: { art(p, size: MBRowMetrics.slot) }, trailing: { Text("Get cover").mbText(.button, color: accent) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("atlas-policy-\(p.product)")
    }

    private func company(_ id: Int) -> AtlasCompany? { summary?.companies.first { (c: AtlasCompany) -> Bool in c.id == id } }

    private func shieldCard(_ s: AtlasSummary) -> some View {
        let full = s.count > 0 && shownActive == s.count
        let missing = s.uncovered.first
        return HStack(spacing: MB.Space.l) {
            ZStack {
                MBRingGauge(value: s.count > 0 ? Double(shownActive) / Double(s.count) : 0, label: "Cover", tone: full ? .gain : .brass, size: .s96)
                    .accessibilityHidden(true)
                MBIconView(.shield, size: 36, color: full ? MB.gain : accent)
                if seal {
                    MBSeal(text: "Covered", feel: .sealThud, cue: .stamp)
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.3)))
                }
            }
            .mbReceiptTarget("atlas-shield")
            .accessibilityIdentifier("atlas-shield")
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if s.hasOverview {
                    Text(s.activeCount == s.count && s.count > 0 ? "Fully covered" : "\(s.activeCount) of \(s.count) covered").mbText(.cardTitle)
                    if let missing {
                        Text("\(missing.name) is not covered at \(missing.companyName).").mbText(.caption, color: MB.inkSoft)
                        Text("Uninsured losses come out of your account").mbText(.caption, color: MB.caution)
                    } else {
                        Text("Every policy on offer is in force.").mbText(.caption, color: MB.inkSoft)
                    }
                } else {
                    Text("Insurance opens with your first week").mbText(.body)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private func art(_ p: AtlasPolicy, size: CGFloat) -> some View {
        ArtImage(source: p.art, size: CGSize(width: size, height: size), shape: .rounded(MB.Radius.slot / size)) {
            MBIconView(.shield, size: size * 0.5, color: accent)
                .frame(width: size, height: size)
        }
    }

    private func quoteSheet(_ p: AtlasPolicy) -> some View {
        let s = summary
        let company = p.companyName
        let insurer = self.company(p.companyID)?.insurerName
        let cur = currency
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.l) {
                art(p, size: 64)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    if let cur { MBMoney(amount: p.yearly, currency: cur, role: .bigFigure, kind: .cost) }
                    Text("a year").mbText(.caption, color: MB.inkSoft)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("What is covered").mbText(.overline, color: MB.inkSoft)
                MBRow(title: p.blurb, leading: { MBIconView(.check, size: MB.Icon.m, color: MB.gain) })
                if let cur, let s {
                    MBRow(title: "A covered loss is paid after a deductible of about \(cur.compact(s.deductible)).", leading: { MBIconView(.check, size: MB.Icon.m, color: MB.gain) })
                }
                if let insurer {
                    MBRow(title: "Insurer: \(insurer)", leading: { MBIconView(.check, size: MB.Icon.m, color: MB.gain) })
                }
            }
            if insurer == nil {
                MBRow(title: "No insurer chosen for \(company)", leading: { MBIconView(.warning, size: MB.Icon.m, color: MB.caution) })
                    .accessibilityIdentifier("atlas-no-insurer")
            }
            VStack(alignment: .leading, spacing: 0) {
                fact("Starts", s?.dateText ?? "")
                if let cur { fact("Insured for up to", cur.compact(p.insured)) }
                fact("Runs", "Renews every year by itself")
                if let cur { fact("Paid weekly", cur.unitPrice(p.weekly)) }
                fact("Paid from", company)
            }
            if insurer == nil {
                Button("Choose an insurer") {
                    quoting = nil
                    choosingCompany = p.companyID
                    choosing = .insurer
                }
                .buttonStyle(MBQuietButtonStyle())
            }
            if let s, insurer != nil {
                BrandPayBar(total: p.yearly, currencyCode: s.currencyCode, caption: "a year, paid weekly from " + company,
                            holdTitle: "Buy policy", blockedReason: nil,
                            identifier: "atlas-confirm") { buy(p, s, company) }
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func fact(_ label: String, _ value: String) -> some View {
        MBRow(title: label) { Text(value).mbText(.caption, color: MB.inkSoft) }
    }

    private func policySheet(_ p: AtlasPolicy) -> some View {
        let s = summary
        let cur = currency
        let month: String = cur?.compact(p.monthly) ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.l) {
                art(p, size: 64)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(p.name).mbText(.name)
                    if !p.number.isEmpty { Text(p.number).mbText(.caption, color: MB.inkSoft) }
                }
            }
            if let day = p.sinceDay {
                Text("In force since " + AtlasSummary.dayText(day) + " " + String(GameCalendar.year(week: day / 7))).mbText(.body)
                    .accessibilityIdentifier("atlas-since")
            }
            if let cur { MBMoney(amount: p.yearly, currency: cur, role: .bigFigure, kind: .cost) }
            VStack(alignment: .leading, spacing: 0) {
                fact("Company", p.companyName)
                if let cur { fact("Insured for up to", cur.compact(p.insured)) }
                if let cur { fact("Paid weekly", cur.unitPrice(p.weekly)) }
                if let day = p.renewalDay { fact("Renews", AtlasSummary.dayText(day) + " " + String(GameCalendar.year(week: day / 7))) }
                if let s, let cur { fact("You pay the first", "about " + cur.compact(s.deductible)) }
            }
            Text(p.blurb).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBConfirmButton(title: "Cancel", doneTitle: "Cancelled", tone: .danger, identifier: "atlas-cancel") {
                cancel(p, month: month)
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func buy(_ p: AtlasPolicy, _ s: AtlasSummary, _ company: String) -> BrandPayResult {
        let id = p.companyID
        let product = p.product
        locking = true
        let outcome: InsuranceOutcome? = store.act { $0.buyInsurance(companyID: id, product: product, receiptCompanyID: id) }
        guard let outcome else {
            locking = false
            return .refused("That policy could not be bought.")
        }
        switch outcome.result {
        case .done:
            quoting = nil
            return .paid(MBReceiptSummary(id: outcome.number + s.dateText, app: .atlas, brand: "Atlas Insurance",
                                          lines: [MBReceiptLine(id: product, name: p.name + " policy", amount: p.yearly)],
                                          total: p.yearly, totalCaption: "A year, paid weekly", currencyCode: s.currencyCode,
                                          dateText: s.dateText, reference: outcome.number, targetID: "atlas-shield"))
        case .needInsurer:
            locking = false
            return .refused("Choose an insurer for \(company) first.")
        default:
            locking = false
            return .refused("That policy could not be bought.")
        }
    }

    private func cancel(_ p: AtlasPolicy, month: String) {
        let id = p.companyID
        let product = p.product
        let r = store.act { $0.toggleInsurancePolicy(companyID: id, product: product) }
        if case .done? = r {
            covering = nil
            store.show("\(p.name) cancelled. You save about \(month) a month.", tone: "n")
        } else {
            store.show("That policy could not be cancelled.", tone: "bad")
        }
    }

    private func start() {
        if summary?.covered.contains(where: { $0.renewalDay == nil }) == true { store.act { $0.settlePolicyDates() } }
        shownActive = summary?.activeCount ?? 0
        take()
    }

    private func take() {
        _ = store.takeAtlasRequest()
    }

    private func sync() {
        guard !locking, center.current == nil, let n = summary?.activeCount else { return }
        withAnimation(MBMotion.gauge) { shownActive = n }
    }

    private func lock() {
        guard let s = summary else { return }
        locking = false
        let full = s.count > 0 && s.activeCount == s.count
        withAnimation(MBMotion.gauge, completionCriteria: .logicallyComplete) {
            shownActive = s.activeCount
        } completion: {
            if full {
                withAnimation(MBMotion.reward) { seal = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6 * TestHooks.shared.slow) {
                    withAnimation(MBMotion.exit) { seal = false }
                }
            } else {
                MBHaptics.play(.stamp)
                MBSound.play(.stamp)
            }
        }
    }
}
