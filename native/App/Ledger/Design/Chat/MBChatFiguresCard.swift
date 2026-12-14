import SwiftUI
import Countries

struct MBChatFiguresCard: View {
    let figures: [MBChatFigure]

    private func tint(_ tone: MBChatFigure.Tone) -> Color {
        switch tone {
        case .neutral: return MB.ink
        case .gain: return MB.gain
        case .loss: return MB.loss
        }
    }

    private func text(_ f: MBChatFigure, _ v: Double) -> String {
        MBMoneyFormat.placed((v < 0 ? "\u{2212}" : "") + NumberStyle.home.grouped(abs(v)), symbol: f.currency ?? "")
    }

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.gutter) {
            ForEach(figures) { (f: MBChatFigure) in
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.label).mbText(.caption, color: MB.inkSoft)
                    MBRollingFigure(value: f.value, format: { (v: Double) -> String in text(f, v) }, tint: tint(f.tone))
                        .mbText(.cardFigure, color: tint(f.tone))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .mbCard(lift: .flat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(figures.map { (f: MBChatFigure) -> String in "\(f.label) \(text(f, f.value))" }.joined(separator: ". "))
    }
}
