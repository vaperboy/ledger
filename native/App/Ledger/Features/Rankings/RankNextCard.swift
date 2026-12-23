import SwiftUI

struct RankNextCard: View {
    let next: RankNext

    var body: some View {
        MBCardSection(title: "Next place", trailing: {
            Text("#\(next.rank)").mbText(.rowFigure, color: MB.inkSoft)
        }) {
            Text(next.line).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let fraction = next.fraction { MBProgressBar(fraction: fraction, tint: MB.brass) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("board-next")
    }
}
