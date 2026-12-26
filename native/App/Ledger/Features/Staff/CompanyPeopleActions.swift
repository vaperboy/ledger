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
    var picture: MBArtKey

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
            let start: StaffPerkStart? = e.staffPerkStart(companyID: companyID, perk: p.id)
            let costLine: String
            if let start, start.coveredPeople == 0 {
                costLine = PerkWords.startsWith(start, each: cur.compact(start.monthlyPerPerson))
            } else if monthly < 0.5 {
                costLine = "Costs nothing yet"
            } else {
                costLine = on ? "Costs \(cost) a month while it is on" : "Would cost \(cost) a month"
            }
            let f = 1 - p.quitFactor
            let word = f >= 0.2 ? "much fewer" : f >= 0.1 ? "fewer" : "slightly fewer"
            return Row(id: p.id, name: p.name, detail: p.detail, isOn: on, monthly: monthly, costText: cost, costLine: costLine,
                       quitWord: word, carRecipients: p.id == "car" && on ? recipients : [])
        }
        return PerksSummary(
            currencyCode: cur.country.currencyCode, total: total,
            subtitle: total > 0 ? "\(cur.compact(total)) a month for everyone who works here." : "A perk is for every worker and starts the moment you switch it on.",
            rows: rows,
            picture: hero(e, co))
    }
}

extension PerksSummary {
    static func hero(_ e: GameEngine, _ co: Company) -> MBArtKey {
        let trade = e.tradeInfo(companyID: co.id)
        let premises = e.state.premises(of: co)
        let squareMetres: Double = premises.squareMetres > 0 ? premises.squareMetres : (trade?.premisesM2 ?? 0)
        return TradeArt.hero(tradeID: co.type, premisesKind: premises.kind ?? trade?.premisesKind, squareMetres: squareMetres, companyID: co.id)
    }

    static func icon(_ perk: String) -> MBIcon {
        switch perk {
        case "car": return .truck
        case "gym": return .flame
        case "health": return .cross
        case "trips": return .sun
        case "lunch": return .cafe
        default: return .gift
        }
    }

    static func headline(_ preview: StaffPerksPreview) -> String {
        preview.quitChange < 0 ? "People stay longer" : "Nothing extra yet"
    }

    static func signedPercent(_ change: Double) -> String {
        let percent: Int = Int((change * 100).rounded())
        let size: String = Figures.percentPoints(Double(abs(percent)), decimals: 0)
        return percent < 0 ? "\u{2212}" + size : size
    }
}

enum PerkWords {
    static func startsWith(_ start: StaffPerkStart, each: String) -> String {
        "Matters once you \(start.onlyManagersAndLeads ? "have a manager or a team lead" : "hire someone"), then about \(each) a month for each person"
    }
}

struct TeamPageArt: View {
    var key: MBArtKey

    var body: some View {
        MBArtCover(key: key)
            .frame(height: 190)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .padding(.horizontal, -MB.Space.page)
            .accessibilityHidden(true)
    }
}

struct CompanyPerksPopup: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var onClose: () -> Void

    @State private var chosen: Set<String>?
    @State private var preview: StaffPerksPreview?

    var body: some View {
        let id = companyID
        if let summary = store.summary("perks.\(id)", { PerksSummary.make($0, companyID: id) }) ?? nil {
            let saved: Set<String> = Set(summary.rows.filter { $0.isOn }.map { $0.id })
            let picked: Set<String> = chosen ?? saved
            VStack(alignment: .leading, spacing: MB.Space.l) {
                TeamPageArt(key: summary.picture)
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    Text(preview.map { PerksSummary.headline($0) } ?? "Perks").mbText(.pageTitle).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Tap what everyone gets. You see the price and the effect before you say yes.")
                        .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 0) {
                    ForEach(summary.rows) { (p: PerksSummary.Row) in
                        MBHairline()
                        row(p, picked: picked)
                    }
                }
                if let preview, let currency: Currency = store.memo("team-currency.\(id)", { (e: GameEngine) -> Currency? in e.state.company(id).map { (co: Company) -> Currency in e.currency(for: co) } }) ?? nil {
                    totals(preview, currency)
                }
                Button { save(summary, saved: saved, picked: picked) } label: { Text("Save").frame(maxWidth: .infinity) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(picked == saved)
                    .accessibilityIdentifier("perks-save")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: picked) { preview = store.engine?.staffPerksPreview(companyID: id, on: picked) }
        } else {
            Color.clear.onAppear { onClose() }
        }
    }

    private func row(_ p: PerksSummary.Row, picked: Set<String>) -> some View {
        let on: Bool = picked.contains(p.id)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            HStack(alignment: .top, spacing: MB.Space.m) {
                MBIconView(PerksSummary.icon(p.id), size: MB.Icon.m, color: MB.brass)
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(p.name).mbText(.name)
                    Text(p.detail).mbText(.caption, color: MB.inkSoft)
                    Text(p.costLine + " \u{00B7} " + p.quitWord + " people leave").mbText(.caption, color: p.isOn ? MB.gain : MB.inkSoft)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: MB.Space.s)
                MBSwitch(isOn: Binding(get: { on }, set: { (v: Bool) in
                    var next: Set<String> = picked
                    if v { next.insert(p.id) } else { next.remove(p.id) }
                    chosen = next
                }), label: p.name)
                    .accessibilityIdentifier("perk-" + p.id)
            }
            ForEach(Array(p.carRecipients.enumerated()), id: \.offset) { n, line in
                Text(line).mbText(.caption).mbStagger(n)
            }
        }
        .padding(.vertical, MB.Space.m)
    }

    private func totals(_ preview: StaffPerksPreview, _ currency: Currency) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: MB.Space.m) { figures(preview, currency) }
            VStack(alignment: .leading, spacing: MB.Space.m) { figures(preview, currency) }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbFixedWell()
    }

    @ViewBuilder private func figures(_ preview: StaffPerksPreview, _ currency: Currency) -> some View {
        figure(currency.compact(preview.monthly), "a month")
        figure(PerksSummary.signedPercent(preview.quitChange), "chance to quit")
        figure(PerksSummary.signedPercent(preview.askChange), "pay applicants ask")
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardFigure).lineLimit(1)
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func save(_ summary: PerksSummary, saved: Set<String>, picked: Set<String>) {
        var failed = false
        var lines: [String] = []
        for p in summary.rows where saved.contains(p.id) != picked.contains(p.id) {
            let r = store.act { $0.toggleStaffPerk(companyID: companyID, perk: p.id) } ?? nil
            if r == true { lines.append("\(p.name) on") } else if r == false { lines.append("\(p.name) off") } else { failed = true }
        }
        chosen = nil
        if failed {
            MBHaptics.play(.refuse)
            store.show("Not possible right now.", tone: "warn")
            return
        }
        store.show(lines.joined(separator: ", ") + ".", tone: "good")
        onClose()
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
