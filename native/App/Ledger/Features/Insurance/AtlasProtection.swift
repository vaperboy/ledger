import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct AtlasProtection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @Binding var choosing: Advisers.Kind?
    @Binding var choosingCompany: Int
    var showsName = false
    @State private var pending: PendingAction?

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID), let o = e.coverageOverview(companyID: companyID) {
            let cur = e.currency(for: co)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if showsName { Text(co.name).mbText(.overline, color: MB.inkSoft) }
                providers(o, .insurer, "Insurer", cur, empty: "No insurer yet. Atlas signs one when you buy a cover.")
                providers(o, .law, "Law firm", cur, empty: "No law firm on retainer. Legal matters are handled at full cost.")
                AtlasCyberCard(engine: e, company: co)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("atlas-protection")
            .mbConfirm($pending)
            .navigationDestination(isPresented: sheetOpen) {
                MBTaskPage(title: choosing == .law ? "Law firm" : "Insurer") {
                    if let kind = choosing { providerChoices(e, o, kind, cur) }
                }
                .mbPhoneStyle(PhoneApp.atlas.look)
            }
            .task { if needsAdvisers { store.act { $0.prepareAdvisers(companyID: companyID) } } }
        }
    }

    private var sheetOpen: Binding<Bool> {
        Binding(get: { choosing != nil && choosingCompany == companyID }, set: { if !$0 { choosing = nil } })
    }

    private var needsAdvisers: Bool {
        guard let e = store.engine else { return false }
        return e.adviserChoices(companyID: companyID, kind: .insurer).isEmpty && e.adviserChoices(companyID: companyID, kind: .law).isEmpty
    }

    @ViewBuilder private func providers(_ o: CoverageOverview, _ kind: Advisers.Kind, _ title: String, _ cur: Currency, empty: String) -> some View {
        let current: AdviserOption? = currentAdviser(kind, o)
        MBCardSection(title) {
            VStack(alignment: .leading, spacing: 0) {
                MBRow(title: current?.name ?? "None yet", subtitle: current.map { detail($0, cur) } ?? empty) {
                    Button(current == nil ? "Hire" : "Change") { choosingCompany = companyID; choosing = kind }
                        .buttonStyle(MBSecondaryButtonStyle(size: .compact))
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
                            .buttonStyle(MBSecondaryButtonStyle(size: .compact))
                    }
                }
            }
        }
    }

    private func currentAdviser(_ kind: Advisers.Kind, _ o: CoverageOverview) -> AdviserOption? {
        switch kind {
        case .insurer: return o.insurer
        default: return o.lawFirm
        }
    }

    private func detail(_ a: AdviserOption, _ cur: Currency) -> String {
        var parts = [String(format: "Rated %.1f", a.rating)]
        if let r = a.reviews { parts[0] += " from \(Figures.counted(r, "review", "reviews"))" }
        if a.kind == .insurer {
            if let f = a.premiumFactor { parts.append(f < 0.98 ? "Cheaper than most" : f > 1.02 ? "Dearer than most" : "Standard prices") }
            if let p = a.payoutReliability { parts.append(p >= 0.97 ? "Pays claims reliably" : p >= 0.9 ? "Usually pays claims" : "Slow to pay claims") }
        } else {
            parts.append("\(cur.compact(a.monthlyFee)) a month")
            if let e = a.errorRate { parts.append(e < 0.03 ? "Rarely makes mistakes" : e < 0.08 ? "Sometimes makes mistakes" : "Often makes mistakes") }
        }
        if a.ownFirmID != nil { parts.append("Your own firm") }
        return parts.joined(separator: " \u{00B7} ")
    }

    private func hire(_ a: AdviserOption, _ current: AdviserOption?, _ cur: Currency) {
        let id = companyID
        let cost = a.kind == .insurer ? "Premiums change with the insurer's price factor." : "\(cur.compact(a.monthlyFee)) a month from your account."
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
        pending = PendingAction(title: "Drop \(current.name)?", message: "The \(title.lowercased()) leaves.\(tail)", button: "Drop", tone: .danger, icon: "person.badge.minus") {
            if store.act({ $0.chooseAdviser(companyID: id, kind: kind, providerID: 0) }) == .removed { store.show("\(current.name) dropped.", tone: "n") }
            else { store.show("Could not drop it.", tone: "warn") }
        }
    }
}
