import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasPolicy: Equatable, Identifiable, Sendable {
    let id: String
    let product: String
    let companyID: Int
    let companyName: String
    let name: String
    let blurb: String
    let isOn: Bool
    let yearly: Double
    let weekly: Double
    let number: String
    let art: ArtSource?
}

struct AtlasCompany: Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let insurerName: String?
    let hasOverview: Bool
}

struct AtlasSummary: ScreenSummary {
    var companies: [AtlasCompany]
    var policies: [AtlasPolicy]
    var activeCount: Int
    var count: Int
    var yearlyTotal: Double
    var deductible: Double
    var cash: Double
    var currencyCode: String
    var askBelow: Double
    var dateText: String
    var hasOverview: Bool

    static func make(_ e: GameEngine) -> AtlasSummary {
        let live: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let cur: Currency = e.homeCurrency
        let date: String = BrandMoney.dateText(week: e.state.week, day: e.state.day)
        var companies: [AtlasCompany] = []
        var policies: [AtlasPolicy] = []
        var active = 0
        var weekly = 0.0
        for c in live {
            let o: CoverageOverview? = e.coverageOverview(companyID: c.id)
            companies.append(AtlasCompany(id: c.id, name: c.name, insurerName: o?.insurer?.name, hasOverview: o != nil))
            active += o?.activeCount ?? 0
            weekly += o?.weeklyPremiums ?? 0
            for p in o?.policies ?? [] {
                policies.append(AtlasPolicy(id: "\(c.id).\(p.id)", product: p.id, companyID: c.id, companyName: c.name, name: p.name, blurb: p.blurb, isOn: p.isOn,
                                            yearly: p.weeklyPremium * 52, weekly: p.weeklyPremium,
                                            number: e.policyRecord(companyID: c.id, product: p.id)?.number ?? "",
                                            art: ArtLibrary.cellSource(.items, ArtLibrary.itemKey(group: "insurance", familyKey: p.id, seed: p.id) ?? "")))
            }
        }
        return AtlasSummary(companies: companies, policies: policies, activeCount: active, count: policies.count, yearlyTotal: weekly * 52,
                            deductible: cur.scaledPrice(10000), cash: e.state.cash, currencyCode: cur.country.currencyCode,
                            askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur), dateText: date,
                            hasOverview: companies.contains { (c: AtlasCompany) -> Bool in c.hasOverview })
    }
}

struct AtlasApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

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
            .mbScreen(title: app.title, accent: app.mbAccent)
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
        } else if let s = summary, !s.companies.isEmpty {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    shieldCard(s)
                    if s.hasOverview {
                        MBRowStack {
                            ForEach(s.policies) { (p: AtlasPolicy) in policyRow(p) }
                        }
                        .mbCard(lift: .flat)
                        ForEach(s.companies.filter { $0.hasOverview }) { (c: AtlasCompany) in
                            AtlasProtection(companyID: c.id, choosing: $choosing, choosingCompany: $choosingCompany, showsName: s.companies.count > 1)
                        }
                    }
                }
                .accessibilityIdentifier("atlas-home")
            }
        } else {
            MBEmptyState(drawing: .emptyPolicies, title: "Once you run a company, you insure it here.")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-policies")
        }
    }

    private func company(_ id: Int) -> AtlasCompany? { summary?.companies.first { (c: AtlasCompany) -> Bool in c.id == id } }

    private func shieldCard(_ s: AtlasSummary) -> some View {
        let full = s.count > 0 && shownActive == s.count
        return HStack(spacing: MB.Space.l) {
            ZStack {
                MBIconView(.shield, size: 36, color: full ? MB.gain : accent)
                if seal {
                    MBSeal(text: "Covered", feel: .sealThud, cue: .stamp)
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.3)))
                }
            }
            .frame(width: 48, height: 48)
            .mbReceiptTarget("atlas-shield")
            .accessibilityIdentifier("atlas-shield")
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                if s.hasOverview {
                    Text(s.count > 0 && s.activeCount == s.count ? "Fully covered" : "\(s.activeCount) of \(s.count) covered").mbText(.cardTitle)
                    if let cur = currency {
                        Text(cur.short(s.yearlyTotal) + " a year, paid weekly").mbText(.caption, color: MB.inkSoft)
                    }
                    if s.activeCount < s.count {
                        Text("Uninsured losses come out of your account").mbText(.caption, color: MB.caution)
                    }
                } else {
                    Text("Insurance opens with your first week").mbText(.body)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func policyRow(_ p: AtlasPolicy) -> some View {
        Button {
            MBHaptics.play(.tick)
            if p.isOn { covering = p } else { quoting = p }
        } label: {
            MBRow(title: p.name, subtitle: p.companyName + (currency.map { " \u{00B7} " + $0.short(p.yearly) + " a year" } ?? ""),
                  leading: { art(p, size: 40) },
                  trailing: { if p.isOn { MBStatusPill(text: "In force", state: .ok) } else { MBStatusPill(text: "Not covered", state: .closed) } })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(p.isOn ? "atlas-cancel-\(p.product)" : "atlas-policy-\(p.product)")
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
                    MBRow(title: "A covered loss is paid after a deductible of about \(cur.short(s.deductible)).", leading: { MBIconView(.check, size: MB.Icon.m, color: MB.gain) })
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
                fact("Runs", "Until you switch it off")
                if let cur { fact("Paid weekly", cur.short(p.weekly)) }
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
                            holdTitle: "Hold to buy policy", blockedReason: nil,
                            askBelow: s.askBelow, identifier: "atlas-confirm") { buy(p, s, company) }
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
        let month: String = cur?.short(p.yearly / 12) ?? ""
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.l) {
                art(p, size: 64)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(p.name).mbText(.name)
                    if !p.number.isEmpty { Text(p.number).mbText(.caption, color: MB.inkSoft) }
                }
            }
            Text("In force since " + (s?.dateText ?? "")).mbText(.body)
            if let cur { MBMoney(amount: p.yearly, currency: cur, role: .bigFigure, kind: .cost) }
            MBHoldButton(title: "Hold to cancel", doneTitle: "Cancelled", tone: .danger, identifier: "atlas-cancel") {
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
