import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

enum DividendWords {
    static func headline(_ p: String) -> String {
        switch p {
        case "low": return "A quarter of the profit"
        case "mid": return "Half of the profit"
        case "high": return "Most of the profit"
        default: return "Nothing is paid out"
        }
    }

    static func blurb(_ p: String) -> String {
        switch p {
        case "none": return "No dividend: partners get no payout."
        case "low": return "Once a quarter, a quarter of the quarter's profit goes to the owners."
        case "mid": return "Once a quarter, half of the quarter's profit goes to the owners."
        default: return "Once a quarter, most of the quarter's profit goes to the owners."
        }
    }

    static func rest(_ p: String) -> String {
        p == "none" ? "All of it stays in the company and helps it grow." : "Paid once a quarter. The rest stays in the company and helps it grow."
    }

    static func last(_ decision: (week: Int, paid: Double, profit: Double)?, currency: Currency) -> String {
        guard let decision else { return "No dividend paid yet" }
        return (decision.paid > 0 ? "Last payout \(currency.compact(decision.paid))" : "Last quarter skipped") + " on profit \(currency.compact(decision.profit))"
    }
}

struct DividendPage: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var flow: JVCallFlow?
    @State private var step: Double = 0

    private var chosen: String {
        Shareholders.policies[min(max(Int(step.rounded()), 0), Shareholders.policies.count - 1)]
    }

    var body: some View {
        let co: Company? = store.engine?.state.company(companyID)
        LookPage(title: "Dividends", detail: co?.name ?? "") {
            if let e = store.engine, let co {
                content(e, co)
            } else {
                MBEmptyState.nothingYet(title: "This company is no longer yours.", action: nil)
            }
        }
        .onAppear {
            let now: String = store.engine?.dividendPolicy(companyID: companyID) ?? "none"
            step = Double(Shareholders.policies.firstIndex(of: now) ?? 0)
        }
        .fullScreenCover(item: $flow) { (f: JVCallFlow) in JVCallTalkView(flow: f) }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let p: String = chosen
        let preview = e.dividendPreview(companyID: companyID, policy: p)
        let voted: Bool = e.jvBoardCompany(companyID: companyID) != nil
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(DividendWords.headline(p)).mbText(.cardTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text(DividendWords.rest(p)).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Paid out").mbText(.name, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text(Figures.percent(Shareholders.payout[p] ?? 0, decimals: 0)).mbText(.rowFigure, color: MB.inkSoft).monospacedDigit()
            }
            MBSlider(value: $step, range: 0...Double(Shareholders.policies.count - 1), step: 1, marks: [], label: "Paid out")
                .accessibilityIdentifier("dividend-slider")
            HStack {
                Text("Nothing").mbText(.caption, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                Text("Most").mbText(.caption, color: MB.inkSoft)
            }
            if preview.profit > 0 {
                split(toOwners: preview.paid, stays: max(0, preview.profit - preview.paid), cur)
                payouts(e, co, paid: preview.paid, cur: cur)
            } else {
                Text("No profit in the last quarter, so nothing would be paid.").mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Text(DividendWords.last(e.lastDividendDecision(companyID: companyID), currency: cur)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if voted {
                Text("Co-owners vote on this first.").mbText(.body, color: MB.inkSoft)
            }
            Button { pick(p) } label: { Text(voted ? "Put it to the vote" : "Set it").frame(maxWidth: .infinity) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("dividend-set")
        }
    }

    private func split(toOwners: Double, stays: Double, _ cur: Currency) -> some View {
        let total: Double = max(toOwners + stays, 1)
        return VStack(alignment: .leading, spacing: MB.Space.xs) {
            MBShareBar(parts: [
                MBShareBar.Part(id: "owners", name: "To owners", percent: toOwners / total * 100, color: MB.brassHi),
                MBShareBar.Part(id: "stays", name: "Stays", percent: stays / total * 100, color: MB.info),
            ], height: 16)
            HStack {
                Text("\(cur.compact(toOwners)) to owners").mbText(.rowFigure, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(cur.compact(stays)) stays").mbText(.rowFigure, color: MB.inkSoft)
            }
        }
    }

    private func payouts(_ e: GameEngine, _ co: Company, paid: Double, cur: Currency) -> some View {
        let holders: [Shareholders.Holder] = e.owners(companyID: co.id).sorted { $0.pct > $1.pct }
        return MBRowStack {
            payout(name: "You", isYou: true, percent: co.ownership, paid: paid, cur: cur)
            ForEach(holders) { (h: Shareholders.Holder) in
                payout(name: h.name, isYou: false, percent: h.pct, paid: paid, cur: cur)
            }
        }
    }

    private func payout(name: String, isYou: Bool, percent: Double, paid: Double, cur: Currency) -> some View {
        MBRow(title: name, subtitle: Figures.percentPoints(percent, decimals: 0), leading: { OwnerFace(name: name, isYou: isYou).scaleEffect(0.625) }, trailing: {
            VStack(alignment: .trailing, spacing: 0) {
                Text(cur.compact(paid * percent / 100)).mbText(.rowFigure, color: MB.ink).monospacedDigit()
                Text("a quarter").mbText(.caption, color: MB.inkSoft)
            }
        })
    }

    private func pick(_ p: String) {
        let id: Int = companyID
        let name: String = Shareholders.policyNames[p] ?? p
        if let board = store.engine?.jvBoardCompany(companyID: id) {
            if p == store.engine?.dividendPolicy(companyID: id) { store.show("That is already the dividend policy."); return }
            flow = JVCallFlow(store: store, proposal: BoardProposal(companyID: id, boardName: board.name, change: .policy(p), title: "Dividend policy: \(name.lowercased())", effect: DividendWords.blurb(p)))
            return
        }
        MBHaptics.play(.select)
        store.settle(store.act { $0.setDividendPolicy(companyID: id, policy: p) }, "Dividend policy: \(name).", same: "That is already the dividend policy.", tone: "good")
    }
}
