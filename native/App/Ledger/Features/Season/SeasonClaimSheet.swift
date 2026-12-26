import SwiftUI

struct SeasonClaimSheet: View {
    let rows: [PassSlot]
    let onClaim: () -> Void
    @Environment(\.popupClose) private var close

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { (i: Int, row: PassSlot) in
                if i > 0 { MBHairline() }
                HStack(spacing: MB.Space.m) {
                    PassPicture(reward: row.node.reward, size: 36)
                    Text(row.node.title).mbText(.body).lineLimit(2)
                    Spacer(minLength: MB.Space.s)
                    Text("Tier \(row.tier) \(row.trackName.lowercased())").mbText(.rowFigure, color: MB.inkSoft)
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
