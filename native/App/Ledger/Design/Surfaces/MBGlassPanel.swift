import SwiftUI

private struct MBGlassPanelModifier: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(MB.glassPanelBase)
                    shape.fill(MB.glassPanelSheen)
                }
                .mbLift(.card)
            }
            .overlay {
                shape.strokeBorder(MB.glassPanelRim, lineWidth: MB.Stroke.hair).allowsHitTesting(false)
            }
    }
}

extension View {
    func mbGlassPanel(radius: CGFloat = MB.Radius.stage) -> some View {
        modifier(MBGlassPanelModifier(radius: radius))
    }
}
