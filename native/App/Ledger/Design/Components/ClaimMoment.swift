import SwiftUI

struct ClaimMomentContent: Equatable, Identifiable {
    var id = UUID()
    var item: Unlockable
    var title: String
    var more: Int = 0

    static func == (a: ClaimMomentContent, b: ClaimMomentContent) -> Bool { a.id == b.id }
}

struct ClaimMoment: View {
    let content: ClaimMomentContent
    let tint: Color
    let done: () -> Void
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.66).ignoresSafeArea()
            VStack(spacing: MB.Space.m) {
                ZStack {
                    Circle().fill(RadialGradient(colors: [SeasonColor.gold.opacity(0.7), tint.opacity(0.5), .clear], center: .center, startRadius: 8, endRadius: 150))
                        .frame(width: 300, height: 300)
                        .scaleEffect(shown || reduceMotion ? 1 : 0.4)
                    RewardPicture(item: content.item, size: 168)
                        .scaleEffect(shown || reduceMotion ? 1 : 0.5)
                }
                Text(content.title).mbText(.cardTitle, color: .white).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(content.more > 0 ? "Claimed, and \(content.more) more" : "Claimed").mbText(.caption, color: SeasonColor.gold)
            }
            .padding(MB.Space.page)
            .opacity(shown ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { done() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(content.title + ", claimed")
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("claim-moment")
        .accessibilityAction { done() }
        .task(id: content.id) {
            withAnimation(reduceMotion ? MBMotion.fade : MBMotion.reward) { shown = true }
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { done() }
        }
    }
}
