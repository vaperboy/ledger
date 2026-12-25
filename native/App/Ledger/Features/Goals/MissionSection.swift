import SwiftUI
import GameCore
import Simulation

struct MissionSection: View {
    @Environment(GameStore.self) var store
    let title: String
    let rows: [MissionCardSummary]
    let onTop: String
    let period: String
    let resets: PlayMissions.Period
    let flash: String?
    let folded: [String: FoldedClaim]
    let settle: (String, FoldedClaim, [String: CGRect]) -> Void

    var body: some View {
        let shown: [MissionCardSummary] = rows.filter { (m: MissionCardSummary) -> Bool in !m.claimed || folded[m.id] != nil }
        let ready: [MissionCardSummary] = rows.filter { (m: MissionCardSummary) -> Bool in m.ready && folded[m.id] == nil }
        let doneCount: Int = rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.count
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(title).mbText(.cardTitle).monospacedDigit().accessibilityAddTraits(.isHeader)
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    RealTimeLabel(resets.resetWords(from: TrustedClock.now()), identifier: "missions-resets-\(resets.rawValue)")
                }
            }
            if rows.isEmpty {
                Text("New goals appear once your first company is open and has sold something.").mbText(.body, color: MB.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mbCard()
            }
            ForEach(Array(shown.filter { (m: MissionCardSummary) -> Bool in m.id != onTop }.enumerated()), id: \.element.id) { (i: Int, m: MissionCardSummary) in
                MissionRow(summary: m, folded: folded[m.id], flash: flash == m.id, settle: settle)
                    .mbStagger(i)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            if ready.count > 1 {
                Button("Claim all \(ready.count)") { claimAll(ready) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("claim-all-" + period.replacingOccurrences(of: " ", with: "-"))
                    .transition(.opacity)
            }
            if !rows.isEmpty { TallyCard(total: rows.count, done: doneCount, period: period, claimed: rows.filter { (m: MissionCardSummary) -> Bool in m.claimed && folded[m.id] == nil }.map { (m: MissionCardSummary) -> String in m.title }) }
        }
        .animation(MBMotion.enter, value: shown.map { (m: MissionCardSummary) -> String in m.id })
        .animation(MBMotion.enter, value: ready.count)
    }

    private func claimAll(_ ready: [MissionCardSummary]) {
        for m in ready {
            guard let c = store.claimMission(m.entry) else { continue }
            settle(m.id, FoldedClaim(claim: c, line: nil), [c.id: GoalFrameBox.frames[m.id] ?? .zero])
        }
    }
}
