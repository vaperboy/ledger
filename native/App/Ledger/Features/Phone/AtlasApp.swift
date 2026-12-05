import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasPolicy: Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let blurb: String
    let isOn: Bool
    let yearly: Double
    let weekly: Double
    let number: String
    let icon: MBIcon

    static func icon(for product: String) -> MBIcon {
        switch product {
        case "prop": return .building
        case "liab": return .scales
        case "cyber": return .lock
        case "bi": return .hourglass
        case "key": return .person
        case "prof": return .licence
        case "stock": return .opsBox
        default: return .shield
        }
    }
}

struct AtlasSummary: ScreenSummary {
    var live: [BrandPayer]
    var policies: [AtlasPolicy]
    var activeCount: Int
    var count: Int
    var yearlyTotal: Double
    var insurerName: String?
    var deductible: Double
    var startText: String
    var cash: Double
    var currencyCode: String
    var askBelow: Double
    var dateText: String
    var hasOverview: Bool

    static func make(_ e: GameEngine, companyID: Int) -> AtlasSummary {
        let companies: [Company] = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        let live: [BrandPayer] = companies.map { (c: Company) -> BrandPayer in
            BrandPayer(id: c.id, name: c.name, cash: c.cash, after: c.cash, currencyCode: e.currency(for: c).country.currencyCode,
                       shortBy: 0)
        }
        let co: Company? = e.state.company(companyID)
        let cur: Currency = co.map { e.currency(for: $0) } ?? e.homeCurrency
        let date: String = BrandMoney.dateText(week: e.state.week, day: e.state.day)
        let o: CoverageOverview? = e.coverageOverview(companyID: companyID)
        let rows: [InsurancePolicyRow] = o?.policies ?? []
        let policies: [AtlasPolicy] = rows.map { (p: InsurancePolicyRow) -> AtlasPolicy in
            AtlasPolicy(id: p.id, name: p.name, blurb: p.blurb, isOn: p.isOn, yearly: p.weeklyPremium * 52, weekly: p.weeklyPremium,
                        number: e.policyRecord(companyID: companyID, product: p.id)?.number ?? "",
                        icon: AtlasPolicy.icon(for: p.id))
        }
        return AtlasSummary(live: live, policies: policies, activeCount: o?.activeCount ?? 0, count: rows.count,
                            yearlyTotal: (o?.weeklyPremiums ?? 0) * 52, insurerName: o?.insurer?.name, deductible: cur.scaledPrice(10000),
                            startText: date, cash: co?.cash ?? 0, currencyCode: cur.country.currencyCode,
                            askBelow: ConfirmThreshold.limit(step: ConfirmThreshold.step, currency: cur), dateText: date, hasOverview: o != nil)
    }
}

