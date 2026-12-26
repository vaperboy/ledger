import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasApp: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @Environment(\.mbPalette) private var palette

    @State private var opened: AtlasCoverPick?
    @State private var showsClaims = false
    @State private var showsProtection = false
    @State private var showsOthers = false
    @State private var showsCompanies = false
    @State private var pickedFromList = false
    @Environment(\.mbTabActive) private var tabActive
    @State private var choosing: Advisers.Kind?
    @State private var choosingCompany = 0
    @State private var locking = false
    @State private var seal = false
    private let center = MBReceiptCenter.shared
    private let app = PhoneApp.atlas
    private static let pickedKey = "atlas-company"

    static func stepsBackToCompanies(pickedFromList: Bool, companies: Int) -> Bool { pickedFromList && companies > 1 }

    private var stepsToCompanies: Bool {
        Self.stepsBackToCompanies(pickedFromList: pickedFromList, companies: summary?.companies.count ?? 0)
    }

    private func reopenCompanies() {
        pickedFromList = false
        showsCompanies = true
    }

    private var summary: AtlasSummary? {
        store.summary("atlas") { (e: GameEngine) -> AtlasSummary in AtlasSummary.make(e) }
    }

    private var currency: Currency? {
        guard let s = summary else { return nil }
        return MBReceiptMoney.currency(s.currencyCode, store)
    }

    private var picked: Int? { store.dayMemory[Self.pickedKey].flatMap { Int($0) } }

    var body: some View {
        content
            .coachAnchor(.insuranceHome)
            .mbScreen(title: "Atlas", accent: app.mbAccent, showsBack: true, trailing: { headerTools })
            .mbBack(stepsToCompanies ? { reopenCompanies() } : nil)
            .swipeBackEnabled(canStep: { tabActive && stepsToCompanies && !showsCompanies && !showsClaims && opened == nil }, step: { reopenCompanies() })
            .environment(\.mbPhoneHome, nil)
            .navigationDestination(item: $opened) { (p: AtlasCoverPick) in
                MBTaskPage(title: title(p)) { sheet(p) }.mbPhoneStyle(app.look)
            }
            .navigationDestination(isPresented: $showsClaims) {
                MBTaskPage(title: "Claims") { claimsPage }.mbPhoneStyle(app.look)
            }
            .navigationDestination(isPresented: $showsCompanies) {
                MBTaskPage(title: "Company") { companyList }.mbPhoneStyle(app.look)
            }
            .onAppear { start() }
            .onChange(of: store.appRequest) { _, _ in take() }
            .onChange(of: center.current?.id) { _, id in
                if id == nil, locking { lock() }
            }
    }

    private var headerTools: some View {
        HStack(spacing: MB.Space.m) {
            if let s = summary, s.companies.count > 1 { companyPicker(s) }
            Button {
                MBHaptics.play(.tick)
                showsClaims = true
            } label: {
                Text("Claims")
                    .mbText(.name, color: MB.brass)
                    .lineLimit(1)
                    .mbFixedUnlessLarge()
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("atlas-claims-open")
        }
    }

    private func companyPicker(_ s: AtlasSummary) -> some View {
        Button {
            MBHaptics.play(.tick)
            showsCompanies = true
        } label: {
            HStack(spacing: MB.Space.xxs) {
                if let chosen = s.company(picked: picked) {
                    logo(chosen, MB.Space.xxl)
                }
                MBIconView(.chevron, size: MB.Icon.s, color: palette.look.accent)
                    .rotationEffect(.degrees(90))
            }
            .frame(minWidth: MB.Space.touch, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("Company")
        .accessibilityValue(s.company(picked: picked)?.name ?? "")
        .accessibilityIdentifier("atlas-company")
    }

    private func logo(_ c: AtlasCompany, _ size: CGFloat) -> some View {
        LogoTile(logoID: c.logoID, tradeID: c.tradeID, hue: c.hue, mark: c.badge, size: size)
    }

    @ViewBuilder private var companyList: some View {
        if let s = summary {
            let current = s.company(picked: picked)
            VStack(spacing: 0) {
                ForEach(s.companies) { (c: AtlasCompany) in
                    Button {
                        MBHaptics.play(.select)
                        store.dayMemory[Self.pickedKey] = String(c.id)
                        pickedFromList = true
                        showsCompanies = false
                    } label: {
                        MBRow(title: c.name, leading: {
                            logo(c, MB.Space.touch)
                        }, trailing: {
                            if c.id == current?.id { MBIconView(.check, size: MB.Icon.m, color: palette.look.accent) }
                        })
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("atlas-company-\(c.id)")
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if store.engine == nil {
            VStack(spacing: MB.Space.l) {
                MBSkeletonCard(kind: .hero)
                MBSkeletonCard(kind: .half)
            }
            .padding(.horizontal, MB.Space.page)
        } else if let s = summary, !s.isEmpty, let cur = currency {
            MBScroll(lazy: false) { page(s, cur) }
        } else {
            MBEmptyState(drawing: .emptyPolicies, title: "Once you run a company, you insure it here.")
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-policies")
        }
    }

    private func page(_ s: AtlasSummary, _ cur: Currency) -> some View {
        let company = s.company(picked: picked)
        return VStack(alignment: .leading, spacing: MB.Space.xl) {
            headline(s, company, cur)
            ForEach(s.openClaims(of: company?.id)) { (c: InsuranceClaim) in claimButton(c, s, cur) }
            coverList(s, company, cur)
            if let company { protection(company) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("atlas-home")
    }

    private func headline(_ s: AtlasSummary, _ company: AtlasCompany?, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            if let company {
                AtlasTitle(text: AtlasSummary.headline(company.name, covered: company.covered.count, of: company.policies.count), size: AtlasMetrics.headline)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                Text(AtlasSummary.priceLine(weekly: cur.amount(company.weekly), covered: company.covered.count))
                    .mbText(.body, color: MB.inkSoft)
            } else {
                AtlasTitle(text: s.buildings.isEmpty ? "You have no company to cover" : "Your buildings are insured", size: AtlasMetrics.headline)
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

    private func claimButton(_ c: InsuranceClaim, _ s: AtlasSummary, _ cur: Currency) -> some View {
        Button {
            MBHaptics.play(.tick)
            showsClaims = true
        } label: {
            AtlasClaimCard(claim: c, today: s.today, currency: cur)
        }
        .buttonStyle(MBPressStyle())
        .accessibilityIdentifier("atlas-cover-claim-\(c.id)")
    }

    @ViewBuilder private func coverList(_ s: AtlasSummary, _ company: AtlasCompany?, _ cur: Currency) -> some View {
        if company != nil || !s.buildings.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                AtlasTitle(text: "Your cover", size: AtlasMetrics.heading)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    if let company {
                        ForEach(company.covered) { (p: InsurancePolicyRow) in coveredRow(p, company.id, s.today, cur) }
                        ForEach(company.uncovered) { (p: InsurancePolicyRow) in uncoveredRow(p, company.id) }
                    }
                    ForEach(s.buildings) { (b: BuildingCoverRow) in
                        AtlasRow(icon: .home, filled: true, title: b.name, detail: "Up to \(cur.amount(b.insuredAmount))",
                                 trailing: cur.amount(b.weeklyPremium), trailingNote: nil)
                    }
                    if let company, !company.others.isEmpty { moreCovers(company) }
                }
            }
        }
    }

    private func moreCovers(_ company: AtlasCompany) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MBHairline()
            Button {
                MBHaptics.play(.tick)
                withAnimation(reduceMotion ? nil : MBMotion.enter) { showsOthers.toggle() }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("More covers").mbText(.cardTitle, color: MB.brass)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: MB.Icon.s, color: palette.look.accent)
                        .rotationEffect(.degrees(showsOthers ? 90 : 0))
                }
                .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
                .padding(.vertical, MB.Space.s)
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("atlas-more-covers")
            if showsOthers {
                ForEach(company.others) { (o: OtherCoverRow) in
                    AtlasRow(icon: AtlasRow.icon(o.id), filled: false, title: o.name, detail: o.blurb + " " + o.reason,
                             trailing: "", trailingNote: nil)
                        .accessibilityIdentifier("atlas-other-" + o.id)
                }
            }
        }
    }

    private func coveredRow(_ p: InsurancePolicyRow, _ companyID: Int, _ today: Int, _ cur: Currency) -> some View {
        var words = "Up to \(cur.amount(p.insuredAmount))"
        if let day = p.renewalDay { words += ", " + AtlasSummary.renewalText(today: today, day: day) }
        return row(p, companyID, filled: true, detail: words, trailing: cur.amount(p.weeklyPremium), identifier: "atlas-cancel-\(p.id)")
    }

    private func uncoveredRow(_ p: InsurancePolicyRow, _ companyID: Int) -> some View {
        row(p, companyID, filled: false, detail: AtlasSummary.uncoveredText(p, currency), trailing: "Add", identifier: "atlas-policy-\(p.id)")
    }

    private func row(_ p: InsurancePolicyRow, _ companyID: Int, filled: Bool, detail: String, trailing: String, identifier: String) -> some View {
        Button {
            MBHaptics.play(.tick)
            opened = AtlasCoverPick(companyID: companyID, product: p.id)
        } label: {
            AtlasRow(icon: AtlasRow.icon(p.id), filled: filled, title: p.name, detail: detail, trailing: trailing, trailingNote: nil)
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier(identifier)
    }

    private func protection(_ company: AtlasCompany) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Button {
                MBHaptics.play(.tick)
                withAnimation(reduceMotion ? nil : MBMotion.enter) { showsProtection.toggle() }
            } label: {
                Text(showsProtection ? "Hide who protects you" : "Choose who protects you")
                    .mbText(.bodyStrong, color: MB.brass)
                    .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("atlas-protection-toggle")
            if showsProtection {
                AtlasProtection(companyID: company.id, choosing: $choosing, choosingCompany: $choosingCompany)
            }
        }
    }

    @ViewBuilder private var claimsPage: some View {
        if let s = summary, let cur = currency { AtlasClaimsPage(summary: s, currency: cur) }
    }

    private func policy(_ p: AtlasCoverPick) -> InsurancePolicyRow? {
        summary?.companies.first { $0.id == p.companyID }?.policies.first { $0.id == p.product }
    }

    private func title(_ p: AtlasCoverPick) -> String { policy(p)?.name ?? "" }

    private func sheet(_ p: AtlasCoverPick) -> some View {
        AtlasCoverSheet(pick: p,
                        buy: { (level: CoverLevel) -> BrandPayResult in buy(p, level) },
                        change: { (level: CoverLevel) in change(p, level) },
                        cancel: { cancel(p) },
                        fitAlarms: { fitAlarms(p.companyID) })
    }

    private func buy(_ p: AtlasCoverPick, _ level: CoverLevel) -> BrandPayResult {
        let id = p.companyID
        let product = p.product
        let name = title(p)
        guard let s = summary else { return .refused("That cover could not be bought.") }
        locking = true
        let outcome: InsuranceOutcome? = store.act { $0.buyInsurance(companyID: id, product: product, level: level, receiptCompanyID: id) }
        guard let outcome, outcome.result == .done else {
            locking = false
            if outcome?.result == .blocked { return .refused("Settle the open matter first.") }
            return .refused("That cover could not be bought.")
        }
        opened = nil
        let weekly = outcome.yearlyCost / 52
        return .paid(MBReceiptSummary(id: outcome.number + s.dateText, app: .atlas, brand: "Atlas Insurance",
                                      lines: [MBReceiptLine(id: product, name: name + " cover, first week", amount: weekly)],
                                      total: weekly, totalCaption: "Paid now, then every week", currencyCode: s.currencyCode,
                                      dateText: s.dateText, reference: outcome.number, targetID: "atlas-shield"))
    }

    private func change(_ p: AtlasCoverPick, _ level: CoverLevel) {
        guard let kind = CoverKind(rawValue: p.product) else { return }
        let r = store.act { $0.setCover(companyID: p.companyID, kind: kind, level: level) }
        if r == .done {
            opened = nil
            store.show("Cover changed.", tone: "good")
        } else {
            store.show(r == .blocked ? "Settle the open matter first." : "That cover could not be changed.", tone: "warn")
        }
    }

    private func cancel(_ p: AtlasCoverPick) {
        guard let kind = CoverKind(rawValue: p.product) else { return }
        let name = title(p)
        if store.act({ $0.cancelCover(companyID: p.companyID, kind: kind) }) == .removed {
            opened = nil
            store.show("\(name) cancelled.", tone: "n")
        } else {
            store.show("That cover could not be cancelled.", tone: "bad")
        }
    }

    private func fitAlarms(_ companyID: Int) {
        if store.act({ $0.fitAlarms(companyID: companyID) }) == .done {
            store.show("Alarms and locks fitted.", tone: "good")
        } else {
            store.show("There is not enough money to fit them.", tone: "warn")
        }
    }

    private func start() {
        if summary?.companies.contains(where: { $0.covered.contains { $0.renewalDay == nil } }) == true { store.act { $0.settlePolicyDates() } }
        take()
    }

    private func take() {
        if let id = store.takeAtlasRequest(), id != 0 { store.dayMemory[Self.pickedKey] = String(id) }
    }

    private func lock() {
        locking = false
        guard let s = summary, let company = s.company(picked: picked) else { return }
        guard !company.policies.isEmpty, company.uncovered.isEmpty else {
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            return
        }
        withAnimation(MBMotion.reward) { seal = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6 * TestHooks.shared.slow) {
            withAnimation(MBMotion.exit) { seal = false }
        }
    }
}
