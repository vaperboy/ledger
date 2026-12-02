import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct CompanyCoverageScreen: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var pending: PendingAction?
    @State private var choosing: Advisers.Kind?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let o = e.coverageOverview(companyID: companyID) {
            let cur = e.currency(for: co)
            ScrollView {
                VStack(alignment: .leading, spacing: MB.Space.l) {
                    shield(e, co, o)
                    policies(co, o, cur)
                    CompanySecurityCard(engine: e, company: co)
                    providers(o, .insurer, "Insurer", cur, empty: "No insurer yet. Policies cannot be switched on without one.")
                    providers(o, .law, "Law firm", cur, empty: "No law firm on retainer. Legal matters are handled at full cost.")
                }
                .padding(.horizontal, MB.Space.l).padding(.top, MB.Space.s).padding(.bottom, MB.Space.page)
                .frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .ledgerBackground()
            .mbScreen(title: "Protection", subtitle: co.name)
            .mbConfirm($pending)
            .mbSheet(isPresented: sheetOpen, title: choosing == .law ? "Law firm" : "Insurer") {
                if let kind = choosing { providerChoices(e, o, kind, cur) }
            }
            .task { if needsAdvisers { store.act { $0.prepareAdvisers(companyID: companyID) } } }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .ledgerBackground()
        }
    }

    private var sheetOpen: Binding<Bool> {
        Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } })
    }

    private var needsAdvisers: Bool {
        guard let e = store.engine else { return false }
        return e.adviserChoices(companyID: companyID, kind: .insurer).isEmpty && e.adviserChoices(companyID: companyID, kind: .law).isEmpty
    }

    @ViewBuilder private func shield(_ e: GameEngine, _ co: Company, _ o: CoverageOverview) -> some View {
        let total = o.policies.count + 2
        let filled = o.activeCount + (o.lawFirm == nil ? 0 : 1) + (e.cyberInfo(co).status.level > 0 ? 1 : 0)
        HStack(spacing: MB.Space.l) {
            MBRingGauge(value: Double(filled) / Double(total), label: "Covered", tone: .brass, size: .s96, style: .segments(total), centre: "\(filled) of \(total)")
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Covered").mbText(.cardTitle)
                Text("Each policy, the law firm and cyber protection add a segment.").mbText(.caption, color: MB.inkFaint)
            }
        }
        .onChange(of: filled) { old, new in
            if new > old { MBHaptics.play(.stamp) }
        }
    }

    @ViewBuilder private func policies(_ co: Company, _ o: CoverageOverview, _ cur: Currency) -> some View {
        PageGroup(title: "Policies", trailing: { EmptyView() }) {
            VStack(alignment: .leading, spacing: 0) {
                if o.insurer == nil {
                    Text("Choose an insurer below first. Without one a policy cannot be switched on.").mbText(.caption, color: MB.caution).padding(.bottom, MB.Space.xs)
                }
                ForEach(o.policies, id: \.id) { p in
                    MBRow(title: p.name, subtitle: p.blurb.tidyMoney) {
                        HStack(spacing: MB.Space.m) {
                            Text(cur.tidyShort(p.weeklyPremium * 52 / 12)).mbText(.rowFigure, color: p.isOn ? MB.ink : MB.inkFaint)
                            MBSwitch(isOn: policyBinding(p, co, cur, hasInsurer: o.insurer != nil), label: p.name)
                        }
                    }
                }
                Text("Deductible about \(cur.tidyShort(cur.scaledPrice(10000))) a claim; uninsured losses come out of your account.")
                    .mbText(.micro, color: MB.inkFaint).padding(.top, MB.Space.xs)
            }
        }
    }

    private func policyBinding(_ p: InsurancePolicyRow, _ co: Company, _ cur: Currency, hasInsurer: Bool) -> Binding<Bool> {
        Binding(get: { p.isOn }, set: { _ in toggle(p, co, cur, hasInsurer: hasInsurer) })
    }

    private func toggle(_ p: InsurancePolicyRow, _ co: Company, _ cur: Currency, hasInsurer: Bool) {
        let id = companyID
        let name = p.name
        let turningOn = !p.isOn
        let run: () -> Void = {
            switch store.act({ $0.toggleInsurancePolicy(companyID: id, product: p.id) }) {
            case .done?: AccessibilityNotification.Announcement("\(name) \(turningOn ? "on" : "off")").post()
            case .needInsurer?: MBHaptics.play(.refuse); store.show("Choose an insurer first.", tone: "warn")
            default: MBHaptics.play(.refuse); store.show("That policy could not be changed.", tone: "warn")
            }
        }
        if p.isOn {
            pending = PendingAction(title: "Switch off \(name)?", message: "You save about \(cur.tidyShort(p.weeklyPremium * 52 / 12)) a month, but losses of this kind are no longer covered and come out of your account.", button: "Switch off", tone: .warning, icon: "shield.slash", run: run)
        } else if !hasInsurer {
            MBHaptics.play(.refuse); store.show("Choose an insurer first.", tone: "warn")
        } else {
            pending = PendingAction(title: "Switch on \(name)?", message: "\(p.blurb) Costs about \(cur.tidyShort(p.weeklyPremium * 52 / 12)) a month from your account, starting this week, until you switch it off.", button: "Switch on", amount: p.weeklyPremium * 52 / 12, currency: cur, tone: .info, icon: "shield", run: run)
        }
    }

    @ViewBuilder private func providers(_ o: CoverageOverview, _ kind: Advisers.Kind, _ title: String, _ cur: Currency, empty: String) -> some View {
        let current: AdviserOption? = currentAdviser(kind, o)
        PageGroup(title: title, trailing: { EmptyView() }) {
            VStack(alignment: .leading, spacing: 0) {
                MBRow(title: current?.name ?? "None yet", subtitle: current.map { detail($0, cur) } ?? empty) {
                    Button(current == nil ? "Hire" : "Change") { choosing = kind }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                }
                if let current {
                    Button("Drop \(title.lowercased())") { drop(kind, title, current, cur) }
                        .buttonStyle(MBQuietButtonStyle(role: .destructive)).padding(.top, MB.Space.s)
                }
            }
        }
    }

    @ViewBuilder private func providerChoices(_ e: GameEngine, _ o: CoverageOverview, _ kind: Advisers.Kind, _ cur: Currency) -> some View {
        let current: AdviserOption? = currentAdviser(kind, o)
        let choices = e.adviserChoices(companyID: companyID, kind: kind)
        VStack(alignment: .leading, spacing: 0) {
            if choices.isEmpty {
                Text("No \(kind == .insurer ? "insurer" : "law firm") is on offer in this country right now.").mbText(.caption, color: MB.inkFaint)
            }
            ForEach(choices, id: \.id) { a in
                MBRow(title: a.name, subtitle: detail(a, cur)) {
                    if a.isCurrent {
                        Text("Yours").mbText(.caption, color: MB.gain)
                    } else {
                        Button(current == nil ? "Hire" : "Switch") { hire(a, current, cur) }
                            .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
            }
        }
        .padding(MB.Space.l)
    }

    private func currentAdviser(_ kind: Advisers.Kind, _ o: CoverageOverview) -> AdviserOption? {
        switch kind {
        case .insurer: return o.insurer
        default: return o.lawFirm
        }
    }

    private func detail(_ a: AdviserOption, _ cur: Currency) -> String {
        var parts = [String(format: "rated %.1f", a.rating)]
        if let r = a.reviews { parts.append("\(r) reviews") }
        if a.kind == .insurer {
            if let f = a.premiumFactor { parts.append(f < 1 ? "premiums \(Int(saturating: ((1 - f) * 100).rounded()))% under standard" : f > 1 ? "premiums \(Int(saturating: ((f - 1) * 100).rounded()))% over standard" : "standard premiums") }
            if let p = a.payoutReliability { parts.append("pays claims in full \(Int(saturating: (p * 100).rounded()))% of the time") }
        } else {
            parts.append("\(cur.tidyShort(a.monthlyFee)) a month")
            if let e = a.errorRate { parts.append("books wrong \(Int(saturating: (e * 100).rounded()))% of the time") }
        }
        if a.ownFirmID != nil { parts.append("your own firm") }
        return parts.joined(separator: " · ")
    }

    private func hire(_ a: AdviserOption, _ current: AdviserOption?, _ cur: Currency) {
        let id = companyID
        let cost = a.kind == .insurer ? "Premiums change with the insurer's price factor." : "\(cur.tidyShort(a.monthlyFee)) a month from your account."
        let verb = current == nil ? "Hire" : "Switch to"
        choosing = nil
        pending = PendingAction(title: "\(verb) \(a.name)?", message: cost + (current != nil ? " \(current!.name) is dropped." : "") + (a.ownFirmID != nil ? " Your fees go to your own firm." : ""), button: current == nil ? "Hire" : "Switch", amount: a.kind == .insurer ? 0 : a.monthlyFee, currency: cur, tone: .info, icon: "person.badge.plus") {
            let r = store.act { (e: inout GameEngine) -> Advisers.Result in
                if let firm = a.ownFirmID { return e.chooseOwnAdviser(companyID: id, kind: a.kind, firmID: firm) }
                return e.chooseAdviser(companyID: id, kind: a.kind, providerID: a.id)
            }
            if r == .done { MBHaptics.play(.outcomeGood); store.show("\(a.name) hired.", tone: "good") }
            else { MBHaptics.play(.refuse); store.show("That provider is no longer available.", tone: "warn") }
        }
    }

    private func drop(_ kind: Advisers.Kind, _ title: String, _ current: AdviserOption, _ cur: Currency) {
        let id = companyID
        let tail = kind == .insurer ? " Policies stay switched on but are no longer backed by a named insurer: claims are paid less reliably (93%) and at standard premiums." : " You save the monthly fee, and legal matters cost more."
        pending = PendingAction(title: "Drop \(current.name)?", message: "The \(title.lowercased()) leaves.\(tail)", button: "Hold to drop", tone: .danger, icon: "person.badge.minus") {
            if store.act({ $0.chooseAdviser(companyID: id, kind: kind, providerID: 0) }) == .removed { store.show("\(current.name) dropped.", tone: "n") }
            else { store.show("Could not drop it.", tone: "warn") }
        }
    }
}
