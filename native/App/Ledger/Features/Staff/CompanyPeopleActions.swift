import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct PerksSummary: ScreenSummary {
    struct Row: Equatable, Sendable, Identifiable {
        let id: String
        var name: String
        var detail: String
        var isOn: Bool
        var monthly: Double
        var costText: String
        var costLine: String
        var quitWord: String
        var carRecipients: [String]
    }

    var currencyCode: String
    var total: Double
    var subtitle: String
    var rows: [Row]

    static func make(_ e: GameEngine, companyID: Int) -> PerksSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let total = e.staffPerksMonthlyTotal(companyID: companyID)
        let recipients = e.companyCarRecipients(companyID: companyID).map { r -> String in
            let role = r.role == "Manager" ? "manager" : "team lead"
            guard let car = r.carName else { return "\(r.name) \u{00B7} \(role) \u{00B7} car arrives next week" }
            return "\(r.name) \u{00B7} \(role) \u{00B7} \(car), lease \(cur.compact(r.monthlyLease)) a month"
        }
        let rows: [Row] = e.staffPerkOptions.map { p in
            let on = e.staffPerkIsOn(companyID: companyID, perk: p.id)
            let monthly = e.staffPerkMonthlyCost(companyID: companyID, perk: p.id)
            let cost = cur.compact(monthly)
            let costLine = monthly < 0.5 ? "Costs nothing now: nobody here gets it yet" : (on ? "Costs \(cost) a month while it is on" : "Would cost \(cost) a month")
            let f = 1 - p.quitFactor
            let word = f >= 0.2 ? "much fewer" : f >= 0.1 ? "fewer" : "slightly fewer"
            return Row(id: p.id, name: p.name, detail: p.detail, isOn: on, monthly: monthly, costText: cost, costLine: costLine,
                       quitWord: word, carRecipients: p.id == "car" && on ? recipients : [])
        }
        return PerksSummary(
            currencyCode: cur.country.currencyCode, total: total,
            subtitle: total > 0 ? "\(cur.compact(total)) a month for everyone who works here." : "A perk is for every worker and starts the moment you switch it on.",
            rows: rows)
    }
}

struct CompanyPerksPopup: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var onClose: () -> Void

    var body: some View {
        let id = companyID
        if let summary = store.summary("perks.\(id)", { PerksSummary.make($0, companyID: id) }) ?? nil {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(summary.subtitle).mbText(.body, color: MB.inkSoft)
                VStack(spacing: 0) {
                    ForEach(Array(summary.rows.enumerated()), id: \.element.id) { n, p in
                        if n > 0 { MBHairline() }
                        row(p)
                    }
                }
            }
            .mbSheetTitle("Perks")
        } else {
            Color.clear.onAppear { onClose() }
        }
    }

    private func row(_ p: PerksSummary.Row) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.name)
                    Text(p.detail).mbText(.caption)
                    Text(p.costLine + " \u{00B7} " + p.quitWord + " people leave").mbText(.caption, color: p.isOn ? MB.gain : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { p.isOn }, set: { _ in toggle(p) }), label: p.name)
                    .accessibilityIdentifier("perk-" + p.id)
            }
            ForEach(Array(p.carRecipients.enumerated()), id: \.offset) { n, line in
                Text(line).mbText(.caption).mbStagger(n)
            }
        }
        .padding(.vertical, MB.Space.m)
    }

    private func toggle(_ p: PerksSummary.Row) {
        let r = store.act { $0.toggleStaffPerk(companyID: companyID, perk: p.id) } ?? nil
        if r == true {
            store.show("\(p.name) is on for everyone: \(p.costText) a month.", tone: "good")
        } else if r == false {
            store.show("\(p.name) switched off.", tone: "n")
        } else {
            MBHaptics.play(.refuse)
            store.show("Not possible right now.", tone: "warn")
        }
    }
}

struct SuccessorSummary: ScreenSummary {
    struct Candidate: Equatable, Sendable, Identifiable {
        let id: Int
        var claims: String
        var market: Double
    }

    var currencyCode: String
    var fee: Double
    var feeText: String
    var hasList: Bool
    var candidates: [Candidate]

    static func make(_ e: GameEngine, companyID: Int) -> SuccessorSummary? {
        guard let co = e.state.company(companyID) else { return nil }
        let cur = e.currency(for: co)
        let waiting = e.successorCandidates(companyID: companyID)
        let market = e.goingRate(for: .manager, companyID: companyID)
        let fee = ManagerModel.searchFee(currency: cur)
        return SuccessorSummary(
            currencyCode: cur.country.currencyCode, fee: fee, feeText: cur.compact(fee), hasList: !waiting.isEmpty,
            candidates: waiting.filter { $0.employerID == 0 }.map { Candidate(id: $0.id, claims: CandidateClaims.line(e, $0), market: market) })
    }
}

struct SuccessorSection: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company

    var body: some View {
        let id = company.id
        let cur = engine.currency(for: company)
        if let summary = store.summary("successor.\(id)", { SuccessorSummary.make($0, companyID: id) }) ?? nil {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                HStack(spacing: MB.Space.m) {
                    MBIconView(.magnifier, size: MB.Icon.m, color: MB.brass)
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text("Succession").mbText(.name)
                        Text(summary.hasList ? "Candidates for the handover" : "Find someone before they leave").mbText(.caption)
                    }
                    Spacer(minLength: 0)
                }
                if !summary.hasList {
                    VStack(alignment: .leading, spacing: MB.Space.xs) {
                        (Text("Costs  ").foregroundColor(MB.inkSoft) + Text("the executive search fee, \(summary.feeText).").foregroundColor(MB.ink)).mbText(.caption)
                        (Text("Gives  ").foregroundColor(MB.gain) + Text("four candidates to choose from before the handover, so the company is not left without a manager.").foregroundColor(MB.ink)).mbText(.caption)
                        (Text("Risk  ").foregroundColor(MB.caution) + Text("none may suit, and the fee is not refunded.").foregroundColor(MB.ink)).mbText(.caption)
                    }
                    Button("Search \u{00B7} \(summary.feeText)") { search(summary.feeText) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .small))
                } else {
                    CandidateHireList(people: summary.candidates.compactMap { engine.state.people[$0.id] }, emptyText: "Everyone on the list has taken another job. Search again.") { p in
                        let request = HireRequest(post: .manager, companyID: id, personID: p.id, roleTitle: "Manager")
                        let c = summary.candidates.first { $0.id == p.id }
                        CandidateHireRow(person: p, currency: cur, subtitle: c?.claims ?? "", market: c?.market ?? 0, request: request, roleKey: "manager") {
                            ManagerCandidateChecks(person: p, companyID: id, currency: cur)
                        }
                    }
                }
            }
        }
    }

    private func search(_ fee: String) {
        let id = company.id
        if let list = store.act({ $0.findSuccessor(companyID: id) }) ?? nil, !list.isEmpty {
            store.show("\(list.count.countText("candidate")) found. Search paid: \(fee).", tone: "good")
        } else {
            MBHaptics.play(.refuse)
            store.show("The search found no one, or the company cannot pay \(fee).", tone: "warn")
        }
    }
}
