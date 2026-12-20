import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct DividendPolicySheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var systemDismiss
    @Environment(\.popupClose) private var popupClose
    private func dismiss() { if let close = popupClose { close() } else { systemDismiss() } }
    var companyID: Int
    @State private var flow: JVCallFlow?
    @State private var chosen: String = "none"

    var body: some View {
        let payout: Double = Shareholders.payout[chosen] ?? 0
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let board = store.engine?.jvBoardCompany(companyID: companyID) {
                Text("\(board.name) has co-owners, so a new policy is a proposal the owners vote on.").mbText(.caption, color: MB.inkSoft)
            }
            HStack(alignment: .top, spacing: MB.Space.l) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: MB.Space.s) {
                    ForEach(Shareholders.policies, id: \.self) { (p: String) in
                        MBChip(title: Shareholders.policyNames[p] ?? p, isSelected: chosen == p) { pick(p) }
                    }
                }
                MBRingGauge(value: payout, label: "Paid out", tone: .brass, size: .s64, centre: "\(Figures.percent(payout, decimals: 0))")
            }
            Text(blurb(chosen)).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { chosen = store.engine?.dividendPolicy(companyID: companyID) ?? "none" }
        .fullScreenCover(item: $flow) { (f: JVCallFlow) in JVCallTalkView(flow: f) }
        .mbSheetTitle("Dividend policy")
    }

    private func blurb(_ p: String) -> String {
        switch p {
        case "none": return "No dividend: partners get no payout."
        case "low": return "Once a quarter, a quarter of the quarter's profit goes to the owners."
        case "mid": return "Once a quarter, half of the quarter's profit goes to the owners."
        default: return "Once a quarter, most of the quarter's profit goes to the owners."
        }
    }

    private func pick(_ p: String) {
        let id: Int = companyID
        let name: String = Shareholders.policyNames[p] ?? p
        if let board = store.engine?.jvBoardCompany(companyID: id) {
            if p == store.engine?.dividendPolicy(companyID: id) { store.show("That is already the dividend policy."); return }
            flow = JVCallFlow(store: store, proposal: BoardProposal(companyID: id, boardName: board.name, change: .policy(p), title: "Dividend policy: \(name.lowercased())", effect: blurb(p)))
            return
        }
        MBHaptics.play(.select)
        withAnimation(MBMotion.gauge) { chosen = p }
        store.settle(store.act { $0.setDividendPolicy(companyID: id, policy: p) }, "Dividend policy: \(name).", same: "That is already the dividend policy.", tone: "good")
    }
}
