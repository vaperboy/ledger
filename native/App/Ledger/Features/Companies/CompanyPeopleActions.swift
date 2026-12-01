import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

private struct PurposeHeader: View {
    var glyph: String
    var title: String
    var note: String = ""
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            LedgerGlyph(glyph: glyph, size: Theme.Icon.medium, tint: tint)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(title).textStyle(.headline)
                if !note.isEmpty { Text(note).textStyle(.caption, tint: Theme.inkFaint).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ConsequenceNote: View {
    var cost: String
    var benefit: String
    var risk: String

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            line(Glyph.cost, "Cost", cost, Theme.inkSoft)
            line(Glyph.market, "Benefit", benefit, Theme.gain)
            line(Glyph.warning, "Risk", risk, Theme.warn)
        }
        .padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }

    private func line(_ glyph: String, _ label: String, _ text: String, _ tint: Color) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            LedgerGlyph(glyph: glyph, size: Theme.Icon.small, tint: tint).padding(.top, 1)
            (Text(label + "  ").font(.system(size: 11.5, weight: .semibold)).foregroundColor(tint)
             + Text(text).font(.system(size: 11.5)).foregroundColor(Theme.ivoryMuted))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct CompanyPerksPopup: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.outsidePalette) private var P
    var companyID: Int
    var onClose: () -> Void

    private func recipientLine(_ r: CompanyCarPerk.Recipient, _ cur: Currency) -> String {
        let role = r.role == "Manager" ? "manager" : "team lead"
        guard let car = r.carName else { return "\(r.name) · \(role) · car arrives next week" }
        return "\(r.name) · \(role) · \(car), lease \(cur.tidyShort(r.monthlyLease)) a month"
    }

    private func fewer(_ p: StaffPerks.Perk) -> String {
        let f: Double = 1 - p.quitFactor
        return f >= 0.2 ? "much fewer" : f >= 0.1 ? "fewer" : "slightly fewer"
    }

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let cur: Currency = e.currency(for: co)
            let total: Double = e.staffPerksMonthlyTotal(companyID: companyID)
            VStack(alignment: .leading, spacing: 10) {
                Text(total > 0 ? "\(cur.tidyShort(total)) a month for everyone who works here." : "A perk is for every worker and starts the moment you switch it on.")
                    .popupText(.subtitle)
                VStack(spacing: 0) { perkRows(e, co, cur) }
            }
            .centerSheetTitle("Perks")
        } else {
            Color.clear.onAppear { onClose() }
        }
    }

    @ViewBuilder private func perkRows(_ e: GameEngine, _ co: Company, _ cur: Currency) -> some View {
        let options: [StaffPerks.Perk] = e.staffPerkOptions
        ForEach(Array(options.enumerated()), id: \.element.id) { n, p in
            if n > 0 { CardLine() }
            perkRow(e, co, p, cur)
        }
    }

    private func perkRow(_ e: GameEngine, _ co: Company, _ p: StaffPerks.Perk, _ cur: Currency) -> some View {
        let on: Bool = e.staffPerkIsOn(companyID: companyID, perk: p.id)
        let monthly: Double = e.staffPerkMonthlyCost(companyID: companyID, perk: p.id)
        let cost: String = cur.tidyShort(monthly)
        // A perk nobody here qualifies for costs nothing yet; say why instead of showing a bare zero.
        let costLine: String = monthly < 0.5 ? "Costs nothing now: nobody here gets it yet" : (on ? "Costs \(cost) a month while it is on" : "Would cost \(cost) a month")
        let binding = Binding<Bool>(get: { on }, set: { _ in toggle(p, cur) })
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).popupText(.button)
                    Text(p.detail.tidyMoney).popupText(.caption)
                    Text(costLine + " · " + fewer(p) + " people leave").popupText(on ? .effect : .caption)
                }
                Spacer(minLength: 8)
                LedgerSwitch(isOn: binding)
                    .accessibilityIdentifier("perk-" + p.id)
            }
            if p.id == "car" && on {
                ForEach(e.companyCarRecipients(companyID: companyID)) { r in
                    Text(recipientLine(r, cur)).popupText(.caption)
                }
            }
        }
        .padding(.vertical, 10)
    }

    private func toggle(_ p: StaffPerks.Perk, _ cur: Currency) {
        let r = store.act { $0.toggleStaffPerk(companyID: companyID, perk: p.id) } ?? nil
        MBHaptics.play(.tick)
        if r == true {
            let cost: String = cur.tidyShort(store.engine?.staffPerkMonthlyCost(companyID: companyID, perk: p.id) ?? 0)
            store.show("\(p.name) is on for everyone: \(cost) a month.", tone: "good")
        } else if r == false {
            store.show("\(p.name) switched off.", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not possible right now.", tone: "warn")
        }
    }
}

struct SuccessorSection: View {
    @EnvironmentObject var store: GameStore
    var engine: GameEngine
    var company: Company
    @State private var pending: PendingAction?

    var body: some View {
        let cur = engine.currency(for: company)
        let waiting = engine.successorCandidates(companyID: company.id)
        let fee: String = cur.tidyShort(ManagerModel.searchFee(currency: cur))
        VStack(alignment: .leading, spacing: 10) {
            PurposeHeader(glyph: Glyph.search, title: "Succession", note: waiting.isEmpty ? "Find someone before they leave" : "Candidates for the handover")
            if waiting.isEmpty {
                ConsequenceNote(cost: "the executive search fee, \(fee).",
                                benefit: "four candidates to choose from before the handover, so the company is not left without a manager.",
                                risk: "none may suit, and the fee is not refunded.")
                QuietButton(title: "Find a successor · \(fee)…", fullWidth: true) { askToSearch(cur) }
            } else {
                CandidateHireList(people: waiting.filter { $0.employerID == 0 }, emptyText: "Everyone on the list has taken another job. Search again.") { p in
                    let request = HireRequest(post: .manager, companyID: company.id, personID: p.id, roleTitle: "Manager")
                    CandidateHireRow(person: p, currency: cur, subtitle: CandidateClaims.line(engine, p), market: engine.goingRate(for: .manager, companyID: company.id), request: request, roleKey: "manager") {
                        ManagerCandidateChecks(person: p, companyID: company.id, currency: cur)
                    }
                }
            }
        }
        .confirmAction($pending)
    }

    private func askToSearch(_ cur: Currency) {
        let feeAmount: Double = ManagerModel.searchFee(currency: cur)
        let fee: String = cur.tidyShort(feeAmount)
        pending = PendingAction(title: "Start the search?", message: "Three people from the trade and one generalist. The list stays for about six months.", button: "Pay \(fee) and search",
                                amount: feeAmount, currency: cur, risk: "None may suit, and the fee is not refunded.", tone: .info, icon: "magnifyingglass") {
            if let list = store.act({ $0.findSuccessor(companyID: company.id) }) ?? nil, !list.isEmpty { store.show("\(list.count) candidates found. Search paid: \(fee).", tone: "good") }
            else { MBHaptics.play(.refuse); store.show("The search found no one, or the company cannot pay \(fee).", tone: "warn") }
        }
    }
}
