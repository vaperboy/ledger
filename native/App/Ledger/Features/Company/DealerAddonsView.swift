import SwiftUI
import GameCore
import Businesses
import Countries
import Simulation

struct DealerAddonsSummary {
    static let factors: [Double] = [0.5, 1, 2]
    static let factorNames: [String] = ["Cheaper", "Typical", "Dearer"]

    var currency: Currency
    var previews: [[DealerAddonOffer]]
    var setups: [DealerAddon: DealerSetupStatus]
    var settings: DealerAddonSettings
    var totals: DealerAddonTotals
    var reserve: Double
    var target: Double

    var covered: Double { target > 0 ? min(1, max(0, reserve / target)) : 1 }

    static func make(_ e: GameEngine, _ co: Company) -> DealerAddonsSummary {
        var setups: [DealerAddon: DealerSetupStatus] = [:]
        for a in DealerAddon.allCases {
            if let s = e.dealerAddonSetup(companyID: co.id, addon: a) { setups[a] = s }
        }
        return DealerAddonsSummary(
            currency: e.currency(for: co),
            previews: factors.map { (f: Double) -> [DealerAddonOffer] in e.dealerAddonPreview(companyID: co.id, priceFactor: f) },
            setups: setups,
            settings: e.dealerAddonSettings(companyID: co.id) ?? DealerAddonSettings(),
            totals: e.dealerAddonTotals(companyID: co.id) ?? DealerAddonTotals(),
            reserve: e.dealerWarrantyReserve(companyID: co.id),
            target: e.dealerWarrantyTarget(companyID: co.id))
    }

    func isOn(_ a: DealerAddon) -> Bool {
        switch a {
        case .warranty: return settings.warrantyOn
        case .loan: return settings.loanOn
        case .insurance: return settings.insuranceOn
        }
    }

    func rowTitle(_ a: DealerAddon) -> String {
        guard a == .warranty, setups[a]?.phase == .approved, settings.includedMonths > 0 else { return a.title }
        return a.title + ", " + Figures.counted(settings.includedMonths, "month", "months")
    }

    func rowSubtitle(_ a: DealerAddon, _ offer: DealerAddonOffer?) -> String {
        guard let setup = setups[a] else { return "" }
        switch setup.phase {
        case .approved:
            if !isOn(a) { return "Off: not offered" }
            if a == .warranty && settings.includedMonths > 0 { return "With every car" }
            return "\(Int(saturating: ((offer?.takeRate ?? 0) * 10).rounded())) in 10 buyers"
        case .inReview(let weeks): return weeks == 0 ? "In review, answer this week" : "In review, " + Figures.counted(weeks, "week", "weeks")
        case .rejected: return "Declined"
        case .notStarted: return "Needs approval, " + Figures.counted(setup.reviewWeeks, "week", "weeks")
        }
    }

    func facts(priceStep: Int) -> [MBFigureItem] {
        let extra: Double = previews.indices.contains(priceStep) ? previews[priceStep].filter { $0.active }.reduce(0) { $0 + $1.expectedNet } : 0
        return [
            MBFigureItem(label: "more a car", value: usedCarMoney(extra, currency), tint: extra < 0 ? MB.loss : MB.ink),
            MBFigureItem(label: totals.claimCount == 1 ? "claim" : "claims", value: "\(totals.claimCount)"),
            MBFigureItem(label: "paid out", value: usedCarMoney(totals.claimsPaid, currency)),
        ]
    }
}

