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

    @DayKept("insurance") private var tab: AtlasTab = .cover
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

    private var accent: Color { app.look.accent }

    var body: some View {
        content
            .coachAnchor(.insuranceHome)
            .mbScreen(title: "Atlas", accent: app.mbAccent, showsBack: true, pinned: {
                AtlasTabs(selection: $tab, openClaims: summary?.openClaims.count ?? 0)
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
        VStack(alignment: .leading, spacing: MB.Space.xl) {
            headline(s)
            if let cur = currency {
                ForEach(s.openClaims) { (c: InsuranceClaim) in coverClaim(c, s, cur) }
            }
            if !s.policies.isEmpty || !s.buildings.isEmpty { coverList(s) }
            if let cur = currency, !s.covered.isEmpty || !s.buildings.isEmpty {
                MBFigureGrid(items: figures(s, cur))
                    .mbCard(lift: .flat)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("atlas-figures")
            }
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

    private func headline(_ s: AtlasSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            AtlasTitle(text: headlineText(s), size: AtlasMetrics.headline)
                .contentTransition(reduceMotion ? .identity : .numericText())
            if s.hasOverview {
                if let cur = currency { Text(weeklyText(s, cur)).mbText(.body, color: MB.inkSoft) }
                if !s.uncovered.isEmpty { Text("Uninsured losses come out of your account").mbText(.caption, color: MB.caution) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottomTrailing) {
            if seal {
                MBSeal(text: "Covered", feel: .sealThud, cue: .stamp)
                    .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.3)))
            }
        }
        .mbReceiptTarget("atlas-shield")
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("atlas-shield")
    }

    private func headlineText(_ s: AtlasSummary) -> String {
        guard s.hasOverview, s.count > 0 else { return "Insurance opens with your first week" }
        let who: String = s.companies.count == 1 ? s.companies[0].name + " is" : "Your companies are"
        if shownActive >= s.count { return who + " covered for all \(s.count) risks" }
        return who + " covered for \(shownActive) of \(s.count) risks"
    }

    private func weeklyText(_ s: AtlasSummary, _ cur: Currency) -> String {
        let weekly: Double = s.monthlyTotal * 12 / 52
        return weekly > 0 ? cur.compact(weekly) + " a week for your cover" : "Nothing is covered yet"
    }

    private func coverClaim(_ c: InsuranceClaim, _ s: AtlasSummary, _ cur: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            tab = .claims
        } label: {
            AtlasClaimCard(claim: c, today: s.today, currency: cur)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("atlas-cover-claim-\(c.id)")
    }

    private func coverList(_ s: AtlasSummary) -> some View {
        let named: Bool = s.companies.count > 1
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            AtlasTitle(text: "Your cover", size: AtlasMetrics.heading)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                if let cur = currency {
                    ForEach(s.covered) { (p: AtlasPolicy) in coveredRow(p, cur, showsCompany: named) }
                    ForEach(s.buildings) { (b: BuildingCoverRow) in
                        AtlasRow(icon: .home, filled: true, title: b.name, detail: "Up to \(cur.compact(b.insuredAmount))",
                                 trailing: cur.compact(b.weeklyPremium * 52 / 12), trailingNote: "a month")
                    }
                }
                ForEach(s.uncovered) { (p: AtlasPolicy) in uncoveredRow(p, showsCompany: named) }
            }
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
            AtlasRow(icon: AtlasRow.icon(p.product), filled: true, title: p.name, detail: words, trailing: cur.compact(p.monthly), trailingNote: "a month")
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("atlas-cancel-\(p.product)")
    }

    private func uncoveredRow(_ p: AtlasPolicy, showsCompany: Bool) -> some View {
        var words = currency.map { "Not covered, from \($0.compact(p.monthly)) a month" } ?? "Not covered"
        if showsCompany { words = p.companyName + " \u{00B7} " + words }
        return Button {
            MBHaptics.play(.tick)
            quoting = p
        } label: {
            AtlasRow(icon: AtlasRow.icon(p.product), filled: false, title: p.name, detail: words, trailing: "Add", trailingNote: nil)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("atlas-policy-\(p.product)")
    }

    private func company(_ id: Int) -> AtlasCompany? { summary?.companies.first { (c: AtlasCompany) -> Bool in c.id == id } }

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
