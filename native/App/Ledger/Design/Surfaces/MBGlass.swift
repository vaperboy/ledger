import SwiftUI

private struct MBGlassModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?
    let strong: Bool
    @Environment(\.mbTheme) private var theme

    func body(content: Content) -> some View {
        content.background {
            ZStack {
                shape.fill(strong ? theme.glassFillStrong : theme.glassFill)
                if let tint { shape.fill(tint) }
            }
        }
    }
}

extension View {
    func mbGlass<S: Shape>(_ shape: S, tint: Color? = nil, strong: Bool = false) -> some View {
        modifier(MBGlassModifier(shape: shape, tint: tint, strong: strong))
    }
}
