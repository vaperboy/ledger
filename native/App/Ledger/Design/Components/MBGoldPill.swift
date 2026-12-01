import SwiftUI

/// The player's gold balance in the header; it rolls when gold arrives.
struct MBGoldPill: View {
    let id: String
    @State private var session = StoreSession.shared

    var body: some View {
        HStack(spacing: 6) {
            Circle().strokeBorder(MB.brass, lineWidth: 1.5).frame(width: 12, height: 12)
            Text("\(session.gold)")
                .mbText(.smallFigure, color: MB.brass)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(session.gold)))
                .animation(MBMotion.roll, value: session.gold)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(Capsule().fill(MB.well))
        .overlay(Capsule().strokeBorder(MB.hair, lineWidth: MB.Stroke.hair))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gold")
        .accessibilityValue("\(session.gold)")
        .accessibilityIdentifier("gold-pill-" + id)
    }
}
