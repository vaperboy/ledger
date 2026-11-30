import SwiftUI

private struct MBFeatureCardModifier: ViewModifier {
    let sheenPhase: CGFloat
    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous)
        content
            .padding(MB.Space.l)
            .clipShape(shape)
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? MB.cardBottom : MB.glassFill)
                    shape.fill(MB.featureGold)
                }
                .mbLift(.card)
            }
            .overlay(shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair))
            .overlay {
                // The sheen is motion only: at rest the band sits off the card and nothing shows.
                LinearGradient(colors: [.clear, MB.sheen, .clear], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
                    .frame(width: width * 0.5)
                    .offset(x: (sheenPhase - 0.5) * width)
                    .blendMode(.plusLighter)
                    .clipShape(shape)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }
}

extension View {
    /// The gold feature card: a gold-tinted surface with a hairline edge and an optional moving sheen band.
    func mbFeatureCard(sheenPhase: CGFloat = -0.4) -> some View {
        modifier(MBFeatureCardModifier(sheenPhase: sheenPhase))
    }
}