struct AtlasApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion

    @State private var companyID = 0
    @State private var quoting: AtlasPolicy?
    @State private var covering: AtlasPolicy?
    @State private var shownActive = 0
    @State private var locking = false
    @State private var seal = false
    private let center = MBReceiptCenter.shared
    private let app = PhoneApp.atlas

    private var liveID: Int? {
        guard let e = store.engine else { return nil }
        let live = e.state.companies.filter { (c: Company) -> Bool in c.status.isLive }
        if live.contains(where: { (c: Company) -> Bool in c.id == companyID }) { return companyID }
        return live.first?.id
    }

    private var summary: AtlasSummary? {
        guard let id = liveID else { return nil }
        return store.summary("atlas.\(id)") { (e: GameEngine) -> AtlasSummary in AtlasSummary.make(e, companyID: id) }
    }

    private var currency: Currency? {
        guard let s = summary else { return nil }
        return MBReceiptMoney.currency(s.currencyCode, store)
    }

    private var accent: Color { app.mbAccent.color }

    var body: some View {
        content
            .mbScreen(title: app.title, accent: app.mbAccent, pinned: { insureMenu }) {
                if let s = summary, let name = payerName(s) {
                    MBCashPill(label: "Cash", amount: s.cash, currencyCode: s.currencyCode, spokenOwner: name)
                }
            }
            .mbSheet(item: $quoting, title: { (p: AtlasPolicy) -> String in p.name }, detent: .fit) { (p: AtlasPolicy) in quoteSheet(p) }
            .mbSheet(item: $covering, title: { (p: AtlasPolicy) -> String in p.name }, detent: .fit) { (p: AtlasPolicy) in policySheet(p) }
            .onAppear { start() }
            .onChange(of: store.appRequest) { _, _ in take() }
            .onChange(of: summary?.activeCount) { _, _ in sync() }
            .onChange(of: center.current?.id) { _, id in
                if id == nil, locking { lock() }
            }
    }

    @ViewBuilder private var insureMenu: some View {
        if let s = summary, s.live.count > 1 {
            BrandPayerMenu(prefix: "Insure", choices: s.live, selected: liveID ?? 0, fresh: freshIDs(s)) { (id: Int) in companyID = id }
                .padding(.horizontal, MB.Space.page)
                .padding(.vertical, MB.Space.xs)
        }
    }

    private func payerName(_ s: AtlasSummary) -> String? {
        s.live.first { (p: BrandPayer) -> Bool in p.id == liveID }?.name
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
        } else if let s = summary, !s.live.isEmpty {
            MBScroll {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    shieldCard(s)
                    if s.hasOverview {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: MB.Space.m), GridItem(.flexible(), spacing: MB.Space.m)], spacing: MB.Space.m) {
                            ForEach(s.policies) { (p: AtlasPolicy) in policyCard(p) }
                        }
                    }
                }
                .accessibilityIdentifier("atlas-home")
            }
        } else {
            MBEmptyState(drawing: .emptyPolicies, title: "Start a company to insure it.", actionTitle: "Start a company", action: { store.push(.newCompany) })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-policies")
        }
    }

    private func freshIDs(_ s: AtlasSummary) -> Set<Int> {
        Set(s.live.map { $0.id }.filter { (id: Int) -> Bool in !store.messageItemIDs(.atlas, companyID: id).isEmpty })
    }

    private func shieldCard(_ s: AtlasSummary) -> some View {
        let full = s.count > 0 && shownActive == s.count
        return HStack(spacing: MB.Space.l) {
            ZStack {
                MBRingGauge(value: Double(shownActive) / Double(max(1, s.count)), label: "Insured", tone: full ? .gain : .brass, size: .s96,
                            style: .segments(max(1, s.count)))
                MBIconView(.shield, size: MB.Icon.l, color: accent)
                if seal {
                    MBSeal(text: "Covered", feel: .sealThud, cue: .stamp)
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 1.3)))
                }
            }
            .mbReceiptTarget("atlas-shield")
            .accessibilityIdentifier("atlas-shield")
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                if s.hasOverview {
                    Text(s.count > 0 && s.activeCount == s.count ? "Fully covered" : "\(s.activeCount) of \(s.count) covered").mbText(.screenTitle)
                    if let cur = currency {
                        MBMoney(amount: s.yearlyTotal, currency: cur, role: .rowFigure, kind: .cost)
                    }
                    Text("a year, paid weekly").mbText(.caption, color: MB.inkSoft)
                    if s.activeCount < s.count {
                        Text("Uninsured losses come out of your account").mbText(.caption, color: MB.caution)
                    }
                } else {
                    Text("Insurance opens with your first week").mbText(.body)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func policyCard(_ p: AtlasPolicy) -> some View {
        Button {
            MBHaptics.play(.tick)
            if p.isOn { covering = p } else { quoting = p }
        } label: {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                art(p, size: 44)
                Text(p.name).mbText(.name).lineLimit(2).multilineTextAlignment(.leading)
                HStack(spacing: MB.Space.xs) {
                    if let cur = currency { MBMoney(amount: p.yearly, currency: cur, role: .rowFigure) }
                    Text("/yr").mbText(.caption, color: MB.inkSoft)
                }
                if p.isOn { MBStatusPill(text: "In force", state: .ok) } else { MBStatusPill(text: "Not covered", state: .closed) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(MB.Space.l)
            .mbCard(lift: .flat)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(p.isOn ? "atlas-cancel-\(p.id)" : "atlas-policy-\(p.id)")
    }

    private func art(_ p: AtlasPolicy, size: CGFloat) -> some View {
        MBIconTile(icon: p.icon, accent: app.mbAccent, size: size)
    }

    private func quoteSheet(_ p: AtlasPolicy) -> some View {
        let s = summary
        let company = s.flatMap { payerName($0) } ?? ""
        let insurer = s?.insurerName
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
                fact("Starts", s?.startText ?? "")
                fact("Runs", "Until you switch it off")
                if let cur { fact("Paid weekly", cur.short(p.weekly)) }
                fact("Paid from", company)
            }
            if insurer == nil, let id = liveID {
                Button("Choose an insurer") {
                    quoting = nil
                    store.openCompany(id, section: .operations, part: OpsPart.insurance.rawValue)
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
            Text("In force since " + (s?.startText ?? "")).mbText(.body)
            if let cur { MBMoney(amount: p.yearly, currency: cur, role: .bigFigure, kind: .cost) }
            MBHoldButton(title: "Hold to cancel", doneTitle: "Cancelled", tone: .danger, identifier: "atlas-cancel") {
                cancel(p, month: month)
            }
        }
        .padding(.horizontal, MB.Space.page)
    }

    private func buy(_ p: AtlasPolicy, _ s: AtlasSummary, _ company: String) -> BrandPayResult {
        guard let id = liveID else { return .refused("That policy could not be bought.") }
        let product = p.id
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
        guard let id = liveID else { return }
        let product = p.id
        let r = store.act { $0.toggleInsurancePolicy(companyID: id, product: product) }
        if case .done? = r {
            covering = nil
            store.show("\(p.name) cancelled. You save about \(month) a month.", tone: "n")
        } else {
            store.show("That policy could not be cancelled.", tone: "bad")
        }
    }

    private func start() {
        if let id = liveID { companyID = id }
        shownActive = summary?.activeCount ?? 0
        take()
    }

    private func take() {
        guard let id = store.takeAtlasRequest(), let e = store.engine, let c = e.state.company(id), c.status.isLive else { return }
        companyID = c.id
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
