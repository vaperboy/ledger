import SwiftUI

struct SeasonClaimRow: Identifiable {
    let id: String
    let title: String
    let track: String
    let reward: NodeReward

    static func ready(in s: SeasonSummary) -> [SeasonClaimRow] {
        s.nodes.flatMap { (n: TierNode) -> [SeasonClaimRow] in
            var rows: [SeasonClaimRow] = []
            if let f = n.free, f.state == .ready { rows.append(SeasonClaimRow(id: "free-\(n.id)", title: f.title, track: "Tier \(n.id)", reward: f)) }
            if let p = n.premium, p.state == .ready { rows.append(SeasonClaimRow(id: "premium-\(n.id)", title: p.title, track: "Tier \(n.id) premium", reward: p)) }
            return rows
        }
    }
}

struct SeasonClaimSheet: View {
    let rows: [SeasonClaimRow]
    let onClaim: () -> Void
    @Environment(\.popupClose) private var close

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, row: SeasonClaimRow) in
                if i > 0 { MBHairline() }
                HStack(spacing: MB.Space.m) {
                    RewardThumb(item: row.reward.item, size: 36, opensPreview: false)
                    Text(row.title).mbText(.body).lineLimit(2)
                    Spacer(minLength: MB.Space.s)
                    Text(row.track).mbText(.rowFigure, color: MB.inkSoft)
                }
                .padding(.vertical, MB.Space.m)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("season-claim-sheet")
        .mbSheetFooter {
            Button("Claim all \(rows.count)") { close?(); onClaim() }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .accessibilityIdentifier("season-claim-confirm")
            Button("Not now", role: .cancel) { close?() }
                .buttonStyle(MBQuietButtonStyle(role: .cancel, textOnly: true))
                .accessibilityIdentifier("season-claim-later")
        }
    }
}
