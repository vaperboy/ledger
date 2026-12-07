import SwiftUI

extension View {
    func mbGlassPanel(radius: CGFloat = MB.Radius.stage) -> some View {
        mbLiquidGlass(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
