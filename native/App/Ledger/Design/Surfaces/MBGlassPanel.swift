import SwiftUI

extension View {
    func mbGlassPanel(radius: CGFloat = MB.Radius.stage) -> some View {
        modifier(MBGlassPanelModifier(radius: radius))
    }
}

private struct MBGlassPanelModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.mbPalette) private var palette

    @ViewBuilder func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if let player = palette.player {
            content
                .background(shape.fill(player.tile))
                .overlay(shape.strokeBorder(player.line, lineWidth: MB.Stroke.hair).allowsHitTesting(false))
        } else {
            content.mbLiquidGlass(shape)
        }
    }
}
