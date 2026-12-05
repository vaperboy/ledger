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
                    shape.fill(reduceTransparency ? MB.cardBottom : MB.cardFill)
                    shape.fill(MB.featureGold)
                    LinearGradient(colors: [.clear, MB.sheen.opacity(0.6), .clear], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
                        .frame(width: width * 0.5)
                        .offset(x: (sheenPhase - 0.5) * width)
                        .blendMode(.plusLighter)
                }
                .clipShape(shape)
                .mbLift(.card)
                .accessibilityHidden(true)
            }
            .overlay(shape.strokeBorder(MB.selectedEdge, lineWidth: MB.Stroke.hair))
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }
}

extension View {
    func mbFeatureCard(sheenPhase: CGFloat = -0.4) -> some View {
        modifier(MBFeatureCardModifier(sheenPhase: sheenPhase))
    }
}