struct DealerAddonsView: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var priceStep = 1
    @State private var pending: PendingAction?
    @State private var open: DealerAddon?

    var body: some View {
        let s: DealerAddonsSummary = store.memo("dealeraddons-\(company.id)") { (e: GameEngine) -> DealerAddonsSummary in DealerAddonsSummary.make(e, company) }
            ?? DealerAddonsSummary.make(engine, company)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            PagePicture(art: .painting("moment.contract"))
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Earn after the sale").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                Text("Extras add to every car you sell. Claims are paid from what you set aside.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            MBSegmented(selection: $priceStep, items: Array(0..<DealerAddonsSummary.factors.count),
                        title: { (i: Int) -> String in DealerAddonsSummary.factorNames[i] }, style: .tabs, label: "Car price")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(DealerAddon.allCases) { (a: DealerAddon) in
                    MBHairline()
                    addonBlock(a, s)
                }
                MBHairline()
                MBMeterRow(title: "Set aside for claims", value: usedCarMoney(s.reserve, s.currency),
                           detail: usedCarMoney(s.target, s.currency) + " still expected", note: s.covered >= 0.995 ? "Covered" : "Short",
                           fraction: s.covered, tint: s.covered >= 0.995 ? MB.gain : MB.caution)
            }
            FactBox(items: s.facts(priceStep: priceStep))
            recordsBlock(s)
        }
        .mbConfirm($pending)
    }

    private func addonBlock(_ a: DealerAddon, _ s: DealerAddonsSummary) -> some View {
        let setup: DealerSetupStatus? = s.setups[a]
        let offer: DealerAddonOffer? = s.previews[priceStep].first { $0.addon == a }
        let approved: Bool = setup?.phase == .approved
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack(spacing: MB.Space.m) {
                Button { MBHaptics.play(.tick); withAnimation(MBMotion.enter) { open = open == a ? nil : a } } label: {
                    MBRow(title: s.rowTitle(a), subtitle: s.rowSubtitle(a, offer), leading: {
                        MBIconView(approved ? (s.isOn(a) ? .check : .minus) : .lock, size: MB.Icon.l, color: MB.inkSoft)
                    })
                }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier("addon-\(a.rawValue)")
                .accessibilityValue(open == a ? "Shown" : "Hidden")
                addonTrailing(a, setup, offer, s)
            }
            if open == a, let setup {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    Text(blurb(a)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    statusPill(setup)
                    switch setup.phase {
                    case .approved: controls(a, offer, s)
                    case .inReview(let weeks): reviewLines(setup, weeks)
                    case .rejected(let why):
                        Text(why).mbText(.caption, color: MB.loss).fixedSize(horizontal: false, vertical: true)
                        requirementLines(setup, s.currency)
                    case .notStarted: requirementLines(setup, s.currency)
                    }
                }
                .padding(.bottom, MB.Space.m)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func addonTrailing(_ a: DealerAddon, _ setup: DealerSetupStatus?, _ offer: DealerAddonOffer?, _ s: DealerAddonsSummary) -> some View {
        if let setup {
            switch setup.phase {
            case .approved:
                if s.isOn(a), let offer { MBMoney(amount: offer.expectedNet, currency: s.currency, role: .rowFigure, kind: .change) }
            case .inReview: MBStatusPill(text: "In review", state: .live)
            case .notStarted, .rejected:
                Button("Apply") { ask(a, setup, s.currency) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .small))
                    .mbFixedUnlessLarge()
                    .disabled(!setup.canStart)
                    .accessibilityIdentifier("addon-apply-\(a.rawValue)")
            }
        }
    }

    @ViewBuilder private func statusPill(_ s: DealerSetupStatus?) -> some View {
        switch s?.phase {
        case .approved?: MBStatusPill(text: "Approved", state: .ok)
        case .inReview?: MBStatusPill(text: "In review", state: .live)
        case .rejected?: MBStatusPill(text: "Declined", state: .bad)
        default: EmptyView()
        }
    }

    private func blurb(_ a: DealerAddon) -> String {
        switch a {
        case .warranty: return "Repairs after the sale are paid by you. Each warranty sets aside a reserve for the claims it is expected to bring; unused reserve is released when it ends."
        case .loan: return "A bank partner finances your customers. The loan is the bank's, not yours. The bank pays you a commission on each financed sale; a declined application can lose the sale."
        case .insurance: return "Customers take their first year of insurance with the car, cheaper than buying it separately. You earn a one-time commission on that first premium."
        }
    }

    private func requirementLines(_ s: DealerSetupStatus, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(s.requirements) { (r: DealerSetupRequirement) in
                MBRow(title: r.title + (r.isLicence ? " (licence)" : ""), subtitle: r.detail) {
                    VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                        Text(cur.compact(r.cost)).mbText(.rowFigure)
                        Text("\(r.reviewWeeks) \(r.reviewWeeks == 1 ? "week" : "weeks")").mbText(.caption, color: MB.inkFaint)
                    }
                }
            }
            ForEach(Array(s.conditions.enumerated()), id: \.offset) { (_: Int, c: DealerSetupCondition) in
                MBRow(title: c.text, leading: { Circle().fill(c.met ? MB.gain : MB.inkFaint).frame(width: 10, height: 10) })
            }
            Text("Fees " + cur.compact(s.totalCost) + ". Review takes \(s.reviewWeeks) weeks. Fees are not refunded if it fails.").mbText(.caption, color: MB.inkFaint)
                .padding(.vertical, MB.Space.s)
        }
    }

    private func reviewLines(_ s: DealerSetupStatus, _ weeks: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(s.requirements) { (r: DealerSetupRequirement) in
                MBRow(title: r.title) { Text("Paid").mbText(.caption, color: MB.inkFaint) }
            }
            HStack(spacing: MB.Space.m) {
                MBRingGauge(value: Double(weeks) / Double(max(s.reviewWeeks, 1)), label: "Review", tone: .brass, size: .s28, style: .thinning)
                Text(weeks == 0 ? "The answer comes this week." : "The answer comes in \(weeks) \(weeks == 1 ? "week" : "weeks").").mbText(.caption, color: MB.brass)
            }
            .padding(.top, MB.Space.s)
        }
    }

    private func ask(_ a: DealerAddon, _ s: DealerSetupStatus, _ cur: Currency) {
        let message: String = "Paying now starts the review of the contracts and registrations. It takes \(s.reviewWeeks) weeks. If it fails the fees are lost and you can apply again."
        let id: Int = company.id
        pending = PendingAction(title: "Apply for \(a.title)?", message: message, button: "Pay and apply", alwaysAsk: true, amount: s.totalCost, currency: cur, tone: .investment, icon: "doc.text") {
            let r: SettingResult? = store.act { $0.startDealerAddonSetup(companyID: id, addon: a) }
            store.settle(r, "Application sent. The review has started.")
        }
    }

    private func controls(_ a: DealerAddon, _ offer: DealerAddonOffer?, _ s: DealerAddonsSummary) -> some View {
        let set: DealerAddonSettings = s.settings
        let on: Bool = a == .warranty ? set.warrantyOn : (a == .loan ? set.loanOn : set.insuranceOn)
        let id: Int = company.id
        let toggle = Binding<Bool>(get: { on }, set: { (v: Bool) in
            let r = store.act { $0.setDealerAddonEnabled(companyID: id, addon: a, on: v) }
            report(r)
        })
        return VStack(alignment: .leading, spacing: 0) {
            MBRow(title: on ? "On: offered with every sale" : "Off: not offered") { MBSwitch(isOn: toggle, label: a.title) }
            switch a {
            case .warranty: warrantyControls(set)
            case .loan: commissionStepper("Your commission on the financed amount", set.loanCommission, a)
            case .insurance: commissionStepper("Your commission on the first-year premium", set.insuranceCommission, a)
            }
            if let o = offer { offerLines(o, s.currency) }
        }
    }

    private func warrantyControls(_ set: DealerAddonSettings) -> some View {
        let included = Binding<Double>(get: { Double(set.includedMonths) }, set: { (v: Double) in change(included: Int(v)) })
        let extra = Binding<Double>(get: { Double(set.extraMonths) }, set: { (v: Double) in change(extra: Int(v)) })
        let rate = Binding<Double>(get: { (set.extraRate * 100).rounded() }, set: { (v: Double) in change(rate: v / 100) })
        return VStack(alignment: .leading, spacing: 0) {
            MBRow(title: "Included with every car", subtitle: "\(set.includedMonths) months") { MBStepper(value: included, range: 0...60, label: "Included months") }
            MBRow(title: "Extension offered", subtitle: "\(set.extraMonths) months") { MBStepper(value: extra, range: 0...60, label: "Extension months") }
            MBRow(title: "Extension price a year", subtitle: percent(set.extraRate) + " of the car price") { MBStepper(value: rate, range: 0...30, label: "Extension rate") }
        }
    }

    private func commissionStepper(_ label: String, _ value: Double, _ a: DealerAddon) -> some View {
        let binding = Binding<Double>(get: { (value * 100).rounded() }, set: { (v: Double) in commission(a, v / 100) })
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBRow(title: label, subtitle: percent(value)) { MBStepper(value: binding, range: 0...40, label: label) }
            Text(a == .loan ? "A higher commission means a dearer loan and fewer customers choosing it. The bank's schedule allows 1 to 3%."
                             : "What you take is what the customer does not save. The insurer's schedule allows 10 to 20%.")
                .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func offerLines(_ o: DealerAddonOffer, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(o.detail).mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            MBRow(title: "A sale of this kind brings") { MBMoney(amount: o.expectedNet, currency: cur, role: .rowFigure, kind: .change) }
            if o.lostSaleChance > 0 {
                Text("About \(percent(o.lostSaleChance)) of sales are lost when the bank declines the customer.").mbText(.caption, color: MB.loss)
            }
        }
    }

    private func report(_ r: SettingResult?) {
        if case .refused(let why)? = r {
            MBHaptics.play(.refuse)
            store.show(why, tone: "warn")
        }
    }

    private func change(included: Int? = nil, extra: Int? = nil, rate: Double? = nil) {
        let id: Int = company.id
        let r = store.act { $0.setDealerWarranty(companyID: id, includedMonths: included, extraMonths: extra, extraRate: rate) }
        report(r)
    }

    private func commission(_ a: DealerAddon, _ v: Double) {
        let id: Int = company.id
        let r = store.act { $0.setDealerCommission(companyID: id, addon: a, rate: v) }
        report(r)
    }

    private func recordsBlock(_ s: DealerAddonsSummary) -> some View {
        let t: DealerAddonTotals = s.totals
        let cur: Currency = s.currency
        return VStack(alignment: .leading, spacing: 0) {
            Text("So far").mbText(.cardTitle).padding(.bottom, MB.Space.xs)
            MBRow(title: "Claims paid", subtitle: t.claimCount.countText("claim")) { MBMoney(amount: t.claimsPaid, currency: cur) }
            MBRow(title: "Extensions sold", subtitle: t.extendedSold.countText("sale")) { MBMoney(amount: t.warrantyRevenue, currency: cur) }
            MBRow(title: "Loan commission", subtitle: t.financedSales.countText("loan")) { MBMoney(amount: t.financeCommission, currency: cur) }
            MBRow(title: "Insurance commission", subtitle: t.policies.countText("policy", plural: "policies")) { MBMoney(amount: t.insuranceCommission, currency: cur) }
            MBRow(title: "Loans declined") { Text("\(t.financeDeclined)").mbText(.rowFigure, color: t.financeDeclined > 0 ? MB.loss : MB.ink) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func percent(_ v: Double) -> String { Figures.percent(v, decimals: 1) }
}

struct DealerAddonsPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int

    var body: some View {
        let e: GameEngine? = store.engine
        let co: Company? = e?.state.company(companyID)
        Group {
            if let e, let co, DealerAddons.supports(co) {
                ScrollView {
                    DealerAddonsView(engine: e, company: co)
                        .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.s).padding(.bottom, MB.Space.page)
                        .frame(maxWidth: 760).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                Text("This company has no sale add-ons.").mbText(.body, color: MB.inkSoft).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .mbScreen(title: "Sale extras", subtitle: co?.name ?? "")
        .modifier(CompanyColours(companyID: companyID))
    }
}
