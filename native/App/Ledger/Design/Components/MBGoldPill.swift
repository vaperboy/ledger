import SwiftUI

struct MBGoldPill: View {
    let id: String
    var showsPlus: Bool = false

    private var session: StoreSession { StoreSession.shared }

    var body: some View {
        HStack(spacing: MB.Space.xs) {
            Text("\(session.gold)")
                .mbText(.pill, color: MB.brass)
                .contentTransition(.numericText())
                .animation(MBMotion.roll, value: session.gold)
            if showsPlus { MBIconView(.plus, size: 12, color: MB.brass) }
        }
        .padding(.horizontal, MB.Space.gutter)
        .frame(minHeight: 32)
        .background(Capsule().strokeBorder(MB.brass, lineWidth: MB.Stroke.rim))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(session.gold) gold")
        .accessibilityIdentifier("gold-pill-\(id)")
    }
}
