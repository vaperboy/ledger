import SwiftUI

private struct MBLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let fallback: Color

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(fallback)
                        shape.fill(MB.glassPanelSheen)
                    }
                }
                .overlay { shape.strokeBorder(MB.glassPanelRim, lineWidth: MB.Stroke.hair).allowsHitTesting(false) }
        }
    }
}

struct MBGlassGroup<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

extension View {
    func mbLiquidGlass<S: InsettableShape>(_ shape: S, interactive: Bool = false, fallback: Color = MB.glassPanelBase) -> some View {
        modifier(MBLiquidGlassModifier(shape: shape, interactive: interactive, fallback: fallback))
    }
}
